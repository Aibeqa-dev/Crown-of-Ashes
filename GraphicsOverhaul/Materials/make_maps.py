"""Builds the maps of the experimental building materials.

Usage: python3 make_maps.py <folder with Poly Haven scans>
Every scan is a folder with Diffuse, nor_gl, Rough and AO at 1K. All five are CC0:
rough_wood, rock_boulder_dry, rough_plaster_broken, castle_wall_slates, thatch_roof_angled.

The scans and their framing are those of art/ash/fabric, so the new maps fit the UVs of the game models.
*_grain: grey, or nearly, because the models carry the paint in vertex colors. Twice the size of the game maps.
*_orm: red ambient occlusion, green roughness, blue metal.
"""
import os, sys
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "textures")
FABRIC = os.path.join(HERE, "../../art/ash/fabric")
N = 1024
# Average of the stain maps, repeated in material_overhaul.gd.
STAIN = 0.82
# scan, mean and spread of the grain as in art/forge/scans.py, stain removal, mean and spread of the roughness
SURFACES = {
    "timber": ("rough_wood", 0.80, 0.17, (0.6, 120), 0.74, 0.13),
    "stone": ("rock_boulder_dry", 0.82, 0.15, (0.6, 120), 0.78, 0.12),
    "plaster": ("rough_plaster_broken", 0.88, 0.085, (0.6, 120), 0.90, 0.06),
    "masonry": ("castle_wall_slates", 0.74, 0.21, (0.8, 100), 0.74, 0.15),
    "thatch": ("thatch_roof_angled", 0.72, 0.21, (0.8, 100), 0.90, 0.07),
}


def read(folder, kind, mode="RGB"):
    name = next(f for f in sorted(os.listdir(folder)) if f.startswith(kind + "."))
    image = Image.open(os.path.join(folder, name))
    if image.mode.startswith("I"):
        image = Image.fromarray((np.asarray(image) / 257).astype("uint8"))
    return np.asarray(image.convert(mode).resize((N, N), Image.LANCZOS)).astype(np.float32) / 255


def write(name, pixels):
    Image.fromarray((np.clip(pixels, 0, 1) * 255).astype("uint8")).save(os.path.join(OUT, name), quality=92, subsampling=0)


def spread(values, mean, deviation, low=-3.0, high=2.0):
    return np.clip((values - values.mean()) / max(values.std(), 1e-4), low, high) * deviation + mean


def scans(source):
    for name, (scan, mean, deviation, (share, width), rough, rough_spread) in SURFACES.items():
        folder = os.path.join(source, scan)
        color = read(folder, "Diffuse")
        grey = color.mean(-1)
        tone = np.repeat(spread(grey - share * gaussian_filter(grey, width, mode="wrap"), mean, deviation, -3.0, 1.5)[..., None], 3, -1)
        if name in ("masonry", "thatch"):
            hue = color.mean((0, 1)) / grey.mean()
            tone = tone * np.clip(color / np.maximum(grey, 0.02)[..., None] / hue, 0.75, 1.3) * (1.0, 0.985, 0.95)
        write(name + "_grain.jpg", tone)
        write(name + "_normal.jpg", read(folder, "nor_gl"))
        shade = read(folder, "AO", "L")
        write(name + "_orm.jpg", np.stack([shade, spread(read(folder, "Rough", "L"), rough, rough_spread), np.zeros_like(shade)], -1))


def iron():
    """Forged iron: worn bright where hands and hammers touch it, dull rust in broad patches."""
    grain = np.asarray(Image.open(os.path.join(FABRIC, "metal_grain.png")).convert("L").resize((N, N), Image.LANCZOS)).astype(np.float32) / 255
    noise = np.random.default_rng(4).normal(size=(N, N)).astype(np.float32)
    patches = sum(w * spread(gaussian_filter(noise, s, mode="wrap"), 0, 1) for s, w in ((60, 0.55), (22, 0.3), (6, 0.15)))
    rust = 1 / (1 + np.exp(-(patches - 0.75) * 6))
    write("metal_orm.jpg", np.stack([np.ones_like(rust), spread(grain, 0.40, 0.09) * (1 - rust) + 0.86 * rust, 0.95 - 0.85 * rust], -1))


def weather():
    """Slow stains over whole walls: soot and rain runs, with a breath of moss in the second file. Both average to the
    same grey, which the material divides out, so a wall gets patches without getting darker."""
    rng = np.random.default_rng(11)
    layer = lambda size: spread(sum(w * spread(gaussian_filter(rng.normal(size=(512, 512)).astype(np.float32), s, mode="wrap"), 0, 1) for s, w in size), 0, 1)
    dark, moss, fine = layer(((46, 0.6), (18, 0.4))), layer(((38, 0.6), (12, 0.4))), layer(((4, 0.6), (1.5, 0.4)))
    light = np.clip(STAIN + 0.085 * dark + 0.03 * fine, 0.5, 1.0)[..., None]
    dirt = np.clip(-dark, 0, 2)[..., None] * 0.5
    soot = light * (1 - dirt * np.array([0.02, 0.07, 0.14], np.float32))
    green = np.clip((moss - 0.8) * 0.5 + 0.06 * fine, 0, 0.45)[..., None]
    write("stains.jpg", soot * STAIN / soot.mean())
    grown = soot * ((1 - green) + green * np.array([0.74, 0.86, 0.52], np.float32))
    write("stains_moss.jpg", grown * STAIN / grown.mean())


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    scans(sys.argv[1])
    iron()
    weather()
