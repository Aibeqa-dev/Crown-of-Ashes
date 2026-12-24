"""Bakes the tileable texture used by the water shader. Requires numpy and Pillow.

water_waves.png  RG surface slope, B wave height, A foam noise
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


def save(name, channels):
    pixels = np.stack([np.clip(channel, 0, 1) for channel in channels], axis=-1)
    Image.fromarray(np.rint(pixels * 255).astype(np.uint8), "RGBA").save(HERE / name, optimize=True)


if __name__ == "__main__":
    waves()
