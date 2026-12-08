"""Run texup's upscaler over dumped 2D textures into a texture pack folder.
usage: upscale_pack.py <dump dir> <pack dir> [model]   (model: remacri | realesrgan-x4plus)
Transparent texels take the colour of the nearest opaque one first, so the
model never sees (and smears in) whatever colour hides under alpha 0."""
import sys, os, glob
import numpy as np
from PIL import Image, ImageFilter
from texup.engine import load_upscaler

def bleed(rgba):
    a = rgba[..., 3]
    if a.min() > 0:
        return rgba
    rgb = rgba[..., :3].astype(np.float32)
    known = a > 0
    if not known.any():
        return rgba
    out = rgb.copy()
    mask = known.astype(np.float32)
    acc = rgb * mask[..., None]
    w = mask.copy()
    # grow colour outwards a step at a time (box blur of colour*mask / mask)
    for _ in range(64):
        if (w > 0).all():
            break
        acc = sum(np.roll(np.roll(acc, dy, 0), dx, 1) for dy in (-1, 0, 1) for dx in (-1, 0, 1))
        w = sum(np.roll(np.roll(w, dy, 0), dx, 1) for dy in (-1, 0, 1) for dx in (-1, 0, 1))
        fill = (~known) & (w > 0)
        out[fill] = acc[fill] / w[fill][:, None]
        known = known | fill
        acc = out * known[..., None]
        w = known.astype(np.float32)
    res = rgba.copy()
    res[..., :3] = np.clip(out + 0.5, 0, 255).astype(np.uint8)
    return res

src, dst = sys.argv[1], sys.argv[2]
model = sys.argv[3] if len(sys.argv) > 3 else "remacri"
os.makedirs(dst, exist_ok=True)
up = load_upscaler(model)
for f in sorted(glob.glob(os.path.join(src, "*.png"))):
    o = os.path.join(dst, os.path.basename(f))
    if os.path.exists(o):
        continue
    rgba = np.asarray(Image.open(f).convert("RGBA"))
    big = up.run(bleed(rgba), max_size=4096)
    Image.fromarray(big, "RGBA").save(o)
    print(os.path.basename(f), rgba.shape[1], "x", rgba.shape[0], "->", big.shape[1], "x", big.shape[0], flush=True)
