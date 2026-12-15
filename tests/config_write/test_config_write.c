/*
 * test_config_write -- a save of pirates.ini never leaves less of the file
 * than was there (toolkit patch 0117).
 *
 * The toolkit's settings code (xboxrecomp/src/config/recomp_config.c, with
 * this repository's patches applied) is built into this test with its file
 * calls replaced by ones that fail on demand: an open that is refused, a
 * seek or size that fails, no memory, a short read, a read error part way
 * through. Each failed save must report failure and leave the file byte for
 * byte as it was; a good save must change only its own line. Both writers
 * are covered: the F2 menu's (recomp_config_set) and the launcher's
 * (recomp_settings_write, which reads the file a second time for the
 * game's own rows).
 *
 * No game, no window. Built and run by .github/workflows/config-tests.yml (the header path is
 * relative to recomp_config.c):
 *
 *   cc -I xboxrecomp/src/config \
 *      -DRECOMP_TITLE_SETTINGS_HEADER='"../../../src/settings_title.h"' \
 *      tests/config_write/test_config_write.c -o test_config_write
 *   ./test_config_write <scratch folder>
 */
#include <errno.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#if defined(_WIN32)
#include <direct.h>
#include <process.h>
#else
#include <sys/stat.h>
#include <unistd.h>
#endif

/* ---- file calls that fail on demand --------------------------------------
 * Armed for one kind of failure; `nth` counts the reads of the settings file
 * (fopen with "r") from when it was armed, so the second read of a save can
 * fail while the first succeeds. */
enum { F_NONE, F_OPEN, F_SEEK_END, F_SEEK_SET, F_TELL, F_ALLOC, F_SHORT,
       F_GROW, F_APPEAR, F_LINK_UNSUPPORTED, F_LINK_DENIED, F_LINK_APPEAR, F_TMP,
       F_LINE };
static int t_fail = F_NONE, t_nth = 1, t_opens, t_lines;
static FILE *t_file;            /* the stream the armed failure is for */
static const char *t_path;
static char t_diagnostic[256];
static const char k_appeared[] = "frame_cap = 30\nsea_fps = 120\n";

static void write_bytes(const char *path, const char *mode, const char *data, size_t size)
{
    FILE *f = fopen(path, mode);
    int ok = f && fwrite(data, 1, size, f) == size;

    if (f)
        ok = fclose(f) == 0 && ok;
    if (!ok) {
        fprintf(stderr, "%s: could not write fixture\n", path);
        exit(2);
    }
}

static void arm(int what, int nth)
{
    t_fail = what;
    t_nth = nth;
    t_opens = 0;
    t_lines = 0;
    t_file = NULL;
    t_path = NULL;
    t_diagnostic[0] = '\0';
}

static int t_fprintf(FILE *f, const char *format, ...)
{
    va_list args;
    int r;

    if (t_fail == F_TMP && f == stderr) {
        va_start(args, format);
        vsnprintf(t_diagnostic, sizeof t_diagnostic, format, args);
        va_end(args);
    }
    va_start(args, format);
    r = vfprintf(f, format, args);
    va_end(args);
    return r;
}

#if defined(_WIN32)
static FILE *t_fdopen(int fd, const char *mode)
{
    return t_fail == F_TMP ? NULL : _fdopen(fd, mode);
}
#define _fdopen t_fdopen
#else
static FILE *t_fdopen(int fd, const char *mode)
{
    return t_fail == F_TMP ? NULL : fdopen(fd, mode);
}
#define fdopen t_fdopen
#endif

static FILE *t_fopen(const char *path, const char *mode)
{
    FILE *f;

    if (t_fail != F_NONE && strchr(mode, 'r') && ++t_opens == t_nth) {
        if (t_fail == F_OPEN) {
            errno = EACCES;
            return NULL;
        }
        f = fopen(path, mode);
        if (t_fail == F_APPEAR && !f && errno == ENOENT) {
            /* Create the fixture just after the settings code saw it missing. */
            write_bytes(path, "wb", k_appeared, sizeof k_appeared - 1);
            errno = ENOENT;
        }
        t_file = f;
        t_path = path;
        return f;
    }
    return fopen(path, mode);
}
static int t_armed(FILE *f, int what) { return t_fail == what && f && f == t_file; }
static int t_fseek(FILE *f, long off, int whence)
{
    if ((whence == SEEK_END && t_armed(f, F_SEEK_END)) ||
        (whence == SEEK_SET && t_armed(f, F_SEEK_SET)))
        return -1;
    return fseek(f, off, whence);
}
static long t_ftell(FILE *f)
{
    long size = t_armed(f, F_TELL) ? -1L : ftell(f);

    if (size >= 0 && t_armed(f, F_GROW))
        write_bytes(t_path, "ab", k_appeared, sizeof k_appeared - 1);
    return size;
}
static size_t t_fread(void *p, size_t sz, size_t n, FILE *f)
{
    if (t_armed(f, F_SHORT) && n > 1)
        n /= 2;
    return fread(p, sz, n, f);
}
/* A read line by line that stops on an error after the first line. */
static char *t_fgets(char *p, int n, FILE *f)
{
    if (t_armed(f, F_LINE) && t_lines++)
        return NULL;
    return fgets(p, n, f);
}
static int t_ferror(FILE *f) { return t_armed(f, F_LINE) || ferror(f); }
static int t_fclose(FILE *f)
{
    if (f && f == t_file)
        t_file = NULL;          /* a later stream at the same address is another */
    return fclose(f);
}
static void *t_malloc(size_t n)
{
    /* The read's buffer: the first allocation after the armed open. */
    if (t_fail == F_ALLOC && t_file) {
        t_file = NULL;
        t_fail = F_NONE;
        return NULL;
    }
    return malloc(n);
}

#if !defined(_WIN32)
static int t_link_calls;

static int t_link(const char *from, const char *to)
{
    t_link_calls++;
    if (t_fail == F_LINK_APPEAR)
        write_bytes(to, "wb", k_appeared, sizeof k_appeared - 1);
    if (t_fail == F_LINK_UNSUPPORTED || t_fail == F_LINK_DENIED || t_fail == F_LINK_APPEAR) {
        errno = t_fail == F_LINK_UNSUPPORTED ? EPERM : EACCES;
        return -1;
    }
    return link(from, to);
}
#define link t_link
#endif

#define fopen  t_fopen
#define fseek  t_fseek
#define ftell  t_ftell
#define fread  t_fread
#define malloc t_malloc
#define fclose t_fclose
#define fgets  t_fgets
#undef ferror
#define ferror t_ferror
#define fprintf t_fprintf
#define RECOMP_TITLE_SETTINGS_FILE "test_config_write.ini"
#include "recomp_config.c"
#undef fopen
#undef fseek
#undef ftell
#undef fread
#undef malloc
#undef fclose
#undef fgets
#undef ferror
#undef fprintf
#undef _fdopen
#undef fdopen
#undef link

/* ---- the checks ---------------------------------------------------------- */
static int failures, checks;
static const char g_ini[] = "./" RECOMP_TITLE_SETTINGS_FILE;

static void check(int ok, const char *what)
{
    checks++;
    if (!ok) {
        printf("  FAIL: %s\n", what);
        failures++;
    } else {
        printf("  ok    %s\n", what);
    }
}

static void put_bytes(const char *data, size_t size)
{
    write_bytes(g_ini, "wb", data, size);
}

static void put(const char *text)
{
    put_bytes(text, strlen(text));
}

/* The file's bytes (NUL ended; static, overwritten by the next call), or
 * NULL when there is none. */
static const char *get(void)
{
    static char buf[1 << 16];
    FILE *f = fopen(g_ini, "rb");
    size_t n;

    if (!f)
        return NULL;
    n = fread(buf, 1, sizeof buf - 1, f);
    fclose(f);
    buf[n] = '\0';
    return buf;
}

static int file_equals(const char *expected, size_t size)
{
    char actual[1024];
    FILE *f = fopen(g_ini, "rb");
    int same;

    if (!f)
        return 0;
    same = size < sizeof actual && fread(actual, 1, size + 1, f) == size &&
           !ferror(f) && memcmp(actual, expected, size) == 0;
    return fclose(f) == 0 && same;
}

/* A fresh start of the settings code on g_ini, as a new run of the game. */
static void fresh(void)
{
    g_loaded = 0;
    g_have_path = 0;
    g_entry_count = 0;
    g_path[0] = '\0';
    (void)recomp_config_lookup(NULL, "game_fps");
}

static const char *k_sample =
    "# Display settings\r\n"
    "unknown_key = 7\r\n"
    "game_fps = 60\r\n"
    "\r\n"
    "sea_fps = 120";            /* the last line, no line end */

static void f2_failures(void)
{
    static const struct { int what; const char *name; } cases[] = {
        { F_OPEN, "open refused" }, { F_SEEK_END, "seek to end fails" },
        { F_SEEK_SET, "seek to start fails" }, { F_TELL, "size fails" },
        { F_ALLOC, "no memory" }, { F_SHORT, "short read" },
    };
    char what[200];
    size_t i;

    printf("F2 save (recomp_config_set), read failures:\n");
    for (i = 0; i < sizeof cases / sizeof cases[0]; i++) {
        int r;

        put(k_sample);
        fresh();
        arm(cases[i].what, 1);
        r = recomp_config_set("game_fps", "90");
        arm(F_NONE, 1);
        snprintf(what, sizeof what, "%s: save reports failure", cases[i].name);
        check(r == 0, what);
        snprintf(what, sizeof what, "%s: file byte for byte as it was", cases[i].name);
        check(file_equals(k_sample, strlen(k_sample)), what);
        snprintf(what, sizeof what, "%s: the setting still holds for this run", cases[i].name);
        check(recomp_config_int(NULL, "game_fps", 0) == 90, what);
        snprintf(what, sizeof what, "%s: retry changes only the edited line", cases[i].name);
        check(recomp_config_set("game_fps", "90") == 1 &&
              strcmp(get(), "# Display settings\r\nunknown_key = 7\r\ngame_fps = 90\r\n\r\nsea_fps = 120") == 0, what);
    }
}

static void binary_ini(void)
{
    static const char bytes[] = "\xff\xfe" "s\0e\0a\0_\0f\0p\0s\0 \0=\0 \0" "1\0" "2\0" "0\0\n\0";
    char v[64];
    RecompSettings s;

    put_bytes(bytes, sizeof bytes - 1);
    fresh();
    recomp_settings_defaults(&s);
    store("sea_fps", "144");
    check(recomp_config_set("game_fps", "90") == 0, "embedded NUL: F2 save refused");
    check(file_equals(bytes, sizeof bytes - 1), "embedded NUL: F2 keeps all bytes");
    check(recomp_settings_title_value(g_ini, "sea_fps", v, sizeof v) == 0,
          "embedded NUL: title lookup reports unreadable text");
    check(recomp_settings_write(g_ini, &s) == 0, "embedded NUL: launcher save refused");
    check(file_equals(bytes, sizeof bytes - 1), "embedded NUL: launcher keeps all bytes");
    check(recomp_config_int(NULL, "sea_fps", 0) == 144, "embedded NUL: runtime override kept");

    put("sea_fps = 120\n");
    check(recomp_settings_write(g_ini, &s) == 1 &&
          recomp_settings_title_value(g_ini, "sea_fps", v, sizeof v) == 2 && strcmp(v, "120") == 0,
          "converted text: launcher saves and preserves the title row");
}

static void f2_changed_file(void)
{
    put("game_fps = 60\n");
    fresh();
    arm(F_GROW, 1);
    check(recomp_config_set("game_fps", "90") == 0, "append during read: save refused");
    arm(F_NONE, 1);
    check(strcmp(get(), "game_fps = 60\nframe_cap = 30\nsea_fps = 120\n") == 0,
          "append during read: original and appended bytes kept");
    check(recomp_config_set("game_fps", "90") == 1 &&
          strcmp(get(), "game_fps = 90\nframe_cap = 30\nsea_fps = 120\n") == 0,
          "append during read: retry preserves the appended settings");

    remove(g_ini);
    arm(F_APPEAR, 1);
    check(recomp_config_set("game_fps", "120") == 0, "F2 create: save refused when the file appears");
    arm(F_NONE, 1);
    check(file_equals(k_appeared, sizeof k_appeared - 1), "F2 create: new file kept");
}

#if !defined(_WIN32)
static void create_without_hard_links(void)
{
    static const char data[] = "game_fps = 90\n";

    remove(g_ini);
    t_link_calls = 0;
    arm(F_LINK_DENIED, 1);
    check(recomp_config_set("game_fps", "90") == 0 && t_link_calls == 1 && !get(),
          "create-only: link permission error does not fall back to rename");
    remove(g_ini);
    t_link_calls = 0;
    arm(F_LINK_UNSUPPORTED, 1);
    check(recomp_config_set("game_fps", "90") == 1 && t_link_calls == 1 &&
          file_equals(data, sizeof data - 1),
          "create-only: rename creates the file when hard links are unsupported");

    remove(g_ini);
    t_link_calls = 0;
    arm(F_LINK_APPEAR, 1);
    check(recomp_config_set("game_fps", "90") == 0 && t_link_calls == 1 &&
          file_equals(k_appeared, sizeof k_appeared - 1),
          "create-only: fallback preserves a destination that appears at link time");
    arm(F_NONE, 1);
}
#endif

static void f2_long_line(void)
{
    static const char first[] = "game_fps = 60\r\n";
    static const char duplicate[] = "game_fps = 90\r\n";
    char text[sizeof first - 1 + 583 + sizeof duplicate];
    char *comment = text + sizeof first - 1;
    char v[64];

    memcpy(text, first, sizeof first - 1);
    memset(comment, 'x', 583);
    comment[0] = '#';
    memcpy(comment + 583, duplicate, sizeof duplicate);
    put(text);
    fresh();
    check(recomp_config_int(NULL, "game_fps", 0) == 90,
          "long line: parser reads the duplicate from the second chunk");
    check(recomp_config_set("game_fps", "120") == 0,
          "long line: F2 refuses the ambiguous edit");
    check(file_equals(text, sizeof text - 1), "long line: all bytes kept");
    fresh();
    check(recomp_config_int(NULL, "game_fps", 0) == 90,
          "long line: restart still sees the original effective value");
    check(recomp_settings_title_value(g_ini, "game_fps", v, sizeof v) == 2 && strcmp(v, "90") == 0,
          "long line: title lookup uses the runtime parser's chunk boundaries");
    check(recomp_settings_write(g_ini, NULL) == 1 &&
          recomp_settings_title_value(g_ini, "game_fps", v, sizeof v) == 2 && strcmp(v, "90") == 0,
          "long line: launcher preserves the setting from the second chunk");

    /* The parser can consume a 583-byte line including its CRLF. */
    memcpy(comment + 581, "\r\n", sizeof "\r\n");
    put(text);
    fresh();
    check(recomp_config_set("game_fps", "120") == 1,
          "long line: F2 saves when the line fits in one parser chunk");
    fresh();
    check(recomp_config_int(NULL, "game_fps", 0) == 120,
          "long line: the edit to the readable file holds after a restart");
}

static void f2_line_boundary(void)
{
    static const char tail[] = "\ngame_fps = 90\n";
    char text[583 + 1 + sizeof tail];

    memset(text, 'x', 583);
    text[0] = '#';
    memcpy(text + 583, tail, sizeof tail);

    put_bytes(text, 583);
    fresh();
    check(recomp_config_set("game_fps", "60") == 1,
          "LF boundary: first save appends after an unterminated 583-byte comment");
    check(recomp_config_set("game_fps", "90") == 1,
          "LF boundary: second save accepts the appended newline");
    check(file_equals(text, sizeof text - 2),
          "LF boundary: both saves keep the comment and the final edit");

    text[583] = '\r';
    memcpy(text + 584, tail, sizeof tail);
    put_bytes(text, 583 + 2);
    fresh();
    check(recomp_config_set("game_fps", "60") == 1,
          "CRLF boundary: first save accepts a line ending in its own parser chunk");
    check(recomp_config_set("game_fps", "90") == 1 && file_equals(text, sizeof text - 1),
          "CRLF boundary: second save keeps the comment, CRLF and final edit");
}

static void f2_good(void)
{
    const char *v;

    printf("F2 save (recomp_config_set), good saves:\n");
    put(k_sample);
    fresh();
    check(recomp_config_set("game_fps", "90") == 1, "an edit saves");
    check(strcmp(get(), "# Display settings\r\nunknown_key = 7\r\ngame_fps = 90\r\n\r\nsea_fps = 120") == 0,
          "only its line changed (CRLF, comments, unknown key and the last line kept)");
    check(recomp_config_set("sea_fps", "144") == 1 &&
          strcmp(get(), "# Display settings\r\nunknown_key = 7\r\ngame_fps = 90\r\n\r\nsea_fps = 144") == 0,
          "the last line, with no line end, is rewritten in place");
    check(recomp_config_set("battle_fps", "60") == 1 &&
          strcmp(get(), "# Display settings\r\nunknown_key = 7\r\ngame_fps = 90\r\n\r\nsea_fps = 144\nbattle_fps = 60\n") == 0,
          "a new key is appended after a line end");

    put("");
    fresh();
    check(recomp_config_set("game_fps", "60") == 1 && strcmp(get(), "game_fps = 60\n") == 0,
          "an empty file gets the line");

    put("game_fps = 60\n");
    fresh();
    remove(g_ini);
    check(recomp_config_set("game_fps", "90") == 1 && get() && strcmp(get(), "game_fps = 90\n") == 0,
          "a file gone since the start is made again");

    /* Two lines for one key: the file is read by the last one. */
    put("game_fps = 60\n# Existing manual override\n\f  game_fps\t\v=  90\nsea_fps = 30");
    fresh();
    check(strcmp(recomp_config_lookup(NULL, "game_fps"), "90") == 0, "duplicates: the last line is read");
    check(recomp_config_set("game_fps", "120") == 1, "duplicates: an edit saves");
    check(strcmp(get(), "game_fps = 60\n# Existing manual override\ngame_fps = 120\nsea_fps = 30") == 0,
          "duplicates: the last line is the one rewritten");
    fresh();
    v = recomp_config_lookup(NULL, "game_fps");
    check(v && strcmp(v, "120") == 0, "duplicates: the edit holds after a restart");
    check(recomp_config_set("game_fps_extra", "1") == 1 &&
          strstr(get(), "game_fps = 120\n") && strstr(get(), "game_fps_extra = 1\n"),
          "a key that starts like another is its own line");
}

/* The launcher: it reads the file (recomp_settings_read), then saves
 * (recomp_settings_write), which reads it again for the game's rows. */
static const char *k_launcher =
    "# a launcher-written file\n"
    "frame_cap = vsync\n"
    "sea_fps = 120\n"
    "battle_fps = 90\n";

static void launcher_tmp_failure(void)
{
    put(k_launcher);
    arm(F_TMP, 1);
    check(recomp_settings_write(g_ini, NULL) == 0, "launcher temp failure: save refused");
    check(strstr(t_diagnostic, g_ini) != NULL, "launcher temp failure: diagnostic names destination");
    check(file_equals(k_launcher, strlen(k_launcher)), "launcher temp failure: original bytes kept");
    arm(F_NONE, 1);
}

/* The launcher opens while the file cannot be read, and Play is pressed once
 * it can: the defaults it showed must not be written over the player's file. */
static void launcher_first_read(void)
{
    static const struct { int what; const char *name; } cases[] = {
        { F_OPEN, "first open refused" }, { F_LINE, "first read stops part way" },
    };
    char what[200], v[64];
    RecompSettings s;
    size_t i;

    printf("Launcher opened on a file it cannot read:\n");
    for (i = 0; i < sizeof cases / sizeof cases[0]; i++) {
        put(k_launcher);
        arm(cases[i].what, 1);
        check(recomp_settings_read(g_ini, &s) == 0 && s.unread, cases[i].name);
        arm(F_NONE, 1);
        snprintf(what, sizeof what, "%s: the defaults are not saved over the file", cases[i].name);
        check(recomp_settings_write(g_ini, &s) == 0 &&
              file_equals(k_launcher, strlen(k_launcher)), what);
        snprintf(what, sizeof what, "%s: read again, the player's settings are saved", cases[i].name);
        check(recomp_settings_read(g_ini, &s) == 1 && !s.unread &&
              strcmp(s.frame_cap, "vsync") == 0 && recomp_settings_write(g_ini, &s) == 1 &&
              recomp_settings_read(g_ini, &s) == 1 && strcmp(s.frame_cap, "vsync") == 0 &&
              recomp_settings_title_value(g_ini, "sea_fps", v, sizeof v) == 2 && strcmp(v, "120") == 0, what);
    }
    remove(g_ini);
    check(recomp_settings_read(g_ini, &s) == 0 && !s.unread && recomp_settings_write(g_ini, &s) == 1 &&
          get() != NULL, "no file at all: the launcher makes one");
}

static void launcher_second_read(void)
{
    static const struct { int what; const char *name; } cases[] = {
        { F_OPEN, "second open refused" }, { F_SHORT, "second read stops part way" },
    };
    char what[200], v[64];
    RecompSettings s;
    size_t i;

    printf("Launcher save (recomp_settings_write):\n");
    for (i = 0; i < sizeof cases / sizeof cases[0]; i++) {
        int r;

        put(k_launcher);
        fresh();
        check(recomp_settings_read(g_ini, &s) == 1, "first read succeeds");
        store("sea_fps", "144");     /* runtime override; the file still says 120 */
        arm(cases[i].what, 1);
        r = recomp_settings_write(g_ini, &s);
        arm(F_NONE, 1);
        snprintf(what, sizeof what, "%s: save reports failure", cases[i].name);
        check(r == 0, what);
        snprintf(what, sizeof what, "%s: file byte for byte as it was", cases[i].name);
        check(file_equals(k_launcher, strlen(k_launcher)), what);
        snprintf(what, sizeof what, "%s: the runtime's own table is put back", cases[i].name);
        check(recomp_config_int(NULL, "sea_fps", 0) == 144, what);
        snprintf(what, sizeof what, "%s: retry saves both title rows", cases[i].name);
        check(recomp_settings_write(g_ini, &s) == 1 &&
              recomp_settings_title_value(g_ini, "sea_fps", v, sizeof v) == 2 && strcmp(v, "120") == 0 &&
              recomp_settings_title_value(g_ini, "battle_fps", v, sizeof v) == 2 && strcmp(v, "90") == 0, what);
        check(recomp_config_int(NULL, "sea_fps", 0) == 144, "retry restores runtime override");
    }

    arm(F_SHORT, 1);
    check(recomp_settings_title_value(g_ini, "battle_fps", v, sizeof v) == 0,
          "a title row read that stops part way is reported, not taken as the default");
    arm(F_OPEN, 1);
    check(recomp_settings_title_value(g_ini, "battle_fps", v, sizeof v) == 0,
          "a title row read whose open is refused is reported, not taken as the default");
    arm(F_NONE, 1);

    remove(g_ini);
    fresh();
    check(g_have_path && get() != NULL, "first run makes the missing settings file");
    put(k_launcher);
    arm(F_OPEN, 1);
    fresh();
    check(g_have_path && strcmp(get(), k_launcher) == 0, "startup leaves a file whose first open was refused intact");
    arm(F_OPEN, 1);
    check(recomp_settings_write(g_ini, NULL) == 0 && strcmp(get(), k_launcher) == 0,
          "launcher save refuses a file whose open was refused");
    arm(F_NONE, 1);

    remove(g_ini);
    arm(F_APPEAR, 1);
    fresh();
    arm(F_NONE, 1);
    check(file_equals(k_appeared, sizeof k_appeared - 1), "first run: newly appeared file kept");
    check(recomp_config_int(NULL, "frame_cap", 0) == 30, "first run: newly appeared settings loaded");

    remove(g_ini);
    arm(F_APPEAR, 1);
    check(recomp_settings_write(g_ini, NULL) == 0, "launcher create: save refused when the file appears");
    arm(F_NONE, 1);
    check(file_equals(k_appeared, sizeof k_appeared - 1), "launcher create: new file kept");
}

int main(int argc, char **argv)
{
    char dir[64];
    int n;

    if (argc < 2) {
        fprintf(stderr, "usage: test_config_write <scratch folder>\n");
        return 2;
    }
    if (chdir(argv[1]) != 0) {
        perror(argv[1]);
        return 2;
    }
#if defined(_WIN32)
    n = snprintf(dir, sizeof dir, "config-write-%lu", (unsigned long)_getpid());
#else
    n = snprintf(dir, sizeof dir, "config-write-%lu", (unsigned long)getpid());
#endif
    if (n < 0 || (size_t)n >= sizeof dir) {
        fprintf(stderr, "fixture directory name too long under %s\n", argv[1]);
        return 2;
    }
    /* mkdir reserves a fresh directory. A stale run with this PID is refused. */
#if defined(_WIN32)
    if (_mkdir(dir) != 0 || chdir(dir) != 0) {
#else
    if (mkdir(dir, 0700) != 0 || chdir(dir) != 0) {
#endif
        fprintf(stderr, "%s/%s: %s\n", argv[1], dir, strerror(errno));
        return 2;
    }
#if defined(_WIN32)
    if (_putenv("RECOMP_DISPLAY_CONFIG=") || _putenv("RECOMP_USER_DIR=.")) {
#else
    if (unsetenv("RECOMP_DISPLAY_CONFIG") || setenv("RECOMP_USER_DIR", ".", 1)) {
#endif
        perror("setting fixture environment");
        return 2;
    }
    recomp_settings_set_title_dir(".");

    f2_failures();
    binary_ini();
    f2_good();
    f2_long_line();
    f2_line_boundary();
    f2_changed_file();
#if !defined(_WIN32)
    create_without_hard_links();
#endif
    launcher_first_read();
    launcher_second_read();
    launcher_tmp_failure();
    if (remove(g_ini) || chdir("..") || rmdir(dir)) {
        fprintf(stderr, "cleaning %s/%s: %s\n", argv[1], dir, strerror(errno));
        return 2;
    }
    printf("%d of %d checks passed\n", checks - failures, checks);
    return failures ? 1 : 0;
}
