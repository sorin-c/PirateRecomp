/*
 * launcher_rows.h -- Sid Meier's Pirates!' own lines on the launcher's
 * Graphics tab (recomp_add_launcher ... ROWS, the toolkit's
 * src/launcher/launcher.h LauncherTitleRow). The same keys, values and
 * names as the F2 menu's Display tab, so the two always agree; the keys
 * are src/settings_title.h's.
 */
#ifndef PIRATES_LAUNCHER_ROWS_H
#define PIRATES_LAUNCHER_ROWS_H

static const LauncherTitleRow launcher_title_rows[] = {
    { "game_fps", "Frame rate",
      "Frames a second in every scene, at the game's normal speed. Console runs each at its own.",
      { "30", "60", "90", "120", "144", "240", "0", NULL },
      { "Console (30)", "60", "90", "120", "144", "240", "Unlocked", NULL },
      /* A pirates.ini from before game_fps: each scene still at its old
       * default follows the new line, as pirates_fps_settings_upgrade does
       * at the game's start (src/recomp_manual.c). */
      { "sea_fps", "30", "battle_fps", "30", "land_fps", "30", "duel_fps", "30",
        "town_fps", "30", "sneak_fps", "30", "dance_fps", "60", "menu_fps", "60", NULL } },
    { "hud_layout", "HUD layout",
      "Where the HUD sits in widescreen: out at the corners, or in the middle 4:3 as on the console.",
      { "edges", "centered", NULL },
      { "Anchored to edges", "Centered 4:3", NULL }, { NULL } },
    { "water_reflection", "Water reflections",
      "The ship's reflection in the sea: the console's faint smear, or four times larger.",
      { "1", "clear", NULL },
      { "Console", "Improved", NULL }, { NULL } },
    { "flag_wave", "Waving flags",
      "The ships' flags ripple and flap in the wind, or stay nearly flat as on the console.",
      { "1", "0", NULL },
      { "On", "Off", NULL }, { NULL } },
};

#endif
