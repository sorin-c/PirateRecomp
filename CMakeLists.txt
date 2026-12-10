cmake_minimum_required(VERSION 3.20)

# ============================================================================
# Sid Meier's Pirates! (Xbox) - Static Recompilation
#
# Built against the DirectXbox-Recomp toolkit, the xboxrecomp/ submodule
# unless XBOXRECOMP_DIR says otherwise. See README.md.
# ============================================================================

# C and C++: the runtime's renderer has C++ in it (the DXC loader, VMA),
# so the executable links with the C++ driver and its standard library.
# The game's own sources are all C.
project(pirates_recomp C CXX)

set(CMAKE_C_STANDARD 11)
set(CMAKE_C_STANDARD_REQUIRED ON)

# Common definitions
add_compile_definitions(
    WIN32_LEAN_AND_MEAN
    NOMINMAX
)

# ── xboxrecomp toolkit ──────────────────────────────────────────
#
# Option A: xboxrecomp as a subdirectory (simplest)
#   Place xboxrecomp/ next to your game project and use a relative path.
#
# Option B: find_package (if you install xboxrecomp system-wide)
#   find_package(xboxrecomp REQUIRED)
#
# The submodule by default; point this at another checkout to test a
# toolkit branch:
set(XBOXRECOMP_DIR "${CMAKE_CURRENT_SOURCE_DIR}/xboxrecomp" CACHE PATH
    "Path to the xboxrecomp toolkit root directory")

# ── Bring-up diagnostics ────────────────────────────────────────
#
# ebx/esi/edi are callee-saved on x86 and the recompiler keeps them in globals,
# so a function whose epilogue did not lift correctly corrupts its *caller*.
# There is no crash and no message where the failure happens: the caller
# carries on with a wrong loop cursor or a wrong `this` and faults somewhere
# unrelated, often several frames away.
#
# With this on, every call -- direct and indirect -- checks that ebx, esi and
# edi came back unchanged and that esp came back at least 4 higher, and names
# the offending function. Off by default because it costs a few compares per
# call; leave it on until a title boots.
#
# Directory scope, and set before add_subdirectory, deliberately: the check is
# emitted into generated game code but recomp_abi_violation_log() is compiled
# into xbox_kernel. Defining it on the game target alone builds the calls
# without the callee and fails to link.
option(RECOMP_ABI_CHECK "Verify callee-saved registers across every call" OFF)
if(RECOMP_ABI_CHECK)
    add_compile_definitions(RECOMP_ABI_CHECK)
    message(STATUS "ABI check enabled: callee-saved registers verified per call")
endif()

# Add xboxrecomp as a subdirectory -- this builds all 6 runtime libraries
# and provides the 'xboxrecomp' umbrella target to link against.
add_subdirectory(${XBOXRECOMP_DIR} ${CMAKE_BINARY_DIR}/xboxrecomp)

# ── Recompiled game executable ──────────────────────────────────

# Collect generated recompiled code.
# The recomp pipeline outputs files into src/recomp/gen/.
# With --split 250 (scripts/recompile.py's default), you get recomp_0000.c, recomp_0001.c, etc.
# CONFIGURE_DEPENDS so re-running the recompiler picks up added/removed files
# without a manual re-configure. A plain GLOB is evaluated once at configure
# time, so a newly generated file (an extra chunk, recomp_stubs_unresolved.c)
# is silently left out of the build and shows up as unresolved externals.
file(GLOB RECOMP_GEN_SOURCES CONFIGURE_DEPENDS "src/recomp/gen/*.c")

# Core game sources
set(GAME_SOURCES
    src/main.c
    src/recomp_manual.c
    src/notice_font.c       # the game's lettering for the start-up notice
    src/sea60_test.c        # sea_60's test harness (RECOMP_PIRATES_SEA60_TEST)
    # Add game-specific sources here, e.g.:
    # src/asset_loader.c
    # src/custom_renderer.c
)

# The recomp pipeline also generates a dispatch header and function declarations.
# These are included by the generated .c files:
#   src/recomp/gen/recomp_funcs.h    - extern declarations for all recompiled functions
#   src/recomp/recomp_dispatch.h     - binary search dispatch table
#   src/recomp/recomp_types.h        - register model, ICALL macros, MEM helpers

add_executable(${PROJECT_NAME}
    ${GAME_SOURCES}
    ${RECOMP_GEN_SOURCES}
)
# The guest hooks: every address in config/hooks/<TITLEID>.json must have its
# case in recomp_guest_hook (src/recomp_manual.c) and the other way round, or
# a hook runs no code or a case never runs. Checked on every build when a
# Python is found (the lift needs one anyway).
find_package(Python3 COMPONENTS Interpreter QUIET)
if(Python3_Interpreter_FOUND)
    add_custom_target(check_guest_hooks ALL
        COMMAND ${Python3_EXECUTABLE} ${CMAKE_CURRENT_SOURCE_DIR}/tools/check_guest_hooks.py
                ${CMAKE_CURRENT_SOURCE_DIR}/config/hooks/5454008F.json
                ${CMAKE_CURRENT_SOURCE_DIR}/src/recomp_manual.c
        COMMENT "Guest hooks: config/hooks against recomp_guest_hook"
        VERBATIM)
    add_dependencies(${PROJECT_NAME} check_guest_hooks)
endif()
# A windowed program on Windows (WinMain, no console); a plain executable
# elsewhere, whose main() hands the title its own thread (host_main_posix).
if(WIN32)
    set_target_properties(${PROJECT_NAME} PROPERTIES WIN32_EXECUTABLE ON)
endif()

# Link against the xboxrecomp umbrella target (all 6 runtime libraries)
target_link_libraries(${PROJECT_NAME} PRIVATE xboxrecomp)

# Include paths for generated recomp headers
target_include_directories(${PROJECT_NAME} PRIVATE
    ${CMAKE_CURRENT_SOURCE_DIR}/src
    ${CMAKE_CURRENT_SOURCE_DIR}/src/recomp
    ${XBOXRECOMP_DIR}/include
)

# Host libraries needed at link time. Off Windows the runtime libraries
# bring their own (pthreads, dl, SDL3 and its frameworks).
if(WIN32)
    target_link_libraries(${PROJECT_NAME} PRIVATE
        d3d11
        dxgi
        dxguid
        xinput
        winmm
        # Lets the fault handler resolve the host RIP back to the generated
        # function's symbol, i.e. to the guest function that faulted.
        dbghelp
    )
else()
    # The same for the POSIX fault report, which names a host pc with
    # dladdr: that sees only exported symbols, so export the generated
    # functions (-rdynamic on Linux; a Mach-O executable exports them as is).
    set_target_properties(${PROJECT_NAME} PROPERTIES ENABLE_EXPORTS ON)
endif()

# MSVC-specific: large address aware, increase section limit for big generated files
if(MSVC)
    target_link_options(${PROJECT_NAME} PRIVATE
        /LARGEADDRESSAWARE
        # A PDB in every configuration, so the crash handler's SymFromAddr can
        # name the generated function a host RIP is in. Linker-only: without
        # /Zi it holds public symbols -- every sub_XXXXXXXX -- and costs no
        # recompile of the large generated files.
        /DEBUG
    )
    # The generated code files can be very large. Increase object file section
    # limit, and compile them in parallel: MSBuild only parallelises across
    # projects, so without /MP the 36 generated files of a 36,000-function
    # title compile one after another on a single core.
    target_compile_options(${PROJECT_NAME} PRIVATE /bigobj /MP)

    # Drop MSVC's Debug runtime checks. /RTC1 traps a local read before its
    # first write, and lifted code does that deliberately: an fpo_leaf function
    # inherits its caller's frame, so it reads ebp before assigning it and
    # picks the value up from g_seh_ebp. That is correct by design here, but
    # /RTC1 cannot know it and aborts through a message box -- which never
    # reaches stderr, so the run looks like a silent hang at the first lifted
    # frame. Debug is the configuration bring-up uses, so this cannot stay on.
    string(REGEX REPLACE "/RTC[1csu]+" "" CMAKE_C_FLAGS_DEBUG "${CMAKE_C_FLAGS_DEBUG}")
endif()

# ── Game-specific additions ─────────────────────────────────────
#
# Add any game-specific libraries, loaders, or custom renderers below.
# Examples:
#
# # Custom texture loader for your game's format
# target_sources(${PROJECT_NAME} PRIVATE src/texture_loader.c)
#
# # If your game uses RenderWare, you may need a RW bridge layer
# target_sources(${PROJECT_NAME} PRIVATE src/rw_bridge.c)
#
# # Additional compile definitions for debugging
# target_compile_definitions(${PROJECT_NAME} PRIVATE
#     ENABLE_ICALL_TRACE=1
#     VERBOSE_KERNEL_LOG=1
# )
#
# # What the player's one Widescreen switch means for this game. Say it
# # once you know: a game with a 16:9 mode of its own needs only the console
# # flag (NATIVE); one without needs its camera widened (HOR_PLUS). REGISTER
# # is the vertex constant register holding its projection, 60 if left out.
# # A game nobody has described is treated as NATIVE, and looks stretched
# # if it is not. See src/config/CMakeLists.txt.
# recomp_title_widescreen(HOR_PLUS REGISTER 60)

# Sid Meier's Pirates! has a 16:9 mode of its own: at boot it reads the
# console's video flags through XGetVideoFlags (0x001AAB0D, called from
# 0x000FF4A6) and, with the widescreen bit set, creates a 720x480 back buffer
# and lays out its menus and camera for 16:9 (anamorphic, as the console
# does). So the player's Widescreen switch needs only the console flag.
# Checked with RECOMP_WIDESCREEN=1: title, main menu and the 3D scenes come
# out unstretched. The default stays 4:3 until the player turns it on.
#
# REGISTER 96: its vertex programs keep their projection at c96 (the
# console's c0), not the toolkit's default c60. The toolkit treats a program
# that does not read the projection register as screen-space 2D and, in 16:9,
# squeezes it about the middle to keep a 4:3 HUD in proportion. Pirates!'
# terrain programs were squeezed that way: at sea the land filled only the
# middle 84% of the screen, and the sea quads drawn by fixed function showed
# as plain strips at both edges.
if(COMMAND recomp_title_widescreen)
    recomp_title_widescreen(NATIVE REGISTER 96)
endif()

# The settings file: pirates.ini beside pirates_launcher.exe and
# pirates_recomp.exe, read by both, instead of the toolkit's per-user file
# (toolkit patch 0012). It is written with the defaults, commented, the
# first time either runs. src/settings_title.h adds the game's own lines
# (movies, the debug MINIGAMES menu, mute and the debugging switches); an
# environment variable still overrides any line.
if(TARGET xbox_config)
    target_compile_definitions(xbox_config PRIVATE
        RECOMP_TITLE_SETTINGS_FILE="pirates.ini"
        RECOMP_TITLE_SETTINGS_HEADER="${CMAKE_CURRENT_SOURCE_DIR}/src/settings_title.h"
        # Frame interpolation off unless pirates.ini or the F2 menu turns it
        # on (frame_interp = 2 shows 60 where the game runs at 30)
        RECOMP_TITLE_DEFAULT_FRAME_INTERP=1
        # Widescreen on in a new pirates.ini (Sorin, 22 Nov): the game has a
        # 16:9 mode of its own, and the resolution is offered as 16:9 sizes
        # (1920x1080, 2560x1440...), native by default (toolkit patch 0063)
        RECOMP_TITLE_DEFAULT_WIDESCREEN=1
        # LB and RB pull the triggers in the default pad bindings, as LT and
        # RT do (Sorin, 19 Nov); Black and White keep their keys (W, Q)
        RECOMP_TITLE_BUMPERS_AS_TRIGGERS=1
        # Half a host pixel of screen-space offset, not half a game pixel
        # (toolkit patch 0021): the game draws its full-screen 2D from 0, and
        # at a higher resolution_scale the half-game-pixel offset left a line
        # of the clear colour along the top and left of the picture.
        RECOMP_TITLE_PIXEL_OFFSET_SCALED=1
        # And the last eight game rows left off the screen (toolkit patch
        # 0025): the game paints its sea a grey-lavender there, on the
        # console too. In widescreen, the main menu's first four columns
        # (patch 0028). On xbox_config, not xbox_d3d8, so a release's
        # prebuilt renderer reads them too (patch 0032).
        RECOMP_TITLE_CROP_BOTTOM=8
        RECOMP_TITLE_CROP_LEFT_WIDE=4)
endif()

# The launcher (the toolkit's src/launcher): resolution, widescreen, frame
# rate, fullscreen and the controls, written to the file the game reads,
# then the game started. Beside the game's executable, as pirates_launcher.
# In the release's sea look (as release/pirates.json's "look" says) with the
# Jolly Roger icon (src/icon, from tools/icon/make_icon.py), in a developer's
# build as in a release, with the F2 Display tab's own lines (frame rate, HUD
# layout, water reflections) on its Graphics tab (src/launcher_rows.h), and
# no System Link tab (NO_SYSLINK): Sorin asked for it gone.
# The game's own window and executable get the same Jolly Roger instead of
# the toolkit's icon (toolkit patch 0093): the .ico as the Windows resource
# its window class and the taskbar load, the RGBA header for an SDL window.
set(XBOXRECOMP_TITLE_ICON "${CMAKE_CURRENT_SOURCE_DIR}/src/icon/pirates.ico")
set(XBOXRECOMP_TITLE_ICON_RGBA "${CMAKE_CURRENT_SOURCE_DIR}/src/icon/pirates_icon.h")

if(COMMAND recomp_add_launcher AND NOT ANDROID)
    recomp_add_launcher(pirates_launcher $<TARGET_FILE_NAME:${PROJECT_NAME}>
        LOOK sea
        NO_SYSLINK
        HOME_URL "https://github.com/sorin-c/PirateRecomp"
        ICON "${CMAKE_CURRENT_SOURCE_DIR}/src/icon/pirates.ico"
        ICON_RGBA "${CMAKE_CURRENT_SOURCE_DIR}/src/icon/pirates_icon.h"
        ROWS "${CMAKE_CURRENT_SOURCE_DIR}/src/launcher_rows.h")
endif()
