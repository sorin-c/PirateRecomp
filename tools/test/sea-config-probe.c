/* Optional child for safe-paths.tests.ps1 -ConfigProbe. Build with the
 * patched toolkit reader only, with no game or title settings defaults:
 * clang tools/test/sea-config-probe.c xboxrecomp/src/config/recomp_config.c
 *       -I xboxrecomp/src/config -ladvapi32 -o <test temp>/sea-config-probe.exe
 */
#include "recomp_config.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

int main(void)
{
    const char *ini = getenv("RECOMP_DISPLAY_CONFIG");
    const char *expected = getenv("SEA60_TEST_INI");
    const char *flip = getenv("RECOMP_PIRATES_SEA60_FLIP");
    const char *path;
    int saved;

    /* Refuse to load any settings if the driver sent an unexpected path. */
    if (!ini || !expected || strcmp(ini, expected) || !flip || strcmp(flip, "0=120"))
        return 2;
    path = recomp_config_path();
    if (!path || strcmp(path, expected))
        return 2;
    printf("path=%s\nbefore=%d\ngame_fps=%d\n", path,
           recomp_config_int("RECOMP_PIRATES_SEA_FPS", "sea_fps", -1),
           recomp_config_int("RECOMP_PIRATES_GAME_FPS", "game_fps", -1));
    saved = recomp_config_set("sea_fps", flip + 2);
    printf("saved=%d\nafter=%d\n", saved,
           recomp_config_int("RECOMP_PIRATES_SEA_FPS", "sea_fps", -1));
    return 0;
}
