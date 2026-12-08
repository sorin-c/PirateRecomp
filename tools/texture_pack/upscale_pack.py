"""Run texup's upscaler over dumped 2D textures into a texture pack folder.
usage: upscale_pack.py <dump dir> <pack dir> [model]   (model: remacri | realesrgan-x4plus)
Transparent texels take the colour of the nearest opaque one first, so the
model never sees (and smears in) whatever colour hides under alpha 0."""
import sys, os, glob
import numpy as np
from PIL import Image, ImageFilter
from texup.engine import load_upscaler

def box3(x):
    """Sum over each texel's 3x3 neighbourhood; outside the image counts as
    nothing (no wrap, so one edge of an atlas never colours the other)."""
    pad = [(1, 1), (1, 1)] + [(0, 0)] * (x.ndim - 2)
    p = np.pad(x, pad)
    h, w = x.shape[:2]
    return sum(p[dy:dy + h, dx:dx + w] for dy in range(3) for dx in range(3))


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
        if known.all():
            break
        acc = box3(acc)
        w = box3(w)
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
