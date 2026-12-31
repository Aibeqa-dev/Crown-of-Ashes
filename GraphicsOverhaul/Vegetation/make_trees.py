"""Grows the trees of the overhaul: limbs that search for light, photographed twigs on their ends, and dead trees.

python3 GraphicsOverhaul/Vegetation/make_trees.py
It borrows the mesh tools of art/forge, reads the atlas that art/forge/leaves.py laid, and writes only into GraphicsOverhaul/Vegetation/models.
Names match art/ash/nature, because every model stands in for the one with the same name.
Vertex colors as in art/forge/plants.py: R is light inside the crown, G shifts the hue, B is sway.
"""
import math, os, sys
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
FORGE = os.path.join(HERE, "../../art/forge")
OUT = os.path.join(HERE, "models")
sys.dont_write_bytecode = True
sys.path.insert(0, FORGE)
import plants
from plants import Mesh, card, tube, unit

BARK = "../../../art/ash/nature/%s.jpg"
GOLDEN = 2.399963
# The game shrinks everything that is wider than its cell, so the crowns stay inside this width.
WIDTH = 1.94
# Heights of the rings at the foot of a trunk. The ground is at 0, the rest is for slopes.
ROOT_ROWS = np.array([-0.30, -0.04, 0.02, 0.07, 0.13, 0.21, 0.32, 0.46])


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


def grow(rng, trunk, boughs, reach=0.13, sight=0.60, enough=0.17, points=330, rounds=26, lift=0.10):
    """Branches that grow toward free light. A bough is an ellipsoid of light: its center and radii.

    Returns the joints, the parent of every joint and the thickness that its twigs need. The trunk comes first.
    """
    boughs = [(np.asarray(c, float), np.asarray(r, float)) for c, r in boughs]
    share = np.array([np.prod(r) for _, r in boughs]) ** (2 / 3)
    light = []
    for (center, radius), part in zip(boughs, share / share.sum()):
        way = rng.normal(0, 1, (max(5, int(points * part)), 3))
        way /= np.linalg.norm(way, axis=1, keepdims=True)
        light.append(center + way * radius * rng.random((len(way), 1)) ** 0.38)
    light = np.concatenate(light)
    joints, parent = [np.asarray(p, float) for p in trunk], list(range(-1, len(trunk) - 1))
    for _ in range(rounds):
        spots = np.array(joints)
        gap = np.linalg.norm(light[:, None] - spots[None], axis=2)
        # Limbs leave the upper trunk, never its foot.
        gap[:, :max(1, len(trunk) // 4)] += 9.0
        near, far = gap.argmin(1), gap.min(1)
        grown = False
        for joint in np.unique(near[far < sight * (3.0 if len(joints) < len(trunk) + 12 else 1.0)]):
            pull = light[(near == joint)] - spots[joint]
            way = unit(np.mean(pull / np.linalg.norm(pull, axis=1, keepdims=True), 0) + rng.normal(0, 0.16, 3) + [0, lift, 0])
            tip = spots[joint] + way * reach
            if np.linalg.norm(spots - tip, axis=1).min() > reach * 0.45:
                joints.append(tip)
                parent.append(int(joint))
                grown = True
        light = light[np.linalg.norm(light[:, None] - np.array(joints)[None], axis=2).min(1) > enough]
        if not grown or not len(light):
            break
    need = np.zeros(len(joints))
    for i in range(len(joints) - 1, 0, -1):
        need[i] = max(need[i], 1.0)
        need[parent[i]] += need[i]
    return np.array(joints), np.array(parent), need


def limbs(wood, tree, first, thick, thin=0.0045, power=0.48, least=0.0, tone=0.8, snap=0.0, rng=None):
    """Bark on everything that grew from the trunk. Every limb is one line from its fork to its thickest end."""
    joints, parent, need = tree
    kids = [[] for _ in joints]
    for i in range(1, len(joints)):
        kids[parent[i]].append(i)
    top = max(need[i] for i in range(first, len(joints)))
    starts = [k for i in range(first) for k in kids[i] if k >= first]
    while starts:
        at = starts.pop()
        line = [parent[at], at]
        while kids[line[-1]]:
            ahead = sorted(kids[line[-1]], key=lambda k: -need[k])
            starts += ahead[1:]
            line.append(ahead[0])
        size = thick * (need[line[1:]] / top) ** power
        if size[0] < least:
            continue
        if snap and rng.random() < snap and len(line) > 3:
            line, size = line[:len(line) // 2 + 1], size[:len(line) // 2]
        path, radii = joints[line], np.maximum(np.r_[size[0], size], thin)
        # Fewer rings on a thin branch: nobody sees them from the game camera.
        keep = sorted(set(range(0, len(path), 1 if size[0] > 0.022 else 2)) | {len(path) - 1})
        path, radii = path[keep], radii[keep]
        radii[-1] = thin * 0.6
        tube(wood, path, radii, 6 if size[0] > 0.030 else (4 if size[0] > 0.012 else 3), 0.4, tone)


def leafage(leaf, tree, first, sprite, size, rng, hue=0.5, hang=0.0, dense=1.0, open_below=0.0):
    """Leafy twigs on the ends of the branches. Each one enters the crown with its stem and turns to the light."""
    joints, parent, need = tree
    ends = [i for i in range(first, len(joints)) if need[i] <= 2.0 * dense]
    spots = joints[ends]
    middle = spots.mean(0)
    low, high = spots[:, 1].min(), spots[:, 1].max()
    spread = np.linalg.norm((spots - middle) * [1, 0, 1], axis=1).max()
    for i in ends:
        at = joints[i]
        out = unit(at - joints[parent[i]])
        whole = (at - middle) / [spread, max(high - low, 0.1) * 0.5, spread]
        depth = min(1.0, np.linalg.norm(whole))        # 0 in the heart of the crown, 1 on its rim
        height = (at[1] - low) / max(high - low, 0.1)
        if rng.random() < open_below * (1 - height):
            continue
        way = unit(out * 0.75 + whole * [0.5, 0.25, 0.5] + rng.normal(0, 0.25, 3) + [0, 0.10 - hang, 0])
        # The face of the card looks up and outward, the way a twig spreads its leaves.
        face = unit(np.array([0, 1.0, 0]) + whole * [0.7, 0.2, 0.7] + rng.normal(0, 0.45, 3))
        side = unit(np.cross(way, face))
        face = np.cross(side, way)
        length = size * rng.uniform(0.80, 1.20)
        light = np.clip(0.10 + 0.34 * depth + 0.30 * height + rng.normal(0, 0.11), 0.02, 0.84)
        own = rng.normal(hue, 0.13)
        pos, uv, nrm, col = [], [], [], []
        for s in (0.0, 1.0):
            mid = at - out * length * 0.22 + way * length * s - face * length * 0.20 * s * s - [0, hang * 0.35 * length * s * s, 0]
            for edge in (-1, 1):
                p = mid + side * edge * length * 0.5
                pos.append(p)
                uv.append([0.5 + 0.5 * edge, 1 - s])
                nrm.append(unit(unit((p - middle) / [spread, high - low, spread]) * 0.75 + face * 0.70 + [0, 0.25, 0]))
                col.append([np.clip(light + 0.16 * (s - 0.5), 0, 1), np.clip(own, 0, 1), 0.35 + 0.5 * height + 0.15 * s])
        leaf.add(pos, nrm, plants.cell_uv(sprite, uv, rng.random() < 0.5), col, [[0, 1, 3], [0, 3, 2]])


def broadleaf(seed, trunk, radii, boughs, thick, sprite, size, hue, spread=1.6, dead=False, stain=None, **habit):
    """A tree with a crown. A dead one keeps its larger limbs, and some of them have broken off."""
    rng = np.random.default_rng(seed)
    wood, leaf = Mesh(), Mesh()
    hang, open_below = habit.pop("hang", 0.0), habit.pop("open_below", 0.0)
    path = bent(trunk, 10)
    stem(wood, path, np.linspace(*radii, 10), 14, 1.1, 1.0, spread, seed, stain)
    tone = habit.pop("tone", 0.8)
    tree = grow(rng, path, boughs, **habit)
    limbs(wood, tree, len(path), thick, least=0.0085 if dead else 0.0070, tone=tone, snap=0.35 if dead else 0.0, rng=rng)
    if dead:
        return wood, None
    leafage(leaf, tree, len(path), sprite, size, rng, hue, hang, 1.0, open_below)
    return wood, leaf


def bent(points, count=9):
    """A smooth line through a few points."""
    points = np.asarray(points, float)
    t = np.linspace(0, len(points) - 1, count)
    line = np.c_[[np.interp(t, range(len(points)), points[:, i]) for i in range(3)]].T
    for _ in range(2):
        line[1:-1] = 0.25 * line[:-2] + 0.5 * line[1:-1] + 0.25 * line[2:]
    return line


def ring(rng, count, center, reach, radius, lift=0.0, flat=0.7, turn=0.0):
    """Boughs around a trunk, uneven like in a wood where every side gets another share of light."""
    found = []
    for k in range(count):
        a = turn + k * math.tau / count + rng.normal(0, 0.22)
        far, own = reach * rng.uniform(0.72, 1.12), radius * rng.uniform(0.80, 1.18)
        found.append((np.asarray(center, float) + [math.cos(a) * far, lift * rng.uniform(-1, 1), math.sin(a) * far], (own, own * flat, own)))
    return found


def oak(seed, height=1.0, lean=0.0, dead=False):
    """Short thick trunk, wide heavy limbs, a broken crown of separate boughs."""
    rng = np.random.default_rng(seed + 70)
    h = height
    trunk = [[0, -0.1, 0], [0.03, 0.42 * h, -0.02], [lean * 0.5 - 0.04, 0.85 * h, 0.03], [lean + 0.05, 1.30 * h, 0.0]]
    boughs = ring(rng, 5, (lean, 1.22 * h, 0), 0.60, 0.33, 0.16, 0.62) + ring(rng, 3, (lean, 1.74 * h, 0), 0.30, 0.33, 0.12, 0.62, 0.7)
    return broadleaf(seed, trunk, (0.150, 0.060), boughs, 0.074, "oak", 0.33, 0.44, dead=dead, points=330 if dead else 760, reach=0.11, enough=0.105)


def linden(seed, height=2.35, width=0.50):
    """A tall oval of overlapping boughs."""
    rng = np.random.default_rng(seed + 70)
    trunk = [[0, -0.1, 0], [-0.03, height * 0.34, 0.02], [0.03, height * 0.65, -0.03], [0.0, height * 0.93, 0.03]]
    boughs = []
    for k, t in enumerate(np.linspace(0, 1, 4)):
        boughs += ring(rng, 3, (0, height * (0.42 + 0.44 * t), 0), width * math.sin(math.pi * (0.28 + 0.58 * t)), 0.30 - 0.05 * t, 0.10, 0.85, k * 1.1)
    boughs.append(((0, height * 1.0, 0), (0.20, 0.20, 0.20)))
    return broadleaf(seed, trunk, (0.115, 0.026), boughs, 0.050, "linden", 0.31, 0.55, points=820, reach=0.11, enough=0.105)


def elm(seed):
    """Two leaning stems that carry separate clouds of leaves."""
    wood, leaf = Mesh(), Mesh()
    for shoot, (x, z, top) in enumerate(((0.44, 0.10, 1.85), (-0.42, -0.14, 1.42))):
        rng = np.random.default_rng(seed + 70 + shoot)
        trunk = [[0.02 * x, -0.1, 0], [0.12 * x, 0.42, 0.1 * z], [0.55 * x, top * 0.62, 0.6 * z], [x, top, z]]
        boughs = ring(rng, 4, (x * 0.9, top * 0.88, z), 0.34, 0.27, 0.10, 0.60) + [((x, top + 0.18, z), (0.28, 0.17, 0.28))]
        one = broadleaf(seed + shoot, trunk, (0.092 - 0.016 * shoot, 0.026), boughs, 0.044, "elm", 0.30, 0.50, points=430, reach=0.11, enough=0.10)
        for mesh, part in zip((wood, leaf), one):
            mesh.add(*(np.concatenate(part.parts[k]) for k in ("pos", "nrm", "uv", "col", "idx")))
    return wood, leaf


def birch(seed, stems, top=2.75, lean=0.10, dead=False):
    """White slender stems with small hanging boughs and a lot of air."""
    wood, leaf = Mesh(), Mesh()
    for shoot in range(stems):
        rng = np.random.default_rng(seed + 70 + shoot)
        a = shoot * math.tau / stems + 0.6
        high = top - 0.45 * shoot
        far = np.array([math.cos(a) * lean, 0, math.sin(a) * lean])
        trunk = [far * 0.12 + [0, -0.1, 0], far * 0.3 + [0.03, high * 0.35, 0], far * 0.7 + [-0.03, high * 0.7, 0.02], far + [0, high, 0]]
        boughs = []
        for k, t in enumerate(np.linspace(0, 1, 5 if stems == 1 else 4)):
            boughs += ring(rng, 3 if t < 0.8 else 2, far * (0.5 + 0.5 * t) + [0, high * (0.46 + 0.46 * t), 0],
                           (0.42 - 0.27 * t) * (1.0 if stems == 1 else 0.85), 0.20 - 0.05 * t, 0.10, 1.05, k * 1.3)
        boughs.append((far + [0, high + 0.06, 0], (0.10, 0.18, 0.10)))
        one = broadleaf(seed + shoot, trunk, (0.062, 0.012), boughs, 0.022, "birch", 0.27, 0.30, 2.0, dead, (0.36, 0.31, 0.25),
                        hang=0.75, tone=0.42, points=(560, 330, 230)[stems - 1], reach=0.10, enough=0.095, lift=0.22)
        for mesh, part in zip((wood, leaf), one):
            if part is not None:
                mesh.add(*(np.concatenate(part.parts[k]) for k in ("pos", "nrm", "uv", "col", "idx")))
    return wood, (None if dead else leaf)


def needles(leaf, sprite, at, out, size, half, drop, lift, light, rng):
    """One bough: a card folded along its stem that sags and lifts its tip."""
    side = np.array([-out[2], 0, out[0]])
    own, roll = rng.normal(0, 0.06), rng.normal(0, 0.16)
    pos, uv, nrm, col = [], [], [], []
    for s in (0.0, 0.5, 1.0):
        mid = at + out * size * s + [0, -drop * size * s ** 1.2 + lift * size * max(0.0, s - 0.4), 0]
        for edge in (-1, 0, 1):
            pos.append(mid + side * half * edge + [0, -0.24 * half * abs(edge) + roll * half * edge, 0])
            uv.append([0.5 + 0.5 * edge, 1 - s])
            nrm.append(unit(out * (0.50 + 0.35 * s) + side * edge * 0.45 + [0, 0.80, 0]))
            col.append([np.clip(light + 0.52 * s + own - 0.10 * abs(edge), 0, 0.92), np.clip(0.40 + 0.25 * s, 0, 1), 0.3 + 0.5 * s])
    idx = [[r * 3 + c + a, r * 3 + c + b, r * 3 + c + d] for r in range(2) for c in range(2) for a, b, d in ((0, 1, 4), (0, 4, 3))]
    leaf.add(pos, nrm, plants.cell_uv(sprite, uv, rng.random() < 0.5), col, idx)


def snags(wood, rng, trunk, count, low, high, reach, drop):
    """Dry branches without needles: short stubs under a living crown, long ones on a dead tree."""
    for k in range(count):
        t = low + (high - low) * (k + rng.random()) / count
        a = k * GOLDEN + rng.normal(0, 0.3)
        base = trunk(t)
        far = reach * rng.uniform(0.45, 1.15) * (1.05 - t)
        out = np.array([math.cos(a), 0, math.sin(a)])
        middle = base + out * far * 0.55 - [0, drop * far * 0.35, 0]
        tip = base + out * far - [0, drop * far * rng.uniform(0.4, 1.1), 0]
        thick = 0.008 + 0.026 * far
        tube(wood, [base, middle, tip], [thick, thick * 0.75, 0.006], 3, 0.3, 0.75)
        if far > 0.34:
            side = np.array([-out[2], 0, out[0]]) * rng.choice((-1, 1))
            tube(wood, [middle, middle + (out * 0.6 + side) * far * 0.30 - [0, drop * far * 0.2, 0]], [thick * 0.6, 0.006], 3, 0.3, 0.75)


def spruce(seed, height, width, tiers, first, missing, sprite="spruce", lean=0.05, sided=0.0):
    """Layered skirts. An old one loses boughs and lets the trunk show. Sided: how much shorter the boughs of the shaded side are."""
    rng = np.random.default_rng(seed)
    wood, leaf = Mesh(), Mesh()
    trunk = lambda t: np.array([lean * t * t, t * height, -0.6 * lean * t * t])
    path = [trunk(t) for t in np.linspace(0, 0.98, 8)]
    path[0][1] = -0.1
    stem(wood, path, np.linspace(0.026 * height + 0.01, 0.008, 8), 14, 1.0, 0.95, 1.8, seed)
    snags(wood, rng, trunk, 9 if first > 0.15 else 4, 0.09, max(first + 0.12, 0.2), 0.34, 0.5)
    for tier in range(tiers):
        t = tier / (tiers - 1)
        reach = (width * (1 - t) ** 0.88 + 0.09) * rng.uniform(0.82, 1.12)
        count = 9 if t < 0.4 else (7 if t < 0.75 else 5)
        for k in range(count):
            if rng.random() < missing:
                continue
            a = k * math.tau / count + tier * 0.9 + rng.normal(0, 0.18)
            size = reach * rng.uniform(0.74, 1.14) * (1 - sided * (0.5 + 0.5 * math.cos(a - 1.0)))
            at = trunk(first + (0.95 - first) * t ** 0.95) + [0, rng.normal(0, 0.035), 0]
            needles(leaf, sprite, at, np.array([math.cos(a), 0, math.sin(a)]), size, max(0.10, size * 0.44),
                    0.60 - 0.90 * t * t, 0.32, 0.05 + 0.20 * t, rng)
    for k in range(3):
        a = k * math.pi / 3
        out = np.array([math.cos(a), 0, math.sin(a)])
        card(leaf, sprite, trunk(0.96) + [0, 0.10, 0], out, np.array([0, 1.0, 0]), 0.36,
             lambda p: np.repeat([[out[0] * 0.3, 0.95, out[2] * 0.3]], len(p), 0), 0.80, 0.6, 1.0, False)
    return wood, leaf


def dead_conifer(seed, height, reach, broken):
    """A dry trunk that lost its needles years ago, and often its top."""
    rng = np.random.default_rng(seed)
    wood = Mesh()
    trunk = lambda t: np.array([0.10 * t * t, t * height, 0.05 * t])
    path = [trunk(t) for t in np.linspace(0, broken, 8)]
    path[0][1] = -0.1
    radii = np.linspace(0.095, 0.095 * (1.03 - broken) + 0.006, 8)
    stem(wood, path, radii, 14, 1.0, 1.0, 1.9, seed)
    if broken < 0.95:
        # Splinters where the wind took the top.
        for k in range(5):
            a = k * math.tau / 5 + rng.normal(0, 0.2)
            foot = path[-1] + np.array([math.cos(a), 0, math.sin(a)]) * radii[-1] * 0.55
            tube(wood, [foot - [0, 0.05, 0], foot + [0, rng.uniform(0.05, 0.20), 0]], [radii[-1] * 0.55, 0.003], 3, 0.3, 1.0)
    snags(wood, rng, trunk, 34, 0.16, broken * 0.97, reach, 0.55)
    return wood, None


def pine(seed, lean, crown_from, height=3.05, boughs=13):
    """A bare red trunk with flat clouds of needles at the ends of crooked limbs."""
    rng = np.random.default_rng(seed)
    wood, leaf = Mesh(), Mesh()
    trunk = bent([[0, -0.1, 0], [lean * 0.10, height * 0.33, 0.02], [lean * 0.55, height * 0.68, -0.04], [lean, height, 0.0]], 11)
    stem(wood, trunk, np.linspace(0.098, 0.022, 11), 14, 1.0, 1.0, 1.8, seed)
    snags(wood, rng, lambda t: trunk[int(t * 10)], 6, 0.25, max(crown_from, 0.35), 0.40, 0.2)
    for k in range(boughs):
        t = k / (boughs - 1)
        a = k * GOLDEN + seed
        base = trunk[min(10, int(crown_from * 10 + (1 - crown_from) * 10 * t))]
        out = np.array([math.cos(a), 0, math.sin(a)])
        reach = (0.62 * (1 - t) ** 0.6 + 0.12) * rng.uniform(0.70, 1.12)
        tip = base + out * reach + [0, 0.06 + 0.16 * t, 0]
        thick = 0.030 - 0.014 * t
        tube(wood, [base, (base + tip) / 2 - [0, 0.05, 0], tip], [thick, thick * 0.68, thick * 0.3], 5, 0.5, 0.9)
        # Every limb ends in a crown of short boughs under a star of needles.
        for i in range(5):
            b = a + i * math.tau / 5 + rng.normal(0, 0.2)
            way = np.array([math.cos(b), 0, math.sin(b)])
            size = rng.uniform(0.28, 0.40)
            needles(leaf, "pine", tip + [0, 0.02, 0], way, size, size * 0.46, 0.18, 0.15, 0.14 + 0.14 * t, rng)
        up = unit(np.array([0, 1.0, 0]) + out * 0.35 + rng.normal(0, 0.15, 3))
        card(leaf, "pine_star", tip + [0, 0.07, 0], up, unit(np.cross(up, [0.3, 0.1, 1.0])), rng.uniform(0.40, 0.54),
             lambda p, u=up, c=tip: np.array([unit(u + (q - c) * 1.2) for q in p]), 0.46 + 0.16 * t, 0.5, 0.8, rng.random() < 0.5, 0.0)
    return wood, leaf


def save(name, made, bark, normal):
    wood, leaf = made
    points = np.concatenate(wood.parts["pos"] + (leaf.parts["pos"] if leaf else []))
    middle = (points.max(0) + points.min(0)) / 2
    spread = max(np.ptp(points[:, 0]), np.ptp(points[:, 2]))
    shrink = min(1.0, WIDTH / spread)
    for mesh in filter(None, (wood, leaf)):
        # The trunk stays where the cell is. The game centers the box, so an even crown matters more than a straight stem.
        mesh.parts["pos"] = [p * [shrink, 1.0, shrink] for p in mesh.parts["pos"]]
    plants.save(name, wood, leaf, bark, normal)
    print("   trunk is off the middle by", np.round(middle[[0, 2]] * shrink, 2), "width before shrinking", round(float(spread), 2))


def main():
    os.makedirs(OUT, exist_ok=True)
    plants.OUT = OUT
    # The bark is the one of the game, read from its own folder.
    scanned = (BARK % "bark", BARK % "bark_normal")
    dry = (BARK % "deadwood", BARK % "deadwood_normal")
    white = (BARK % "birch_bark", None)
    save("tree", oak(21), *scanned)
    save("tree_b", linden(34), *scanned)
    save("tree_c", elm(58), *scanned)
    save("tree_d", oak(47, 1.18, 0.16), *scanned)
    save("tree_e", linden(91, 2.0, 0.42), *scanned)
    save("tree_dry", oak(63, 1.10, -0.08, True), *dry)
    save("birch", birch(5, 1), *white)
    save("birch_b", birch(18, 2, 2.75, 0.34), *white)
    save("birch_c", birch(40, 3, 2.55, 0.42), *white)
    save("birch_d", birch(77, 1, 3.0, 0.38), *white)
    save("spruce", spruce(3, 3.45, 0.84, 15, 0.09, 0.03), *scanned)
    save("spruce_b", spruce(12, 3.75, 0.58, 14, 0.24, 0.20, "spruce_old"), *scanned)
    save("spruce_c", spruce(31, 2.45, 0.80, 11, 0.05, 0.0), *scanned)
    save("spruce_d", spruce(46, 3.55, 0.78, 14, 0.17, 0.10, "spruce_old", 0.16, 0.45), *scanned)
    save("spruce_dry", dead_conifer(52, 3.3, 0.95, 1.0), *dry)
    save("pine", pine(8, 0.10, 0.52), *scanned)
    save("pine_b", pine(15, 0.45, 0.40), *scanned)
    save("pine_c", pine(27, -0.22, 0.60, 3.35, 11), *scanned)
    save("pine_dry", dead_conifer(66, 3.3, 0.80, 0.80), *dry)


if __name__ == "__main__":
    main()
