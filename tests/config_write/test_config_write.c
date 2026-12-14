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
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

/* ---- file calls that fail on demand --------------------------------------
 * Armed for one kind of failure; `nth` counts the reads of the settings file
 * (fopen with "r") from when it was armed, so the second read of a save can
 * fail while the first succeeds. */
enum { F_NONE, F_OPEN, F_SEEK, F_TELL, F_ALLOC, F_SHORT, F_PARSE };
static int t_fail = F_NONE, t_nth = 1, t_opens, t_lines;
static FILE *t_file;            /* the stream the armed failure is for */
static int t_file_error;        /* t_file reports an error (F_PARSE) */

static void arm(int what, int nth)
{
    t_fail = what;
    t_nth = nth;
    t_opens = 0;
    t_lines = 0;
    t_file = NULL;
    t_file_error = 0;
}

static FILE *t_fopen(const char *path, const char *mode)
{
    FILE *f;

    if (t_fail != F_NONE && strchr(mode, 'r') && ++t_opens == t_nth) {
        if (t_fail == F_OPEN) {
            errno = EACCES;
            return NULL;
        }
        f = fopen(path, mode);
        t_file = f;
        return f;
    }
    return fopen(path, mode);
}
static int t_armed(FILE *f, int what) { return t_fail == what && f && f == t_file; }
static int t_fseek(FILE *f, long off, int whence) { return t_armed(f, F_SEEK) ? -1 : fseek(f, off, whence); }
static long t_ftell(FILE *f) { return t_armed(f, F_TELL) ? -1L : ftell(f); }
static size_t t_fread(void *p, size_t sz, size_t n, FILE *f)
{
    if (t_armed(f, F_SHORT) && n > 1)
        n /= 2;
    return fread(p, sz, n, f);
}
static char *t_fgets(char *s, int n, FILE *f)
{
    if (t_armed(f, F_PARSE) && ++t_lines > 2) {
        t_file_error = 1;
        return NULL;
    }
    return fgets(s, n, f);
}
static int t_ferror(FILE *f) { return (f && f == t_file && t_file_error) || ferror(f); }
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

#define fopen  t_fopen
#define fseek  t_fseek
#define ftell  t_ftell
#define fread  t_fread
#define fgets  t_fgets
#define ferror t_ferror
#define malloc t_malloc
#define fclose t_fclose
#include "recomp_config.c"
#undef fopen
#undef fseek
#undef ftell
#undef fread
#undef fgets
#undef ferror
#undef malloc
#undef fclose

/* ---- the checks ---------------------------------------------------------- */
static int failures, checks;
static char g_ini[1024];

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

static void put(const char *text)
{
    FILE *f = fopen(g_ini, "wb");
    fwrite(text, 1, strlen(text), f);
    fclose(f);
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
        { F_OPEN, "open refused" }, { F_SEEK, "seek fails" }, { F_TELL, "size fails" },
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
        check(get() && strcmp(get(), k_sample) == 0, what);
        snprintf(what, sizeof what, "%s: the setting still holds for this run", cases[i].name);
        check(strcmp(recomp_config_lookup(NULL, "game_fps"), "90") == 0, what);
    }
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
    put("game_fps = 60\n# Existing manual override\n  game_fps\t=  90\nsea_fps = 30");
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

static void launcher_second_read(void)
{
    static const struct { int what; const char *name; } cases[] = {
        { F_OPEN, "second open refused" }, { F_PARSE, "second read stops part way" },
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
        arm(cases[i].what, 1);
        r = recomp_settings_write(g_ini, &s);
        arm(F_NONE, 1);
        snprintf(what, sizeof what, "%s: save reports failure", cases[i].name);
        check(r == 0, what);
        snprintf(what, sizeof what, "%s: file byte for byte as it was", cases[i].name);
        check(strcmp(get(), k_launcher) == 0, what);
        snprintf(what, sizeof what, "%s: the runtime's own table is put back", cases[i].name);
        check(strcmp(recomp_config_lookup(NULL, "sea_fps"), "120") == 0, what);
    }
    check(recomp_settings_write(g_ini, &s) == 1, "retry saves");
    check(recomp_settings_title_value(g_ini, "sea_fps", v, sizeof v) == 2 && strcmp(v, "120") == 0 &&
          recomp_settings_title_value(g_ini, "battle_fps", v, sizeof v) == 2 && strcmp(v, "90") == 0,
          "retry keeps the game's rows (sea_fps 120, battle_fps 90)");

    arm(F_PARSE, 1);
    check(recomp_settings_title_value(g_ini, "battle_fps", v, sizeof v) == 0,
          "a title row read that stops part way is reported, not taken as the default");
    arm(F_OPEN, 1);
    check(recomp_settings_title_value(g_ini, "battle_fps", v, sizeof v) == 0,
          "a title row read whose open is refused is reported, not taken as the default");
    arm(F_NONE, 1);

    remove(g_ini);
    check(recomp_settings_write(g_ini, NULL) == 1 && get() != NULL, "a missing file is made (first run)");
    put(k_launcher);
    arm(F_OPEN, 1);
    check(!missing(g_ini), "a file that is there but cannot be opened is not missing");
    arm(F_OPEN, 1);
    check(recomp_settings_write(g_ini, NULL) == 0 && strcmp(get(), k_launcher) == 0,
          "first-run defaults never replace a file that is there but cannot be opened");
    arm(F_NONE, 1);
}

int main(int argc, char **argv)
{
    char env[1100];

    if (argc < 2) {
        fprintf(stderr, "usage: test_config_write <scratch folder>\n");
        return 2;
    }
    snprintf(g_ini, sizeof g_ini, "%s/test_config_write.ini", argv[1]);
    snprintf(env, sizeof env, "RECOMP_DISPLAY_CONFIG=%s", g_ini);
    putenv(env);

    f2_failures();
    f2_good();
    launcher_second_read();
    remove(g_ini);
    printf("%d of %d checks passed\n", checks - failures, checks);
    return failures ? 1 : 0;
}
