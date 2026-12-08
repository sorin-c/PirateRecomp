/*
 * settings_title.h -- Sid Meier's Pirates!' own lines in pirates.ini.
 *
 * Included by the toolkit's settings writer (xboxrecomp/src/config/
 * recomp_config.c, RECOMP_TITLE_SETTINGS_HEADER from CMakeLists.txt), which
 * appends these after its own lines and keeps the value each key already
 * has in the file, so a save from the launcher does not drop them. The game
 * reads them with recomp_config_bool/_lookup, and the environment variable
 * named in each comment still overrides the file.
 */
#ifndef PIRATES_SETTINGS_TITLE_H
#define PIRATES_SETTINGS_TITLE_H

static const struct {
    const char *key;
    const char *def;
    const char *comment;
} recomp_title_settings[] = {
    { "skip_intro", "1",
      "# ---- Sid Meier's Pirates! ----\n"
      "#\n"
      "# Movies. 1 skips every movie (the 2K and Firaxis logos, the title movie\n"
      "# and the story movies of a new game); intro skips only the logos and\n"
      "# the title movie; 0 plays them all, as the disc does.\n"
      "#                                         [RECOMP_PIRATES_SKIP_INTRO]\n" },
    { "skip_legal", "1",
      "# The legal screen at boot (the copyright lines, the ESRB notice and the\n"
      "# Bink and Miles logos): 1 skips it, 0 shows it as the disc does (five\n"
      "# seconds, longer if the main menu is still loading).\n"
      "#                                         [RECOMP_PIRATES_SKIP_LEGAL]\n" },
    { "hud_layout", "edges",
      "# The HUD in widescreen: edges (the default) moves the crew, food,\n"
      "# compass and the battle bars out to the corners of the screen;\n"
      "# centered keeps them where the console draws them, in the middle 4:3\n"
      "# of the picture. No effect at 4:3. Applies at once from the F2 menu.\n"
      "#                                         [RECOMP_PIRATES_HUD_LAYOUT]\n" },
    { "hide_compass", "0",
      "# 1 hides the compass (and its needle) at sea and in ship battles;\n"
      "# 0, the default, shows it. Applies at once from the F2\n"
      "# menu (Game > Hide compass).\n"
      "#                                       [RECOMP_PIRATES_HIDE_COMPASS]\n" },
    { "game_fps", "30",
      "# Experimental: the game's frame rate, in every scene, at the game's own\n"
      "# speed: 30 or console (the default) runs each scene at the console's\n"
      "# rate (30 at sea, in battles, duels, the sneak, 33 in towns, 60 in menus\n"
      "# and the dancing); 60, 90, 120, 144 or 240 run them all that many times\n"
      "# a second; 0 is unlocked (as fast as the PC draws it). Above 60 a\n"
      "# scene is paced by the PC's clock, so a monitor that refreshes that\n"
      "# fast (or variable refresh) shows every frame. Each scene below follows\n"
      "# it unless its own line says a rate.\n"
      "# Applies at once from the F2 menu (Display > Frame rate).\n"
      "#                                            [RECOMP_PIRATES_GAME_FPS]\n" },
    { "sea_fps", "default",
      "# Each scene's own frame rate, over game_fps (the F2 menu's Debug tab):\n"
      "# default (No override) follows game_fps; 30 is the console's rate\n"
      "# (33 in towns, 60 for the dancing and the menus, the lowest those\n"
      "# take); 60, 90, 120, 144 or 240; 0 unlocked. Each applies at once.\n"
      "# A file from before game_fps had every scene at its console rate:\n"
      "# the game makes those default at its next start.\n"
      "#\n"
      "# Sailing: the ship, the wind, other ships and the calendar.\n"
      "#                                             [RECOMP_PIRATES_SEA_FPS]\n" },
    { "battle_fps", "default",
      "# Ship battles: ships, cannonballs, wind and timers (slow motion too).\n"
      "#                                          [RECOMP_PIRATES_BATTLE_FPS]\n" },
    { "land_fps", "default",
      "# Land battles: the troops, their fights, the flags and timers.\n"
      "#                                            [RECOMP_PIRATES_LAND_FPS]\n" },
    { "sneak_fps", "default",
      "# Sneaking into a town: you, the guards, the camera and timers.\n"
      "#                                           [RECOMP_PIRATES_SNEAK_FPS]\n" },
    { "duel_fps", "default",
      "# Sword duels: the fighters, their swings, the crowd and the camera.\n"
      "#                                            [RECOMP_PIRATES_DUEL_FPS]\n" },
    { "dance_fps", "default",
      "# The dancing, still with the music (never below its console 60).\n"
      "#                                           [RECOMP_PIRATES_DANCE_FPS]\n" },
    { "town_fps", "default",
      "# A town's rooms: the tavern, the governor's (the console's 33).\n"
      "#                                            [RECOMP_PIRATES_TOWN_FPS]\n" },
    { "menu_fps", "default",
      "# The front end: the title, the main menu, the new career pages,\n"
      "# loading and saving (never below its console 60).\n"
      "#                                            [RECOMP_PIRATES_MENU_FPS]\n" },
    { "water_reflection", "1",
      "# The ship's reflection in the sea: 1 (the default) as the console\n"
      "# draws it, a faint rippled smear; clear (Improved in the F2 menu)\n"
      "# draws it four times larger with gentler ripples. Applies at the\n"
      "# next start.\n"
      "#                                    [RECOMP_PIRATES_WATER_REFLECTION]\n" },
    { "ui_upscale", "1",
      "# Sharper 2D: the menus, the HUD and the text, drawn from textures\n"
      "# made for a 480-line screen, are enlarged with a sharper filter than\n"
      "# the graphics card's (4x above 1200 lines, 2x above 480) where no\n"
      "# texture pack replaces them. 0 draws them as before.\n"
      "#                                                 [RECOMP_UI_UPSCALE]\n" },
    { "texture_pack", "1",
      "# A folder of replacement 2D textures, PNGs named by the key in a\n"
      "# dump's file name (below), drawn at their own size in place of the\n"
      "# game's: 1 is the folder textures beside this file, 0 none, or a\n"
      "# folder of your own. Read at start.            [RECOMP_TEXTURE_PACK]\n" },
    { "texture_dump", "0",
      "# Write each 2D texture the game draws (menus, HUD, fonts) once as a\n"
      "# PNG, to make a texture pack from: 1 is the folder texture_dump\n"
      "# beside this file, 0 off, or a folder of your own.\n"
      "#                                               [RECOMP_TEXTURE_DUMP]\n" },
    { "sea_60", "0",
      "# The setting before sea_fps: 1 sails at 60 while sea_fps is 30.\n"
      "#                                              [RECOMP_PIRATES_SEA_60]\n" },
    { "minigames", "0",
      "# The developers' MINIGAMES (*DEBUG!*) entry in the main menu: start a\n"
      "# sword duel, dancing, the town sneak, a land battle and the rest\n"
      "# directly. 0 hides it, as the retail game does.\n"
      "#                                          [RECOMP_PIRATES_MINIGAMES]\n" },
    { "treasure_map", "0",
      "# Debug: give a buried-treasure map, as the mysterious traveller sells\n"
      "# one, when a town menu opens and no treasure hunt is under way. The\n"
      "# number is how many pieces to buy (2 makes a whole map); 0 is off.\n"
      "#                                       [RECOMP_PIRATES_TREASURE_MAP]\n" },
    { "test_probe", "",
      "# Debug: a folder where the game writes where the ships are (at sea and\n"
      "# in a ship battle) and reads teleport.txt to move your ship, for test\n"
      "# scripts that play by themselves. Empty is off.\n"
      "#                                        [RECOMP_PIRATES_TEST_PROBE]\n" },
    { "mute", "0",
      "# Play with no sound (the game still runs its audio).  [RECOMP_MUTE]\n" },
    { "background_input", "0",
      "# 1 lets the keyboard, the pads and the mouse reach the game while\n"
      "# another window is in front; 0 reads them only while the game's\n"
      "# window has the focus.                     [RECOMP_BACKGROUND_INPUT]\n" },
    { "guest_lock", "1",
      "# ---- Debugging: leave these alone unless asked ----\n"
      "#\n"
      "# Run one game thread at a time, as on the console's single CPU. 0 lets\n"
      "# them run in parallel, which froze or crashed about half of the visits\n"
      "# to a governor.                                   [RECOMP_GUEST_LOCK]\n" },
    { "log_buffer", "1",
      "# Buffer the log. 0 writes every line at once: much slower loading, but\n"
      "# a crash keeps every line before it.       [RECOMP_PIRATES_LOG_BUFFER]\n" },
    { "cache_pause", "0",
      "# 1 pauses the disc-to-cache copy while movies would play, as the\n"
      "# console does; with movies skipped that froze a first load on a fresh\n"
      "# save folder.                              [RECOMP_PIRATES_CACHE_PAUSE]\n" },
};

#endif
