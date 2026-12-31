"""Lays the foliage atlases from photographed twigs and leaves of Poly Haven (CC0). Needs numpy, scipy and Pillow.

Usage: python3 leaves.py <folder with the downloaded models>. See README.md for the list.
Writes art/ash/nature/foliage.png for the undergrowth and GraphicsOverhaul/Vegetation/models/foliage.png for the trees.

R: light on the leaf, G: hue shift, B: 1 for flowers, A: coverage.
The shader mixes the colors, so one atlas serves every plant and season.
"""
import math, os, sys
import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import distance_transform_edt, gaussian_filter, label

HERE = os.path.dirname(os.path.abspath(__file__))
CELL, OVER = 512, 2
S = CELL * OVER
# Cell of every sprite in the 4 x 2 atlases of the undergrowth and of the trees.
CELLS = {"bush": (0, 1), "fern": (1, 1), "blades": (2, 1), "flower": (3, 1), "shrub": (0, 0), "sapling": (1, 0), "nettle": (2, 0), "reeds": (3, 0),
         "oak": (0, 0), "birch": (1, 0), "spruce": (2, 0), "pine": (3, 0), "linden": (0, 1), "elm": (1, 1), "spruce_old": (2, 1),
         "pine_star": (3, 1)}
UNDERGROWTH = ("bush", "fern", "blades", "flower", "shrub", "sapling", "nettle", "reeds")
TREES = ("oak", "birch", "spruce", "pine", "linden", "elm", "spruce_old", "pine_star")
UP = -math.pi / 2


class Scans:
    """Pieces cut from the photographs. Every piece stands upright with its stem at the bottom."""

    # Folder, start of the file names, and the frames of the pieces as shares of the picture.
    FRAMES = {
        "fir": ("fir_tree_01", "fir_tree_01_twig", [(0.185, 0.035, 0.425, 0.32), (0.53, 0.09, 0.59, 0.235), (0.65, 0.035, 0.945, 0.375),
                                                     (0.305, 0.39, 0.645, 0.785), (0.63, 0.44, 0.96, 0.84)]),
        "pine": ("pine_tree_01", "pine_tree_01_twig", [(0.03, 0.03, 0.225, 0.45)]),
        "heart": ("shrub_03", "shrub_03", [(0.04, 0.03, 0.27, 0.30), (0.31, 0.11, 0.52, 0.36), (0.02, 0.30, 0.32, 0.65),
                                           (0.45, 0.37, 0.61, 0.57), (0.03, 0.655, 0.25, 0.92), (0.47, 0.59, 0.76, 0.95)]),
        "plain": ("island_tree_02", "island_tree_02_leaves", [(0.01, 0.01, 0.15, 0.41), (0.16, 0.01, 0.345, 0.40), (0.36, 0.02, 0.49, 0.37),
                                                             (0.01, 0.62, 0.19, 0.98), (0.21, 0.57, 0.36, 1.0)]),
        "shrub": ("shrub_04", "shrub_04", [(0.11, 0.08, 0.24, 0.34), (0.51, 0.06, 0.63, 0.40), (0.22, 0.63, 0.34, 0.93),
                                           (0.36, 0.69, 0.50, 0.94), (0.54, 0.67, 0.66, 0.92)]),
        "fern": ("fern_02", "fern_02", [(0.08, 0.09, 0.25, 0.95), (0.31, 0.01, 0.46, 0.77), (0.71, 0.10, 0.85, 0.90)]),
    }

    def __init__(self, source):
        self.pieces = {name: self._cut(source, *entry) for name, entry in self.FRAMES.items()}
        self.pieces["lobed"] = [self._lobes(p, k) for k, p in enumerate(self.pieces["heart"]) if k in (2, 5)]

    def _cut(self, source, folder, start, frames):
        path = os.path.join(source, folder, "textures", start)
        rgb = np.asarray(Image.open(path + "_diff_2k.jpg").convert("RGB")).astype(float) / 255
        alpha = np.asarray(Image.open(path + "_alpha_2k.png").convert("L").resize(rgb.shape[1::-1])).astype(float) / 255
        cut = []
        for frame in frames:
            left, top, right, bottom = (int(v * rgb.shape[0]) for v in frame)
            color, cover = rgb[top:bottom, left:right], alpha[top:bottom, left:right]
            # The margins of the scans hold smears without light. Only the leaf itself stays.
            solid = (cover > 0.4) & (color.max(-1) > 0.10)
            if start in ("shrub_03", "island_tree_02_leaves", "shrub_04"):
                solid = gaussian_filter(solid.astype(float), 3.0) > 0.60
            islands, count = label(solid, np.ones((3, 3)))
            sizes = np.bincount(islands.ravel())
            sizes[0] = 0
            keep = islands == sizes.argmax()
            rows, columns = np.where(keep.any(1))[0], np.where(keep.any(0))[0]
            area = (slice(rows[0], rows[-1] + 1), slice(columns[0], columns[-1] + 1))
            color, cover = color[area], np.where(keep, cover, 0.0)[area]
            grey = color @ [0.30, 0.59, 0.11]
            mean = (grey * cover).sum() / cover.sum()
            warmth = color[..., 0] / np.maximum(color[..., 1], 0.02)
            middle = (warmth * cover).sum() / cover.sum()
            cut.append(np.dstack([np.clip(grey / mean * 0.5, 0, 1), np.clip(0.5 + 0.9 * (warmth - middle), 0, 1), cover]))
        return cut

    @staticmethod
    def _lobes(piece, seed):
        """An oak leaf: the photographed blade cut to a lobed outline."""
        height, width = 420, 250
        blade = np.asarray(Image.fromarray((piece * 255).astype(np.uint8)).resize((int(width * 1.5), int(height * 1.35)), Image.LANCZOS))
        top, left = (blade.shape[0] - height) // 2, (blade.shape[1] - width) // 2
        blade = blade[top:top + height, left:left + width] / 255.0
        y, x = np.mgrid[0:height, 0:width]
        t = 1 - y / height                          # 0 at the stem
        body = np.sin(np.pi * np.clip(t * 0.92 + 0.06, 0, 1) ** 1.35) ** 0.8
        lobes = 0.70 + 0.30 * np.cos((t * 4.6 - 0.35 * np.abs(x / width - 0.5) + 0.07 * seed) * math.tau)
        inside = np.abs(x / width - 0.5) < np.maximum(0.49 * body * lobes, 0.016)
        return np.dstack([blade[..., 0], blade[..., 1], inside.astype(float)])


class Sprite:
    def __init__(self, seed):
        self.rng = np.random.default_rng(seed)
        self.image = Image.new("RGBA", (S, S), (0, 0, 0, 0))
        self.draw = ImageDraw.Draw(self.image)

    def lay(self, piece, at, angle, length, light, hue=0.5, slim=1.0):
        """Puts a piece down with its stem at one point. Light is the mean brightness that it gets."""
        height, width = piece.shape[:2]
        rows = max(2, int(length * S))
        columns = max(2, int(rows * width / height * slim))
        tone = np.clip(light * (0.35 + 1.30 * piece[..., 0]), 0, 1)
        warmth = np.clip(piece[..., 1] + hue - 0.5, 0, 1)
        flat = np.dstack([tone, warmth, np.zeros_like(tone), piece[..., 2]])
        flat = Image.fromarray((flat * 255).astype(np.uint8), "RGBA").resize((columns, rows), Image.LANCZOS)
        # A square around the stem, so a plain turn keeps the stem in the middle.
        square = Image.new("RGBA", (rows * 2 + columns, rows * 2 + columns), (0, 0, 0, 0))
        half = square.size[0] // 2
        square.paste(flat, (half - columns // 2, half - rows))
        square = square.rotate(-math.degrees(angle - UP), Image.BICUBIC)
        self.image.alpha_composite(self._framed(square, int(at[0] * S) - half, int(at[1] * S) - half))

    @staticmethod
    def _framed(square, left, top):
        frame = Image.new("RGBA", (S, S), (0, 0, 0, 0))
        frame.paste(square, (left, top))
        return frame

    def stroke(self, points, width, light, hue, mark=0.0):
        color = tuple(int(255 * min(max(v, 0.0), 1.0)) for v in (light, hue, mark)) + (255,)
        self.draw.line([(p[0] * S, p[1] * S) for p in points], fill=color, width=max(1, int(width * S)))

    def shape(self, points, light, hue, mark=0.0):
        color = tuple(int(255 * min(max(v, 0.0), 1.0)) for v in (light, hue, mark)) + (255,)
        self.draw.polygon([(p[0] * S, p[1] * S) for p in points], fill=color)

    def petal(self, at, angle, length, width, light, hue):
        along = np.array([math.cos(angle), math.sin(angle)])
        side = np.array([-along[1], along[0]])
        t = np.linspace(0.0, 1.0, 9)
        bulge = np.sin(np.pi * t ** 0.8) ** 0.9 * width * 0.5
        edge = [at + along * length * a + side * b for a, b in zip(t, bulge)]
        self.shape(edge + [at + along * length * a - side * b for a, b in zip(t, bulge)][::-1], light, hue, 1.0)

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


def pick(rng, pieces):
    return pieces[rng.integers(len(pieces))]


def twig(pieces, seed, count, leaf, droop=0.0, slim=1.0):
    """The end of a branch: it enters at the bottom and carries leaves all around, dark ones behind and lit ones in front.

    From the game camera a card is as wide as a finger, so the leaves are few, differ much in light and leave holes.
    Even small ones melt together there, and the whole card reads as one large leaf.
    """
    s = Sprite(seed)
    r = s.rng
    s.stroke([(0.5, 0.99), (0.5 + r.normal(0, 0.02), 0.45)], 0.010, 0.14, 0.75)
    for k in range(count):
        depth = k / (count - 1)
        # A ragged oval. Dark leaves reach farther out.
        turn = k * 2.399963 + r.normal(0, 0.35)
        reach = math.sqrt(r.random()) * r.uniform(0.80, 1.12) * (0.40 - 0.05 * depth)
        way = np.array([math.cos(turn), math.sin(turn)])
        at = np.array([0.5, 0.52]) + way * reach * [1.0, 0.95] + [0, droop * reach]
        root = at - (at - [0.5, 0.80]) * 0.30
        s.stroke([root, at], 0.006, 0.12 + 0.12 * depth, 0.75)
        heading = math.atan2(at[1] - 0.72, at[0] - 0.5) + r.normal(0, 0.55)
        light = 0.10 + 0.42 * depth + r.uniform(-0.06, 0.34)
        s.lay(pick(r, pieces), at - way * leaf * 0.4, heading * (1 - droop) + droop * math.pi / 2, leaf * r.uniform(0.75, 1.20),
              light, r.normal(0.5, 0.13), slim * r.uniform(0.60, 1.0))
    return s.finish()


def bough(pieces, seed, rows, size, spread, slim=0.8, fall=0.0):
    """A bough of a conifer seen from above. Open gaps between the twigs keep it readable from the game camera."""
    s = Sprite(seed)
    r = s.rng
    s.stroke([(0.5, 0.99), (0.5, 0.20)], 0.012, 0.14, 0.85)
    for k in range(rows):
        t = k / (rows - 1)
        for side in (-1, 1):
            reach = size * (1.0 - 0.60 * t) * r.uniform(0.85, 1.10) * (0.80 + 0.20 * min(1.0, 5 * t))
            angle = UP + side * (spread - 0.40 * t + r.normal(0, 0.06)) + fall * side
            foot = (0.5, 0.92 - 0.70 * t + 0.03 * side * (k % 2))
            own = r.uniform(-0.09, 0.09)
            # A dark twig below a lit one gives the bough its depth.
            s.lay(pick(r, pieces), (foot[0], foot[1] + 0.012), angle + 0.10 * side, reach, 0.16 + own * 0.5, 0.42, slim * 1.15)
            s.lay(pick(r, pieces), foot, angle, reach * 0.94, 0.40 + 0.22 * t + own, r.normal(0.50, 0.07), slim)
    s.lay(pieces[0], (0.5, 0.30), UP, 0.27, 0.66, 0.55, slim)
    return s.finish()


def star(pieces, seed):
    """Pine needles around the end of a branch, seen along it."""
    s = Sprite(seed)
    r = s.rng
    for layer, (count, size, light) in enumerate(((7, 0.48, 0.20), (6, 0.40, 0.42), (4, 0.26, 0.64))):
        for k in range(count):
            s.lay(pick(r, pieces), (0.5, 0.5), k * math.tau / count + layer + r.normal(0, 0.14), size * r.uniform(0.85, 1.05),
                  light + r.normal(0, 0.05), r.normal(0.5, 0.08), 0.95)
    return s.finish()


def frond(pieces):
    s = Sprite(13)
    s.lay(pieces[1], (0.5, 0.995), UP, 0.98, 0.52, 0.5, 2.3)
    return s.finish()


def young(pieces, seed):
    """A fir no taller than a hand is wide on the picture: whorls of twigs on a straight stem."""
    s = Sprite(seed)
    r = s.rng
    s.stroke([(0.5, 0.99), (0.5, 0.12)], 0.012, 0.20, 0.9)
    for k in range(9):
        t = k / 8
        for side in (-1, 1):
            for layer in range(2):
                s.lay(pick(r, pieces), (0.5, 0.90 - 0.68 * t), UP + side * (1.55 - 0.65 * t - 0.35 * layer + r.normal(0, 0.09)),
                      (0.43 - 0.27 * t) * r.uniform(0.85, 1.05), 0.28 + 0.20 * layer + 0.14 * t, r.normal(0.48, 0.07))
    s.lay(pieces[0], (0.5, 0.28), UP, 0.26, 0.62)
    return s.finish()


def weeds(pieces, seed):
    """Upright stems with leaves in pairs."""
    s = Sprite(seed)
    r = s.rng
    for k in range(6):
        depth = k / 5
        lean = r.normal(0, 0.20)
        foot = np.array([0.5 + r.normal(0, 0.06), 0.99])
        height = r.uniform(0.60, 0.92)
        points = [foot + [lean * u * u * height, -u * height] for u in np.linspace(0, 1, 9)]
        s.stroke(points, 0.007, 0.28, 0.7)
        for i in range(2, 9):
            for side in (-1, 1):
                size = 0.20 * (1.15 - 0.085 * i) * r.uniform(0.85, 1.15)
                s.lay(pick(r, pieces), points[i], UP + side * r.uniform(0.9, 1.45), size, 0.24 + 0.24 * depth + 0.03 * i, r.normal(0.5, 0.08), 0.85)
        s.lay(pick(r, pieces), points[-1], UP + lean, 0.10, 0.60)
    return s.finish()


def blades(seed, count=70):
    s = Sprite(seed)
    r = s.rng
    for k in range(count):
        depth = k / count
        x = 0.5 + r.normal(0.0, 0.11)
        lean = (x - 0.5) * 1.6 + r.normal(0.0, 0.14)
        height = r.uniform(0.45, 0.95) * (1.0 - 0.6 * abs(lean))
        bend = lean * r.uniform(0.7, 1.25)
        width = r.uniform(0.006, 0.013)
        pts = [np.array([x + bend * t * t, 0.99 - height * t]) for t in np.linspace(0, 1, 8)]
        for i in range(7):
            t = i / 7
            wa, wb = width * (1 - t), width * (1 - (i + 1) / 7)
            a, b = pts[i], pts[i + 1]
            s.shape([a - [wa, 0], a + [wa, 0], b + [wb, 0], b - [wb, 0]],
                    0.20 + 0.45 * t + 0.22 * depth + r.normal(0, 0.02), 0.45 + 0.3 * t)
    return s.finish()


def reeds(seed, count=22, heads=4):
    """Upright leaves of cattail with their brown heads. The heads use the mark of the flowers."""
    s = Sprite(seed)
    r = s.rng
    order = ["leaf"] * count
    for k in range(heads):
        order.insert(int((k + 0.7) * len(order) / heads), "head")
    for k, kind in enumerate(order):
        x = 0.5 + r.uniform(-0.17, 0.17)
        lean = (x - 0.5) * 0.9 + r.normal(0.0, 0.05)
        light = 0.24 + 0.34 * k / len(order) + r.normal(0, 0.05)
        if kind == "head":
            top = np.array([x + lean * 0.55, r.uniform(0.05, 0.20)])
            s.stroke([(x, 0.99), top], 0.010, light, 0.7)
            low, high = top + [0.0, 0.055], top + [0.0, 0.205]
            s.shape([low - [0.019, 0], low + [0.019, 0], high + [0.021, 0], high - [0.021, 0]], 0.50 + r.normal(0, 0.06), 0.5, 1.0)
            continue
        height, width = r.uniform(0.62, 0.95), r.uniform(0.010, 0.016)
        # Some leaves are broken and hang.
        fold = r.uniform(0.55, 0.75) if r.random() < 0.25 else 1.0
        pts = []
        for t in np.linspace(0, 1, 10):
            over = max(0.0, t - fold)
            pts.append(np.array([x + lean * t * t + math.copysign(0.85, lean) * over * height, 0.99 - height * (t - 1.75 * over)]))
        for i in range(9):
            wa, wb = (width * min(1.0, 2.6 * (1 - i / 9)), width * min(1.0, 2.6 * (1 - (i + 1) / 9)))
            a, b = pts[i], pts[i + 1]
            s.shape([a - [wa, 0], a + [wa, 0], b + [wb, 0], b - [wb, 0]], light + 0.30 * i / 9, 0.35 + 0.45 * i / 9 + r.normal(0, 0.05))
    return s.finish()


def flower(pieces, seed):
    s = Sprite(seed)
    r = s.rng
    for k in range(18):
        s.lay(pick(r, pieces), (0.5 + r.normal(0, 0.05), 0.97), UP + r.normal(0, 0.75), r.uniform(0.22, 0.36), 0.30 + 0.25 * r.random(), 0.45, 0.6)
    for k in range(9):
        top = np.array([0.5 + r.normal(0, 0.19), r.uniform(0.12, 0.50)])
        s.stroke([(0.5 + (top[0] - 0.5) * 0.3, 0.97), top], 0.008, 0.45, 0.5)
        for p in range(6):
            s.petal(top, p * math.tau / 6 + r.random(), 0.052, 0.040, 0.78 + r.normal(0, 0.06), 0.5)
        s.petal(top - [0.012, 0], 0.0, 0.024, 0.024, 0.45, 0.9)
    return s.finish()


def main(source):
    scans = Scans(source).pieces
    slender = [scans["pine"][0]]
    art = {
        "bush": twig(scans["shrub"], 11, 62, 0.170, 0.0, 1.1), "fern": frond(scans["fern"]), "blades": blades(15), "reeds": reeds(18), "flower": flower(scans["shrub"], 17),
        "shrub": twig(scans["plain"], 12, 54, 0.170, 0.10, 1.0), "sapling": young(scans["fir"], 14), "nettle": weeds(scans["heart"], 16),
        "oak": twig(scans["lobed"], 21, 56, 0.185, 0.0, 1.0), "birch": twig(scans["heart"], 22, 74, 0.120, 0.30, 0.9),
        "linden": twig(scans["heart"], 23, 54, 0.155, 0.10, 1.0), "elm": twig(scans["plain"], 24, 64, 0.160, 0.05, 1.15),
        "spruce": bough(scans["fir"][:2], 25, 8, 0.50, 1.10), "spruce_old": bough(scans["fir"][:2], 26, 6, 0.50, 1.25, 0.75, 0.10),
        "pine": bough(slender, 27, 5, 0.42, 0.95, 0.9), "pine_star": star(slender, 28)}
    for names, folder in ((UNDERGROWTH, "../ash/nature"), (TREES, "../../GraphicsOverhaul/Vegetation/models")):
        sheet = np.zeros((CELL * 2, CELL * 4, 4), np.uint8)
        for name in names:
            x, y = CELLS[name]
            sheet[y * CELL:(y + 1) * CELL, x * CELL:(x + 1) * CELL] = art[name]
        Image.fromarray(sheet).save(os.path.join(HERE, folder, "foliage.png"), optimize=True)


if __name__ == "__main__":
    main(sys.argv[1])
