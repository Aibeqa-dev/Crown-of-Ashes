"""Grows the trees of the overhaul: open crowns on real limbs, and shapes that differ from afar.

python3 GraphicsOverhaul/Vegetation/make_trees.py
It borrows the mesh and leaf tools of art/forge and writes only into GraphicsOverhaul/Vegetation/models.
Names match art/ash/nature, because every model stands in for the one with the same name.
Vertex colors as in art/forge/plants.py: R is light inside the crown, G shifts the hue, B is sway.
"""
import math, os, sys
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
FORGE = os.path.join(HERE, "../../art/forge")
NATURE = os.path.join(HERE, "../../art/ash/nature")
OUT = os.path.join(HERE, "models")
sys.dont_write_bytecode = True
sys.path.insert(0, FORGE)
import leaves
import plants
from plants import Mesh, card, tube, unit

BARK = "../../../art/ash/nature/%s.jpg"
GOLDEN = 2.399963
# The game shrinks everything that is wider than its cell, so the crowns stay inside this width.
WIDTH = 1.94
# Heights of the rings at the foot of a trunk. The ground is at 0, the rest is for slopes.
ROOT_ROWS = np.array([-0.30, -0.04, 0.02, 0.07, 0.13, 0.21, 0.32, 0.46])


def twig(seed, sprays, leaf_length, slim, droop=0.0):
    """A leafy branch end: many small leaves along thin twigs, with a ragged edge."""
    s = leaves.Sprite(seed)
    r = s.rng
    for k in range(sprays):
        depth = k / (sprays - 1)
        turn = k * GOLDEN + r.normal(0, 0.2)
        reach = r.uniform(0.26, 0.46) * (1.0 - 0.35 * depth)
        way = np.array([math.cos(turn), math.sin(turn) + droop])
        way /= np.linalg.norm(way)
        side = np.array([-way[1], way[0]])
        start = np.array([0.5, 0.5]) + way * 0.04
        bow = r.normal(0, 0.10)
        # Whole twigs differ in light. Single leaves average out from the height of the game camera.
        own = r.normal(0, 0.17)
        count = 9
        for i in range(count):
            t = (i + 0.5) / count
            at = start + way * reach * t + side * bow * t * t
            for edge in (-1, 1):
                angle = math.atan2(way[1], way[0]) + edge * r.uniform(0.35, 1.0)
                size = leaf_length * r.uniform(0.75, 1.2) * (1.0 - 0.25 * t)
                light = own + 0.02 + 0.66 * depth + 0.24 * t + r.normal(0, 0.12) - 0.12 * (at[1] - 0.5)
                s.leaf(at, angle, size, size * slim, light, r.normal(0.5, 0.13))
    return s.finish()


def paint_atlas():
    """The atlas of the game with finer sprites for the leafy trees. The other cells stay as they are."""
    sheet = np.asarray(Image.open(os.path.join(NATURE, "foliage.png")).convert("RGBA")).copy()
    art = {"broad": twig(3, 23, 0.120, 0.50), "birch": twig(5, 20, 0.094, 0.66, 0.35)}
    for name, sprite in art.items():
        x, y = (leaves.CELL * i for i in leaves.CELLS[name])
        sheet[y:y + leaves.CELL, x:x + leaves.CELL] = sprite
    Image.fromarray(sheet).save(os.path.join(OUT, "foliage.png"), optimize=True)


def stem(wood, path, radii, sides, wrap, tone, spread, seed, stain=None):
    """A trunk that widens into roots. They run on below the ground, so no slope uncovers their ends.

    Spread is the reach of the longest root in trunk radii. Stain is the color of old bark at the foot.
    """
    path, radii, rng = np.asarray(path, float), np.asarray(radii, float), np.random.default_rng(seed + 900)
    rows = np.r_[ROOT_ROWS, path[path[:, 1] > ROOT_ROWS[-1] + 0.06, 1]]
    middle = np.c_[np.interp(rows, path[:, 1], path[:, 0]), rows, np.interp(rows, path[:, 1], path[:, 2])]
    thick = np.interp(rows, path[:, 1], radii)
    around = np.arange(sides) * math.tau / sides
    count = 5  # roots
    ridges = np.zeros(sides)
    for k in range(count):
        turn = (k + rng.uniform(-0.22, 0.22)) * math.tau / count
        ridges = np.maximum(ridges, rng.uniform(0.6, 1.0) * np.maximum(0, np.cos(around - turn)) ** 8)
    # Roots leave the trunk steeply and flatten out as they reach the soil.
    low = np.exp(-np.maximum(rows, -0.04) / 0.14) + 2.0 * np.maximum(0, -0.04 - rows)
    reach = thick[:, None] * (1 + spread * low[:, None] * (0.10 + 0.90 * ridges))
    pos = middle[:, None] + reach[..., None] * np.c_[np.cos(around), np.zeros(sides), -np.sin(around)]
    along = np.gradient(pos, axis=0)
    across = np.roll(pos, -1, 1) - np.roll(pos, 1, 1)
    nrm = np.cross(across, along)
    nrm /= np.linalg.norm(nrm, axis=2, keepdims=True)
    shade = tone * np.clip(0.66 + 1.2 * rows, 0.66, 1.0)[:, None] * (0.72 + 0.28 * np.clip(ridges + rows[:, None] / 0.25, 0, 1))
    color = np.repeat(shade[..., None], 3, 2)
    if stain is not None:
        worn = np.clip(1.15 - rows[:, None] / (0.20 + 0.16 * ridges), 0, 1)[..., None]
        color *= 1 + (np.asarray(stain) - 1) * worn
    length = np.r_[0, np.cumsum(np.linalg.norm(np.diff(middle, axis=0), axis=1))]
    uv = np.stack(np.broadcast_arrays(np.arange(sides + 1) / sides * wrap, -length[:, None] * 0.9), 2)
    ring = np.arange(sides + 1) % sides
    idx = [[i * (sides + 1) + k + a, i * (sides + 1) + k + b, i * (sides + 1) + k + c]
           for i in range(len(rows) - 1) for k in range(sides)
           for a, b, c in ((0, 1, sides + 1), (1, sides + 2, sides + 1))]
    wood.add(pos[:, ring].reshape(-1, 3), nrm[:, ring].reshape(-1, 3), uv.reshape(-1, 2), color[:, ring].reshape(-1, 3), idx)


def limb(wood, base, tip, thick, sag, sides=6, tone=0.8):
    base, tip = np.asarray(base, float), np.asarray(tip, float)
    middle = (base + tip) / 2 + [0, sag, 0]
    tube(wood, [base, middle, tip], [thick, thick * 0.68, thick * 0.28], sides, 0.5, tone)


def fill(leaf, sprite, puffs, density, size, rng, hue=0.5, ragged=0.16, hang=0.0):
    """Leaf cards around every puff. A puff is lit from above, so the crown splits into separate boughs."""
    middle = np.mean([p[0] for p in puffs], 0)
    low = min(p[0][1] - p[1][1] for p in puffs)
    high = max(p[0][1] + p[1][1] for p in puffs)
    for center, radius in puffs:
        center, radius = np.asarray(center, float), np.asarray(radius, float)
        n = max(9, int(density * np.prod(radius) ** (2 / 3)))
        own_hue, own_light = rng.normal(hue, 0.10), rng.normal(0, 0.05)
        for k in range(n):
            y = 1 - 2 * (k + 0.5) / n
            a = k * GOLDEN + rng.normal(0, 0.3)
            ring = math.sqrt(max(0.0, 1 - y * y))
            out = np.array([math.cos(a) * ring, y, math.sin(a) * ring])
            at = center + out * radius * rng.normal(0.92, ragged)
            if any(np.linalg.norm((at - np.asarray(c)) / np.asarray(r)) < 0.60 for c, r in puffs if not np.allclose(c, center)):
                continue
            facing = unit(out * 0.8 + rng.normal(0, 0.42, 3) + [0, 0.42, 0])
            up = unit(rng.normal(0, 0.55, 3) + [0, 1.0, 0] - out * hang)
            height = (at[1] - low) / (high - low)
            light = np.clip(0.30 + 0.22 * height + 0.34 * out[1] + own_light + rng.normal(0, 0.09), 0.03, 0.86)

            def normals(p, c=center, r=radius, f=facing):
                local = (p - c) / r
                whole = (p - middle) / (high - low)
                n = 0.85 * local / np.linalg.norm(local, axis=1, keepdims=True) \
                    + 0.35 * whole / np.maximum(np.linalg.norm(whole, axis=1, keepdims=True), 1e-6) + 0.35 * f + [0, 0.25, 0]
                return n / np.linalg.norm(n, axis=1, keepdims=True)

            card(leaf, sprite, at, facing, up, size * rng.uniform(0.70, 1.25), normals, light,
                 own_hue + rng.normal(0, 0.08), 0.35 + 0.65 * height, rng.random() < 0.5, 0.32)


def bent(points, count=9):
    """A smooth line through a few points."""
    points = np.asarray(points, float)
    t = np.linspace(0, len(points) - 1, count)
    line = np.c_[[np.interp(t, range(len(points)), points[:, i]) for i in range(3)]].T
    for _ in range(2):
        line[1:-1] = 0.25 * line[:-2] + 0.5 * line[1:-1] + 0.25 * line[2:]
    return line


def oak(seed):
    """Short thick trunk, wide heavy limbs, a flat broken crown."""
    rng = np.random.default_rng(seed)
    wood, leaf, puffs = Mesh(), Mesh(), []
    trunk = bent([[0, -0.1, 0], [0.03, 0.45, -0.02], [-0.03, 0.95, 0.03], [0.04, 1.45, 0.0]])
    stem(wood, trunk, np.linspace(0.165, 0.060, 9), 20, 1.2, 1.0, 1.5, seed)
    for k in range(7):
        a = k * GOLDEN + 0.4
        base = trunk[4 + k % 4]
        reach = (0.66, 0.50, 0.62, 0.42, 0.68, 0.52, 0.34)[k]
        way = np.array([math.cos(a), 0, math.sin(a)])
        tip = base + way * reach + [0, rng.uniform(0.26, 0.40) + 0.05 * k, 0]
        limb(wood, base, tip, 0.070, -0.05)
        size = rng.uniform(0.27, 0.34)
        puffs.append((tip + [0, 0.06, 0], (size, size * 0.66, size)))
        for turn in (-0.75, 0.75):
            b = a + turn + rng.normal(0, 0.15)
            side = tip * [0.80, 1, 0.80] + [math.cos(b) * 0.26, rng.uniform(-0.06, 0.16), math.sin(b) * 0.26]
            limb(wood, (base + tip) / 2, side, 0.030, 0.02, 4)
            small = rng.uniform(0.19, 0.25)
            puffs.append((side, (small, small * 0.68, small)))
    puffs.append((trunk[-1] + [0, 0.42, 0], (0.36, 0.25, 0.36)))
    fill(leaf, "broad", puffs, 330, 0.37, rng, 0.42)
    return wood, leaf


def linden(seed):
    """A tall oval of overlapping boughs."""
    rng = np.random.default_rng(seed)
    wood, leaf, puffs = Mesh(), Mesh(), []
    trunk = bent([[0, -0.1, 0], [-0.02, 0.8, 0.02], [0.03, 1.6, -0.02], [0.0, 2.35, 0.03]])
    stem(wood, trunk, np.linspace(0.120, 0.030, 9), 20, 1.0, 1.0, 1.8, seed)
    for k in range(15):
        t = k / 14
        a = k * GOLDEN
        base = trunk[2 + int(t * 6)]
        reach = 0.62 * math.sin(math.pi * (0.24 + 0.68 * t)) ** 0.8 * rng.uniform(0.82, 1.1)
        tip = np.array([base[0], 0.88 + 1.55 * t, base[2]]) + [math.cos(a) * reach, 0, math.sin(a) * reach]
        limb(wood, base, tip, 0.042 - 0.024 * t, 0.03, 5)
        size = rng.uniform(0.24, 0.32) * (1.0 - 0.25 * t)
        puffs.append((tip, (size, size * 0.80, size)))
    puffs.append((trunk[-1] + [0, 0.20, 0], (0.22, 0.26, 0.22)))
    fill(leaf, "broad", puffs, 345, 0.34, rng, 0.55)
    return wood, leaf


def elm(seed):
    """Two leaning stems that carry separate clouds of leaves."""
    rng = np.random.default_rng(seed)
    wood, leaf, puffs = Mesh(), Mesh(), []
    for shoot, (x, z, top, thick) in enumerate(((0.42, 0.10, 1.95, 0.100), (-0.40, -0.14, 1.50, 0.082))):
        trunk = bent([[0.02 * x, -0.1, 0], [0.10 * x, 0.42, 0.1 * z], [0.55 * x, top * 0.6, 0.6 * z], [x, top, z]])
        stem(wood, trunk, np.linspace(thick, 0.024, 9), 20, 1.0, 1.0, 1.8, seed + shoot)
        for k in range(6):
            a = k * GOLDEN + shoot
            base = trunk[4 + k % 5]
            tip = base + [math.cos(a) * 0.38, rng.uniform(0.10, 0.28), math.sin(a) * 0.38]
            limb(wood, base, tip, 0.032, 0.03, 5)
            size = rng.uniform(0.24, 0.31)
            puffs.append((tip, (size, size * 0.62, size)))
        puffs.append((trunk[-1] + [0, 0.16, 0], (0.30, 0.20, 0.30)))
    fill(leaf, "broad", puffs, 345, 0.34, rng, 0.50)
    return wood, leaf


def birch(seed, stems):
    """White slender stems with small hanging boughs and a lot of air."""
    rng = np.random.default_rng(seed)
    wood, leaf, puffs = Mesh(), Mesh(), []
    for shoot in range(stems):
        a = shoot * math.tau / stems + 0.6
        lean = 0.34 if stems > 1 else 0.10
        top = 2.75 - 0.45 * shoot
        far = np.array([math.cos(a) * lean, 0, math.sin(a) * lean])
        trunk = bent([far * 0.12 + [0, -0.1, 0], far * 0.3 + [0.02, top * 0.35, 0], far * 0.7 + [-0.03, top * 0.7, 0.02], far + [0, top, 0]])
        stem(wood, trunk, np.linspace(0.066, 0.014, 9), 20, 1.0, 1.0, 2.2, seed + shoot, (0.36, 0.31, 0.25))
        boughs = 13 if stems == 1 else 9
        for k in range(boughs):
            t = k / (boughs - 1)
            turn = k * GOLDEN + shoot
            base = trunk[3 + int(t * 5)]
            reach = (0.50 - 0.34 * t) * rng.uniform(0.85, 1.15) * (1.0 if stems == 1 else 0.85)
            tip = base + [math.cos(turn) * reach, 0.10 - 0.05 * t, math.sin(turn) * reach]
            limb(wood, base, tip, 0.018, 0.08, 4, 0.7)
            size = rng.uniform(0.17, 0.23) * (1.0 - 0.2 * t)
            puffs.append((tip + [0, -0.07, 0], (size, size * 1.15, size)))
        puffs.append((trunk[-1] + [0, 0.05, 0], (0.13, 0.22, 0.13)))
    fill(leaf, "birch", puffs, 400, 0.29, rng, 0.30, 0.20, 0.5)
    return wood, leaf


def needles(leaf, sprite, at, out, size, half, drop, lift, light, rng):
    """One bough: a card folded along its stem that sags and lifts its tip."""
    side = np.array([-out[2], 0, out[0]])
    own, roll = rng.normal(0, 0.07), rng.normal(0, 0.16)
    pos, uv, nrm, col = [], [], [], []
    for s in (0.0, 0.5, 1.0):
        mid = at + out * size * s + [0, -drop * size * s ** 1.2 + lift * size * max(0.0, s - 0.4), 0]
        for edge in (-1, 0, 1):
            pos.append(mid + side * half * edge + [0, -0.24 * half * abs(edge) + roll * half * edge, 0])
            uv.append([0.5 + 0.5 * edge, 1 - s])
            nrm.append(unit(out * (0.50 + 0.35 * s) + side * edge * 0.45 + [0, 0.80, 0]))
            col.append([np.clip(light + 0.62 * s + own - 0.10 * abs(edge), 0, 0.95), np.clip(0.40 + 0.25 * s, 0, 1), 0.3 + 0.5 * s])
    idx = [[r * 3 + c + a, r * 3 + c + b, r * 3 + c + d] for r in range(2) for c in range(2) for a, b, d in ((0, 1, 4), (0, 4, 3))]
    leaf.add(pos, nrm, plants.cell_uv(sprite, uv, rng.random() < 0.5), col, idx)


def spruce(seed, height, width, tiers, first, missing):
    """Layered skirts. An old one loses boughs and lets the trunk show."""
    rng = np.random.default_rng(seed)
    wood, leaf = Mesh(), Mesh()
    trunk = lambda t: np.array([0.05 * t * t, t * height, -0.03 * t * t])
    path = [trunk(t) for t in np.linspace(0, 0.98, 8)]
    path[0][1] = -0.1
    stem(wood, path, np.linspace(0.100, 0.008, 8), 20, 1.0, 0.95, 1.8, seed)
    for tier in range(tiers):
        t = tier / (tiers - 1)
        reach = (width * (1 - t) ** 0.92 + 0.10) * rng.uniform(0.86, 1.10)
        count = 10 if t < 0.4 else (8 if t < 0.75 else 5)
        for k in range(count):
            if rng.random() < missing:
                continue
            a = k * math.tau / count + tier * 0.9 + rng.normal(0, 0.16)
            size = reach * rng.uniform(0.78, 1.12)
            at = trunk(first + (0.95 - first) * t ** 0.95) + [0, rng.normal(0, 0.03), 0]
            needles(leaf, "spruce", at, np.array([math.cos(a), 0, math.sin(a)]), size, max(0.10, size * 0.42),
                    0.55 - 0.85 * t * t, 0.30, 0.04 + 0.22 * t, rng)
    for k in range(3):
        a = k * math.pi / 3
        out = np.array([math.cos(a), 0, math.sin(a)])
        card(leaf, "spruce", trunk(0.96) + [0, 0.10, 0], out, np.array([0, 1.0, 0]), 0.40,
             lambda p: np.repeat([[out[0] * 0.3, 0.95, out[2] * 0.3]], len(p), 0), 0.85, 0.6, 1.0, False)
    return wood, leaf


def pine(seed, lean, crown_from):
    """A bare red trunk with flat clouds of needles at the ends of crooked limbs."""
    rng = np.random.default_rng(seed)
    wood, leaf = Mesh(), Mesh()
    height = 3.05
    trunk = bent([[0, -0.1, 0], [lean * 0.10, height * 0.33, 0.02], [lean * 0.55, height * 0.68, -0.04], [lean, height, 0.0]], 11)
    stem(wood, trunk, np.linspace(0.098, 0.022, 11), 20, 1.0, 1.0, 1.8, seed)
    boughs = 13
    for k in range(boughs):
        t = k / (boughs - 1)
        a = k * GOLDEN + seed
        base = trunk[min(10, int(crown_from * 10 + (1 - crown_from) * 10 * t))]
        out = np.array([math.cos(a), 0, math.sin(a)])
        reach = (0.62 * (1 - t) ** 0.6 + 0.12) * rng.uniform(0.75, 1.1)
        tip = base + out * reach + [0, 0.06 + 0.16 * t, 0]
        limb(wood, base, tip, 0.032 - 0.014 * t, -0.05, 5, 0.9)
        # Every limb ends in a star of short boughs.
        for i in range(8):
            b = a + i * math.tau / 8 + rng.normal(0, 0.2)
            way = np.array([math.cos(b), 0, math.sin(b)])
            size = rng.uniform(0.26, 0.37)
            needles(leaf, "pine", tip + [0, 0.02 + 0.05 * (i % 2), 0], way, size, size * 0.46,
                    0.16 - 0.45 * (i % 2), 0.15, 0.16 + 0.14 * t + 0.12 * (i % 2), rng)
    return wood, leaf


def save(name, made, bark, normal):
    wood, leaf = made
    points = np.concatenate(wood.parts["pos"] + leaf.parts["pos"])
    middle = (points.max(0) + points.min(0)) / 2
    spread = max(np.ptp(points[:, 0]), np.ptp(points[:, 2]))
    shrink = min(1.0, WIDTH / spread)
    for mesh in (wood, leaf):
        # The trunk stays where the cell is. The game centers the box, so an even crown matters more than a straight stem.
        mesh.parts["pos"] = [p * [shrink, 1.0, shrink] for p in mesh.parts["pos"]]
    plants.save(name, wood, leaf, bark, normal)
    print("   trunk is off the middle by", np.round(middle[[0, 2]] * shrink, 2), "width before shrinking", round(float(spread), 2))


def main():
    os.makedirs(OUT, exist_ok=True)
    plants.OUT = OUT
    paint_atlas()
    # The bark is the one of the game, read from its own folder.
    scanned = (BARK % "bark", BARK % "bark_normal")
    save("tree", oak(21), *scanned)
    save("tree_b", linden(34), *scanned)
    save("tree_c", elm(58), *scanned)
    save("birch", birch(5, 1), BARK % "birch_bark", None)
    save("birch_b", birch(18, 2), BARK % "birch_bark", None)
    save("spruce", spruce(3, 3.45, 0.84, 15, 0.09, 0.03), *scanned)
    save("spruce_b", spruce(12, 3.75, 0.58, 14, 0.24, 0.20), *scanned)
    save("pine", pine(8, 0.10, 0.52), *scanned)
    save("pine_b", pine(15, 0.45, 0.40), *scanned)


if __name__ == "__main__":
    main()
