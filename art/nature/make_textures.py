"""Bakes the tileable textures used by the nature shaders. Requires numpy and Pillow.

water_waves.png  RG surface slope, B wave height, A foam noise
leaf_fields.png  R broad-leaf mask, G broad-leaf shade, B needle mask, A needle shade
"""
from pathlib import Path

import numpy as np
from PIL import Image

HERE = Path(__file__).parent


def waves(size=512):
    rng = np.random.default_rng(1848)
    axis = np.arange(size) / size
    x, y = np.meshgrid(axis, axis)
    height, dx, dy = np.zeros((3, size, size))
    # Whole wave counts per tile keep the pattern seamless.
    for _ in range(110):
        length = rng.uniform(3.0, 30.0)
        angle = rng.normal(0.6, 0.75)
        kx, ky = np.rint(length * np.cos(angle)), np.rint(length * np.sin(angle))
        k = np.hypot(kx, ky)
        if k < 2:
            continue
        phase = 2 * np.pi * (kx * x + ky * y + rng.random())
        power = k ** -1.35
        height += power * np.sin(phase)
        dx += power * k * 0.1 * np.cos(phase) * kx / k
        dy += power * k * 0.1 * np.cos(phase) * ky / k
    foam = noise(size, rng, 7, 5)
    slope = 3.2 * max(dx.std(), dy.std())
    channels = [0.5 + 0.5 * dx / slope, 0.5 + 0.5 * dy / slope, 0.5 + height / (6.4 * height.std()), foam]
    save("water_waves.png", channels)


def noise(size, rng, first, octaves):
    """Seamless fractal value noise in 0..1."""
    total = np.zeros((size, size))
    for octave in range(octaves):
        count = first * 2 ** octave
        grid = rng.random((count, count))
        at = np.arange(size) * count / size
        cell = at.astype(int)
        t = at - cell
        t = t * t * (3 - 2 * t)
        after = (cell + 1) % count
        rows = grid[cell] * (1 - t)[:, None] + grid[after] * t[:, None]
        total += (rows[:, cell] * (1 - t) + rows[:, after] * t) * 0.55 ** octave
    return (total - total.min()) / np.ptp(total)


def leaves(count, length, width, seed, spread, size=512):
    """Stamps overlapping leaves; later stamps cover earlier ones and get lighter."""
    rng = np.random.default_rng(seed)
    mask, shade = np.zeros((2, size, size))
    reach = int(length + 2)
    v, u = np.mgrid[-reach:reach + 1, -reach:reach + 1].astype(float)
    for index in range(count):
        angle = np.pi / 2 + rng.normal(0, spread)
        along = (u * np.cos(angle) + v * np.sin(angle)) / length
        across = (-u * np.sin(angle) + v * np.cos(angle)) / width
        profile = np.clip(1 - along ** 2, 0, 1) * (1 - 0.35 * along)
        inside = np.abs(across) < profile
        vein = 1 - 0.28 * np.exp(-(across / 0.13) ** 2)
        tone = (0.34 + 0.66 * index / count) * (0.80 + 0.2 * rng.random()) * vein * (0.88 + 0.12 * np.sign(across))
        rows = (np.arange(-reach, reach + 1) + rng.integers(size)) % size
        columns = (np.arange(-reach, reach + 1) + rng.integers(size)) % size
        at = np.ix_(rows, columns)
        mask[at] = np.where(inside, 1.0, mask[at])
        shade[at] = np.where(inside, tone, shade[at])
    # A dark filled background avoids bright fringes in the mip levels.
    return mask, np.where(mask > 0, shade, 0.22)


def save(name, channels):
    pixels = np.stack([np.clip(channel, 0, 1) for channel in channels], axis=-1)
    Image.fromarray(np.rint(pixels * 255).astype(np.uint8), "RGBA").save(HERE / name, optimize=True)


if __name__ == "__main__":
    waves()
    save("leaf_fields.png", [*leaves(560, 25, 11, 7, 0.9), *leaves(1500, 25, 2.6, 11, 0.6)])
