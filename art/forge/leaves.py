"""Paints the shared foliage atlas: leaf clumps, needle boughs, ferns, grass and flowers.

R: light on the leaf, G: hue shift, B: 1 for flowers and dead leaves, A: coverage.
The shader mixes the colors, so one atlas serves every plant and season.
"""
import math, os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy.ndimage import distance_transform_edt

CELL, OVER = 512, 3
S = CELL * OVER
# Cell of every sprite in the 4 x 2 atlas.
CELLS = {"broad": (0, 0), "birch": (1, 0), "spruce": (2, 0), "pine": (3, 0),
         "bush": (0, 1), "fern": (1, 1), "blades": (2, 1), "flower": (3, 1)}


class Sprite:
    def __init__(self, seed):
        self.rng = np.random.default_rng(seed)
        self.image = Image.new("RGBA", (S, S), (0, 0, 0, 0))
        self.draw = ImageDraw.Draw(self.image)

    def shape(self, points, light, hue, mark=0.0):
        color = tuple(int(255 * min(max(v, 0.0), 1.0)) for v in (light, hue, mark)) + (255,)
        self.draw.polygon([(p[0] * S, p[1] * S) for p in points], fill=color)

    def leaf(self, at, angle, length, width, light, hue, mark=0.0):
        along = np.array([math.cos(angle), math.sin(angle)])
        side = np.array([-along[1], along[0]])
        at = np.asarray(at, float)
        t = np.linspace(0.0, 1.0, 9)
        bulge = np.sin(np.pi * t ** 0.8) ** 0.9 * width * 0.5
        left = [at + along * length * a + side * b for a, b in zip(t, bulge)]
        right = [at + along * length * a - side * b for a, b in zip(t, bulge)]
        middle = [at + along * length * a for a in t]
        # The two halves of a leaf catch the light differently.
        lit = 0.10 * (1 if side[1] < 0 else -1)
        self.shape(left + middle[::-1], light + lit, hue, mark)
        self.shape(right + middle[::-1], light - lit, hue, mark)

    def stroke(self, points, width, light, hue, mark=0.0):
        color = tuple(int(255 * min(max(v, 0.0), 1.0)) for v in (light, hue, mark)) + (255,)
        self.draw.line([(p[0] * S, p[1] * S) for p in points], fill=color, width=max(1, int(width * S)))

    def finish(self):
        small = np.asarray(self.image.convert("RGBa").resize((CELL, CELL), Image.LANCZOS)).astype(float)
        alpha = small[..., 3:]
        rgb = np.where(alpha > 0, small[..., :3] * 255.0 / np.maximum(alpha, 1.0), 0.0)
        # Spread the edge colors outward so distant leaves do not get dark rims.
        near = distance_transform_edt(alpha[..., 0] < 100, return_distances=False, return_indices=True)
        rgb = rgb[near[0], near[1]]
        alpha[:3] = alpha[-3:] = 0
        alpha[:, :3] = alpha[:, -3:] = 0
        return np.dstack([np.clip(rgb, 0, 255), alpha]).astype(np.uint8)


def clump(seed, count, length, slim, spread=0.40, fringe=0.55):
    s = Sprite(seed)
    r = s.rng
    order = np.linspace(0.0, 1.0, count)
    for k in order:
        # Back leaves reach the rim and stay dark, front ones gather in the middle.
        radius = spread * (r.random() ** 0.55) * (1.0 - 0.30 * k)
        turn = r.random() * math.tau
        at = np.array([0.5 + math.cos(turn) * radius, 0.5 + math.sin(turn) * radius * 0.92])
        angle = turn + r.normal(0.0, fringe)
        size = length * r.uniform(0.75, 1.2) * (1.0 - 0.15 * k)
        at -= np.array([math.cos(angle), math.sin(angle)]) * size * 0.4
        light = 0.14 + 0.66 * k + r.normal(0.0, 0.07) - 0.16 * (at[1] - 0.5)
        s.leaf(at, angle, size, size * slim, light, r.normal(0.5, 0.16))
    return s.finish()


def bough(needle, rows, seed):
    """A branch seen from above: the stem starts at the bottom edge and points up.

    Open gaps between the twigs keep the branch readable from the game camera.
    """
    s = Sprite(seed)
    r = s.rng
    twigs = [(np.array([0.5, 0.97]), -math.pi / 2, 0.90)]
    for k in range(rows):
        t = k / (rows - 1)
        reach = (0.45 * (1.0 - t) ** 0.8 + 0.09) * r.uniform(0.85, 1.12)
        for side in (-1, 1):
            base = np.array([0.5, 0.93 - 0.72 * t + 0.03 * side])
            twigs.append((base, -math.pi / 2 + side * (0.98 - 0.34 * t + r.normal(0, 0.07)), reach))
    for layer in range(2):
        for base, angle, reach in twigs:
            count = int(reach * 70)
            along = np.array([math.cos(angle), math.sin(angle)])
            for i in range(count):
                t = i / max(count - 1, 1)
                at = base + along * reach * t
                for side in (-1, 1):
                    a = angle + side * r.uniform(0.35, 0.85)
                    size = needle * r.uniform(0.7, 1.15) * (1.0 - 0.45 * t)
                    light = 0.08 + 0.36 * layer + 0.46 * t + r.normal(0, 0.08)
                    tip = at + np.array([math.cos(a), math.sin(a)]) * size
                    s.stroke([at, tip], 0.012 if layer == 0 else 0.008, light, r.normal(0.42 + 0.22 * t, 0.10))
    return s.finish()


def fern(seed):
    s = Sprite(seed)
    r = s.rng
    s.stroke([(0.5, 0.99), (0.5, 0.05)], 0.012, 0.42, 0.65)
    for k in range(11):
        t = k / 10
        reach = 0.40 * math.sin(math.pi * min(1.0, 0.16 + 0.86 * t)) ** 0.8 + 0.02
        for side in (-1, 1):
            base = np.array([0.5, 0.95 - 0.88 * t])
            angle = -math.pi / 2 + side * (1.25 - 0.35 * t)
            s.leaf(base, angle, reach, 0.075 - 0.03 * t, 0.50 + 0.25 * t + r.normal(0, 0.05), r.normal(0.5, 0.08))
    return s.finish()


def blades(seed, count=44):
    s = Sprite(seed)
    r = s.rng
    for k in range(count):
        depth = k / count
        x = 0.5 + r.normal(0.0, 0.11)
        lean = (x - 0.5) * 1.6 + r.normal(0.0, 0.14)
        height = r.uniform(0.45, 0.95) * (1.0 - 0.6 * abs(lean))
        bend = lean * r.uniform(0.7, 1.25)
        width = r.uniform(0.012, 0.024)
        pts = [np.array([x + bend * t * t, 0.99 - height * t]) for t in np.linspace(0, 1, 8)]
        for i in range(7):
            t = i / 7
            wa, wb = width * (1 - t), width * (1 - (i + 1) / 7)
            a, b = pts[i], pts[i + 1]
            s.shape([a - [wa, 0], a + [wa, 0], b + [wb, 0], b - [wb, 0]],
                    0.20 + 0.45 * t + 0.22 * depth + r.normal(0, 0.02), 0.45 + 0.3 * t)
    return s.finish()


def flower(seed):
    s = Sprite(seed)
    r = s.rng
    for k in range(18):
        a = -math.pi / 2 + r.normal(0, 0.75)
        s.leaf((0.5 + r.normal(0, 0.05), 0.97), a, r.uniform(0.25, 0.42), 0.05, 0.35 + 0.3 * r.random(), 0.45)
    for k in range(9):
        top = np.array([0.5 + r.normal(0, 0.19), r.uniform(0.12, 0.50)])
        s.stroke([(0.5 + (top[0] - 0.5) * 0.3, 0.97), top], 0.010, 0.45, 0.5)
        for p in range(6):
            a = p * math.tau / 6 + r.random()
            s.leaf(top, a, 0.062, 0.050, 0.78 + r.normal(0, 0.06), 0.5, 1.0)
        s.leaf(top - [0.012, 0], 0.0, 0.024, 0.024, 0.45, 0.9, 1.0)
    return s.finish()


def main(out):
    sheet = np.zeros((CELL * 2, CELL * 4, 4), np.uint8)
    art = {"broad": clump(3, 105, 0.205, 0.54), "birch": clump(5, 105, 0.150, 0.66, 0.42, 0.9),
           "spruce": bough(0.052, 7, 7), "pine": bough(0.090, 5, 9),
           "bush": clump(11, 120, 0.175, 0.50), "fern": fern(13), "blades": blades(15), "flower": flower(17)}
    for name, (x, y) in CELLS.items():
        sheet[y * CELL:(y + 1) * CELL, x * CELL:(x + 1) * CELL] = art[name]
    Image.fromarray(sheet).save(os.path.join(out, "foliage.png"), optimize=True)


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "../ash/nature"))
