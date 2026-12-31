"""The ground of the world from Poly Haven scans (CC0): eight layers that the shader mixes. Needs numpy, scipy and Pillow.

Usage: python3 ground.py <folder with the downloaded scans>. See README.md for the list.
Writes two 2 x 4 sheets, imported as texture arrays: ground_color.jpg and ground_normal.jpg.
"""
import os, sys
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "../nature")
N = 1024
# Scan, share of its own hues that stays, contrast of the light and dark spots.
# The order is that of the layers in overhaul_ground.gdshader. Layer 2 also covers the soil of the trenches.
LAYERS = [
    ("forrest_ground_01", 0.55, 0.30),    # meadow
    ("forest_leaves_03", 0.65, 0.42),     # forest litter
    ("brown_mud_03", 0.55, 0.20),         # trodden mud
    ("ganges_river_pebbles", 0.75, 0.38), # river pebbles
    ("rock_boulder_dry", 0.55, 0.24),     # rock
    ("stony_dirt_path", 0.60, 0.30),      # bare soil
    ("forest_ground_04", 0.50, 0.28),     # stony ground
    ("withered_grass", 0.60, 0.30),       # dry grass
]


def load(source, name, kind, mode="RGB"):
    folder = os.path.join(source, name)
    path = next(os.path.join(folder, f) for f in sorted(os.listdir(folder)) if f.startswith(kind + "."))
    return np.asarray(Image.open(path).convert(mode).resize((N, N), Image.LANCZOS)).astype(float) / 255


def paint(rgb, hues, contrast):
    """The color around a mean of 0.5, because the shader sets the tone. Wide stains go, or the tiles would show."""
    broad = np.dstack([gaussian_filter(rgb[..., c], 70, mode="wrap") for c in range(3)])
    rgb = rgb / np.maximum(broad, 0.02)
    grey = rgb.mean(-1, keepdims=True)
    hue = 1 + (rgb / np.maximum(grey, 0.05) - 1) * hues
    light = 1 + np.clip((grey - grey.mean()) / grey.std(), -2.6, 3.2) * contrast
    rgb = np.maximum(light, 0.08) * hue
    return np.clip(rgb / rgb.mean((0, 1)) * 0.5, 0, 1)


def ground(source):
    rows = (len(LAYERS) + 1) // 2
    color, normal = np.zeros((N * rows, N * 2, 3)), np.zeros((N * rows, N * 2, 3))
    for i, (name, hues, contrast) in enumerate(LAYERS):
        height = load(source, name, "Displacement", "L")
        low, high = np.percentile(height, (2, 98))
        height = np.clip((height - low) / max(high - low, 1e-3), 0, 1)
        at = (slice(i // 2 * N, (i // 2 + 1) * N), slice(i % 2 * N, (i % 2 + 1) * N))
        color[at] = paint(load(source, name, "Diffuse"), hues, contrast)
        # x and y of the normal stay in RG, and B holds the height.
        normal[at] = np.dstack([load(source, name, "nor_gl")[..., :2], height])
    for sheet, name in ((color, "ground_color.jpg"), (normal, "ground_normal.jpg")):
        Image.fromarray((sheet * 255).astype("uint8")).save(os.path.join(OUT, name), quality=92, subsampling=0)


if __name__ == "__main__":
    ground(sys.argv[1])
