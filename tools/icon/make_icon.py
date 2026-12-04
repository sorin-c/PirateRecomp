"""Make PirateRecomp's icon (launcher and game) from the Jolly Roger flag Sorin chose.

    python3 tools/icon/make_icon.py

Reads src/icon/jolly-roger-flag.png (the flag, white skull and crossed bones
on black) and writes src/icon/pirates.ico, the PNGs in src/icon/png/ and
src/icon/pirates_icon.h (the 64-pixel image as RGBA bytes, for an SDL
window). The toolkit's recomp_add_launcher(... ICON ...) puts them on the
launcher, and XBOXRECOMP_TITLE_ICON(_RGBA) in CMakeLists.txt on the game's
executable and window. Needs Pillow.

The icon is the flag's skull and bones, cropped square around them, on a
black tile with rounded corners.
"""

from pathlib import Path

from PIL import Image, ImageDraw

OUT = Path(__file__).resolve().parents[2] / "src" / "icon"
SIZES = [16, 24, 32, 48, 64, 128, 256]
MARGIN = 0.07          # of the tile, around the skull and bones
CORNER = 0.16          # the tile's corner radius, of its side


def tile(flag, source):
    """The skull and bones, square, on a rounded black tile, at 1024 pixels."""
    big = 1024
    box = flag.convert("L").point(lambda v: 255 if v > 128 else 0).getbbox()
    if box is None:
        raise SystemExit(f"make_icon: {source} has no light pixels (the skull and "
                         "bones are found as what is brighter than mid grey)")
    cx, cy = (box[0] + box[2]) / 2, (box[1] + box[3]) / 2
    side = max(box[2] - box[0], box[3] - box[1]) / (1 - 2 * MARGIN)
    crop = flag.convert("RGB").crop((round(cx - side / 2), round(cy - side / 2),
                                     round(cx + side / 2), round(cy + side / 2)))
    art = crop.resize((big, big), Image.LANCZOS).convert("RGBA")
    mask = Image.new("L", (big, big), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, big - 1, big - 1),
                                           radius=round(big * CORNER), fill=255)
    art.putalpha(mask)
    return art


def main():
    source = OUT / "jolly-roger-flag.png"
    big = tile(Image.open(source), source)
    (OUT / "png").mkdir(parents=True, exist_ok=True)
    images = {}
    for size in SIZES:
        images[size] = big.resize((size, size), Image.LANCZOS)
        images[size].save(OUT / "png" / f"{size}.png", optimize=True)
    images[256].save(OUT / "pirates.ico", sizes=[(s, s) for s in SIZES],
                     append_images=[images[s] for s in SIZES[:-1]])
    rgba = images[64].tobytes()
    lines = [", ".join(f"0x{b:02X}" for b in rgba[i:i + 16]) + ","
             for i in range(0, len(rgba), 16)]
    (OUT / "pirates_icon.h").write_text(
        "/* PirateRecomp's icon (launcher and game), 64x64 RGBA, for SDL_SetWindowIcon.\n"
        " * Written by tools/icon/make_icon.py: edit that, not this. */\n"
        "#ifndef PIRATES_ICON_H\n#define PIRATES_ICON_H\n\n"
        "#define RECOMP_ICON_SIZE 64\n\n"
        f"static const unsigned char recomp_icon_rgba[{len(rgba)}] = {{\n    "
        + "\n    ".join(lines) + "\n};\n\n#endif\n", newline="\n")


if __name__ == "__main__":
    main()
