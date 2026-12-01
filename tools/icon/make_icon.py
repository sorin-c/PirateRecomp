"""Draw PirateRecomp's launcher icon and render it at the sizes Windows uses.

    python3 tools/icon/make_icon.py

Writes src/icon/pirates.svg (the source), src/icon/pirates.ico, the PNGs in
src/icon/png/ and src/icon/pirates_icon.h (the 64-pixel image as RGBA bytes,
for an SDL window). The toolkit's recomp_add_launcher(... ICON ...) puts them
on the launcher. Needs cairosvg and Pillow.

The mark is our own: a skull and crossed bones (a Jolly Roger) in bone white
on a dark sea-blue tile with a brass rim, the launcher's sea look.
"""

import io
import math
from pathlib import Path

import cairosvg
from PIL import Image

OUT = Path(__file__).resolve().parents[2] / "src" / "icon"
SIZES = [16, 24, 32, 48, 64, 128, 256]
BONE = "#EFE4C8"
HOLE = "#0B1824"


def bone(x1, y1, x2, y2, width=17, knob=12):
    """A bone from (x1, y1) to (x2, y2): a rounded shaft, two knobs each end."""
    dx, dy = x2 - x1, y2 - y1
    length = math.hypot(dx, dy)
    px, py = -dy / length, dx / length
    ux, uy = dx / length, dy / length
    out = [f'<line x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}" stroke="{BONE}" '
           f'stroke-width="{width}" stroke-linecap="round"/>']
    for x, y, sign in ((x1, y1, 1), (x2, y2, -1)):
        for side in (1, -1):
            cx = x + px * side * 9 - ux * sign * 2
            cy = y + py * side * 9 - uy * sign * 2
            out.append(f'<circle cx="{cx:.1f}" cy="{cy:.1f}" r="{knob}" fill="{BONE}"/>')
    return "".join(out)


def svg():
    teeth = "".join(f'<rect x="{x}" y="158" width="6" height="18" rx="2"/>'
                    for x in (110, 125, 140))
    return f"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" width="256" height="256">
  <!-- PirateRecomp's launcher icon, drawn by tools/icon/make_icon.py: edit that, not this. -->
  <defs>
    <linearGradient id="sea" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#1B3A57"/><stop offset="1" stop-color="#07111C"/></linearGradient>
    <linearGradient id="brass" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#F0CF8C"/><stop offset="1" stop-color="#8C6C34"/></linearGradient>
    <linearGradient id="skull" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#FBF4E2"/><stop offset="1" stop-color="#D8C9A4"/></linearGradient>
  </defs>
  <rect x="8" y="8" width="240" height="240" rx="46" fill="url(#sea)" stroke="url(#brass)" stroke-width="10"/>
  {bone(66, 164, 190, 222)}
  {bone(190, 164, 66, 222)}
  <g fill="url(#skull)">
    <circle cx="128" cy="98" r="60"/>
    <rect x="96" y="122" width="64" height="58" rx="16"/>
  </g>
  <g fill="{HOLE}">
    <ellipse cx="105" cy="102" rx="16" ry="18"/>
    <ellipse cx="151" cy="102" rx="16" ry="18"/>
    <path d="M128 124 L137 142 L119 142 Z"/>
    {teeth}
  </g>
</svg>
"""


def render(text, size):
    png = cairosvg.svg2png(bytestring=text.encode(), output_width=size, output_height=size)
    return Image.open(io.BytesIO(png)).convert("RGBA")


def main():
    text = svg()
    (OUT / "png").mkdir(parents=True, exist_ok=True)
    (OUT / "pirates.svg").write_text(text, newline="\n")
    images = {}
    for size in SIZES:
        images[size] = render(text, size)
        images[size].save(OUT / "png" / f"{size}.png", optimize=True)
    images[256].save(OUT / "pirates.ico", sizes=[(s, s) for s in SIZES],
                     append_images=[images[s] for s in SIZES[:-1]])
    rgba = images[64].tobytes()
    lines = [", ".join(f"0x{b:02X}" for b in rgba[i:i + 16]) + ","
             for i in range(0, len(rgba), 16)]
    (OUT / "pirates_icon.h").write_text(
        "/* PirateRecomp's launcher icon, 64x64 RGBA, for SDL_SetWindowIcon.\n"
        " * Written by tools/icon/make_icon.py: edit that, not this. */\n"
        "#ifndef PIRATES_ICON_H\n#define PIRATES_ICON_H\n\n"
        "#define RECOMP_ICON_SIZE 64\n\n"
        f"static const unsigned char recomp_icon_rgba[{len(rgba)}] = {{\n    "
        + "\n    ".join(lines) + "\n};\n\n#endif\n", newline="\n")


if __name__ == "__main__":
    main()
