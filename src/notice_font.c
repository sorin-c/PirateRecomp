/*
 * notice_font.c -- the game's own lettering for the toolkit's start-up
 * notice ("Press F2 or Select + Start ...", toolkit patch 0109).
 *
 * The menus' font is Sirona, in the player's own assets\Bootup.FPK: a
 * picture of every letter (font_sirona36.dds) and where each one is
 * (font_sirona36.fnt). Both are read from there as the game starts; nothing
 * of them is in this repository or a release. Anything that is not as
 * expected leaves the notice in the toolkit's own font.
 *
 * FPK:  u32 version, "FPK_", u32 count, then for each file: u32 name length,
 *       the name (each byte one too high, padded to 4 bytes), 8 bytes of
 *       file time, u32 size, u32 offset.
 * fnt:  u32 count, that many u16 characters, u32 picture width and height,
 *       float line height, then for each character six floats: u, v, width
 *       in pixels, width in u, and two kerning values. One more at the end,
 *       whose width is the space's.
 * dds:  DXT3, the letters white with a dark shadow on a clear ground.
 */
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "kernel.h"                 /* xbox_translate_path */

int xbox_D3D8SetNoticeFont(const unsigned char *rgba, unsigned width, unsigned height,
                           unsigned line, float middle, const short glyphs[95][3]);

#define NAME_MAX_LEN 96
#define CAP_MIDDLE 17.0f        /* of its 37-pixel line, the middle of a capital */

static uint32_t rd32(const unsigned char *p)
{
    return p[0] | (uint32_t)p[1] << 8 | (uint32_t)p[2] << 16 | (uint32_t)p[3] << 24;
}

static float rdf(const unsigned char *p)
{
    uint32_t v = rd32(p);
    float f;
    memcpy(&f, &v, sizeof f);
    return f;
}

/* One file of an FPK, by its lower-case name; NULL when it is not there or
 * larger than `most`. */
static unsigned char *fpk_read(FILE *f, const char *want, uint32_t most, uint32_t *size)
{
    unsigned char h[16], name[NAME_MAX_LEN + 4];
    uint32_t count, i;

    if (fseek(f, 0, SEEK_SET) || fread(h, 1, 12, f) != 12 || memcmp(h + 4, "FPK_", 4))
        return NULL;
    count = rd32(h + 8);
    for (i = 0; i < count && i < 4096; i++) {
        uint32_t n, k, padded;

        if (fread(h, 1, 4, f) != 4)
            return NULL;
        n = rd32(h);
        padded = (n + 3u) & ~3u;
        if (!n || n > NAME_MAX_LEN || fread(name, 1, padded, f) != padded ||
            fread(h, 1, 16, f) != 16)
            return NULL;
        for (k = 0; k < n; k++) {
            name[k]--;
            if (name[k] >= 'A' && name[k] <= 'Z')
                name[k] = (unsigned char)(name[k] + 32);
        }
        if (n == strlen(want) && !memcmp(name, want, n)) {
            unsigned char *data;

            *size = rd32(h + 8);
            if (!*size || *size > most || rd32(h + 12) > 0x7FFFFFFFu ||
                !(data = (unsigned char *)malloc(*size)))
                return NULL;
            if (fseek(f, (long)rd32(h + 12), SEEK_SET) || fread(data, 1, *size, f) != *size) {
                free(data);
                return NULL;
            }
            return data;
        }
    }
    return NULL;
}

/* The top `h` rows (a multiple of 4) of a DXT3 picture `w` wide, as RGBA. */
static void dxt3_decode(const unsigned char *src, unsigned w, unsigned h, unsigned char *out)
{
    unsigned bx, by, x, y;

    for (by = 0; by < h; by += 4) {
        for (bx = 0; bx < w; bx += 4, src += 16) {
            uint32_t c[2], bits = rd32(src + 12);
            int rgb[4][3], k;

            c[0] = src[8] | (uint32_t)src[9] << 8;
            c[1] = src[10] | (uint32_t)src[11] << 8;
            for (k = 0; k < 2; k++) {
                rgb[k][0] = (int)((c[k] >> 11) * 255 / 31);
                rgb[k][1] = (int)((c[k] >> 5 & 63) * 255 / 63);
                rgb[k][2] = (int)((c[k] & 31) * 255 / 31);
            }
            for (k = 0; k < 3; k++) {
                rgb[2][k] = (2 * rgb[0][k] + rgb[1][k]) / 3;
                rgb[3][k] = (rgb[0][k] + 2 * rgb[1][k]) / 3;
            }
            for (y = 0; y < 4; y++) {
                for (x = 0; x < 4; x++) {
                    unsigned char *o = out + ((by + y) * w + bx + x) * 4;
                    unsigned pick = bits >> (2 * (y * 4 + x)) & 3;
                    unsigned a = src[y * 2 + x / 2] >> (x & 1 ? 4 : 0) & 15;

                    o[0] = (unsigned char)rgb[pick][0];
                    o[1] = (unsigned char)rgb[pick][1];
                    o[2] = (unsigned char)rgb[pick][2];
                    o[3] = (unsigned char)(a * 17);
                }
            }
        }
    }
}

static int font_load(FILE *f)
{
    unsigned char *fnt = NULL, *dds = NULL, *rgba = NULL;
    uint32_t fnt_size = 0, dds_size = 0, n, i, w, h, line, rows, bottom = 0;
    short glyphs[95][3];            /* ' ' to '~': x, y, width */
    const unsigned char *rec;
    float lf;
    int ok = 0;

    memset(glyphs, 0, sizeof glyphs);
    if (!(fnt = fpk_read(f, "font_sirona36.fnt", 1u << 16, &fnt_size)) ||
        !(dds = fpk_read(f, "font_sirona36.dds", 1u << 22, &dds_size)))
        goto done;
    if (fnt_size < 4 || (n = rd32(fnt)) == 0 || n > 1000 ||
        fnt_size < 4 + 2 * n + 12 + 24 * (n + 1))
        goto done;
    rec = fnt + 4 + 2 * n;
    w = rd32(rec);
    h = rd32(rec + 4);
    lf = rdf(rec + 8);
    if (dds_size < 128 || memcmp(dds, "DDS ", 4) || memcmp(dds + 84, "DXT3", 4) ||
        rd32(dds + 16) != w || rd32(dds + 12) != h || !w || !h || w > 1024 || h > 1024 ||
        (w & 3) || (h & 3) || dds_size - 128 < w * h || !(lf >= 8.0f && lf <= 128.0f))
        goto done;
    line = (uint32_t)(lf + 0.5f);
    rec += 12;
    for (i = 0; i <= n; i++, rec += 24) {
        unsigned ch = i < n ? fnt[4 + 2 * i] | (unsigned)fnt[5 + 2 * i] << 8 : ' ';
        float u = rdf(rec), v = rdf(rec + 4), gw = rdf(rec + 8);

        if (ch < 32 || ch > 126 || !(gw >= 1.0f && gw <= 128.0f))
            continue;
        if (ch != ' ') {
            if (!(u >= 0.0f && u < 1.0f && v >= 0.0f && v < 1.0f))
                continue;
            glyphs[ch - 32][0] = (short)(u * (float)w + 0.5f);
            glyphs[ch - 32][1] = (short)(v * (float)h + 0.5f);
            if ((float)glyphs[ch - 32][0] + gw > (float)w || glyphs[ch - 32][1] + line > h)
                continue;
            if (glyphs[ch - 32][1] + line > bottom)
                bottom = glyphs[ch - 32][1] + line;
        }
        glyphs[ch - 32][2] = (short)(gw + 0.5f);
    }
    if (!bottom)
        goto done;
    /* Only as far down as plain letters go: the accented ones and the
     * controller's buttons are below. */
    rows = (bottom + 3u) & ~3u;
    if (!(rgba = (unsigned char *)malloc((size_t)w * rows * 4)))
        goto done;
    dxt3_decode(dds + 128, w, rows, rgba);
    ok = xbox_D3D8SetNoticeFont(rgba, w, rows, line, CAP_MIDDLE * lf / 37.0f, glyphs);
done:
    free(rgba);
    free(dds);
    free(fnt);
    return ok;
}

/* After xbox_path_init. */
void pirates_notice_font(void)
{
    static const char disc_path[] = "\\Device\\CdRom0\\assets\\Bootup.FPK";
    xbox_host_char path[1024];
    FILE *f = NULL;
    int ok = 0;

    /* Where the game itself would find it, however the folder spells it. */
    if (xbox_translate_path(disc_path, path, sizeof path / sizeof path[0]))
#if defined(_WIN32)
        f = _wfopen(path, L"rb");
#else
        f = fopen(path, "rb");
#endif
    if (f) {
        ok = font_load(f);
        fclose(f);
    }
    if (!ok)
        fprintf(stderr, "[PIRATES] the game's font was not read from %s; "
                "the start-up notice is in another\n", disc_path);
}
