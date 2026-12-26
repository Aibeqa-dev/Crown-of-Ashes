"""Builds trees and undergrowth from leaf cards. Run leaves.py first.

Vertex colors of the foliage: R is ambient light inside the crown, G shifts the hue, B is sway.
"""
import math, os, shutil, sys
import numpy as np
from PIL import Image
import glb
from leaves import CELLS

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "../ash/nature")


def unit(v):
    v = np.asarray(v, float)
    return v / max(np.linalg.norm(v), 1e-9)


class Mesh:
    def __init__(self):
        self.parts = {k: [] for k in ("pos", "nrm", "uv", "col", "idx")}
        self.count = 0

    def add(self, pos, nrm, uv, col, idx):
        for k, v in zip(("pos", "nrm", "uv", "col"), (pos, nrm, uv, col)):
            self.parts[k].append(np.asarray(v, float))
        self.parts["idx"].append(np.asarray(idx) + self.count)
        self.count += len(pos)

    def surface(self, material):
        s = {k: np.concatenate(v) for k, v in self.parts.items()}
        s["material"] = material
        return s


def tube(mesh, path, radii, sides=8, wrap=1.0, tone=1.0, flare=0.0, seed=0):
    """Bark tube along a path. Flare grows root ridges at the first ring."""
    path, rng = np.asarray(path, float), np.random.default_rng(seed)
    pos, nrm, uv, length = [], [], [], 0.0
    ridge = rng.uniform(0, math.tau)
    side = np.array([1.0, 0.0, 0.0])
    for i, (p, r) in enumerate(zip(path, radii)):
        ahead = unit(path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)])
        side = unit(side - ahead * (side @ ahead))
        up = np.cross(ahead, side)
        if i:
            length += np.linalg.norm(p - path[i - 1])
        for k in range(sides + 1):
            a = k * math.tau / sides
            out = side * math.cos(a) + up * math.sin(a)
            swell = 1.0 + flare * max(0.0, 1.0 - i / 2.0) * (0.55 + 0.75 * max(0.0, math.cos(2.5 * a + ridge)))
            pos.append(p + out * r * swell)
            nrm.append(out)
            uv.append([k / sides * wrap, -length * 0.9])
    idx = [[i * (sides + 1) + k + a, i * (sides + 1) + k + b, i * (sides + 1) + k + c]
           for i in range(len(path) - 1) for k in range(sides)
           for a, b, c in ((0, 1, sides + 1), (1, sides + 2, sides + 1))]
    shade = np.repeat([[tone] * 3], len(pos), 0)
    shade *= np.clip(0.55 + 1.6 * np.asarray(pos)[:, 1:2], 0.55, 1.0)
    mesh.add(pos, nrm, uv, shade, idx)


def cell_uv(name, points, flip=False, pad=0.012):
    x, y = CELLS[name]
    p = np.clip(np.asarray(points, float), pad, 1 - pad)
    if flip:
        p = np.c_[1 - p[:, 0], p[:, 1]]
    return (p + [x, y]) / [4.0, 2.0]


def card(mesh, name, center, facing, up, size, normals, light, hue, sway, flip, fall=0.0):
    """Fall darkens the lower edge, which separates a card from the one below it."""
    side = unit(np.cross(up, facing)) * size * 0.5
    rise = unit(np.cross(facing, side)) * size * 0.5
    pos = [center - side - rise, center + side - rise, center + side + rise, center - side + rise]
    mesh.add(pos, normals(np.asarray(pos)), cell_uv(name, [[0, 1], [1, 1], [1, 0], [0, 0]], flip),
             [[np.clip(light + d, 0, 1), np.clip(hue, 0, 1), sway] for d in (-fall, -fall, 0.55 * fall, 0.55 * fall)],
             [[0, 1, 2], [0, 2, 3]])


def crown(mesh, name, puffs, cards, size, rng):
    """Covers every puff with leaf cards and lights the crown as one soft volume."""
    middle = np.mean([p[0] for p in puffs], 0)
    low = min(p[0][1] - p[1][1] for p in puffs)
    high = max(p[0][1] + p[1][1] for p in puffs)
    weight = np.array([np.prod(np.asarray(p[1])) ** (2 / 3) for p in puffs])
    for (center, radius), share in zip(puffs, weight / weight.sum()):
        center, radius = np.asarray(center, float), np.asarray(radius, float)
        own_hue = rng.normal(0.5, 0.10)
        for k in range(max(6, int(cards * share))):
            # An even spiral with a little noise leaves no bald patches.
            n = max(6, int(cards * share))
            y = 1 - 2 * (k + 0.5) / n
            y = 0.92 * y + 0.08
            a = k * 2.399963 + rng.normal(0, 0.25)
            out = np.array([math.sqrt(max(0, 1 - y * y)) * math.cos(a), y, math.sqrt(max(0, 1 - y * y)) * math.sin(a)])
            at = center + out * radius * rng.uniform(0.74, 1.16)
            facing = unit(out + rng.normal(0, 0.38, 3) + [0, 0.30, 0])
            up = unit(rng.normal(0, 0.5, 3) + [0, 1.0, 0])
            # Cards buried in other puffs only cost fill rate.
            if any(np.linalg.norm((at - np.asarray(c)) / np.asarray(r)) < 0.62 for c, r in puffs if c is not None and not np.allclose(c, center)):
                continue
            height = (at[1] - low) / (high - low)
            light = min(0.76, 0.20 + 0.36 * height + 0.26 * out[1] + rng.normal(0, 0.11))

            def normals(p, c=center, r=radius, f=facing):
                local = (p - c) / r
                whole = (p - middle) / (high - low)
                n = 0.62 * local / np.linalg.norm(local, axis=1, keepdims=True) \
                    + 0.55 * whole / np.linalg.norm(whole, axis=1, keepdims=True) + 0.45 * f + [0, 0.25, 0]
                return n / np.linalg.norm(n, axis=1, keepdims=True)

            card(mesh, name, at, facing, up, size * rng.uniform(0.70, 1.30), normals, light,
                 own_hue + rng.normal(0, 0.09), 0.35 + 0.65 * height, rng.random() < 0.5, 0.24)


def broadleaf(seed, kind):
    rng = np.random.default_rng(seed)
    wood, leaf = Mesh(), Mesh()
    slim = kind == "birch"
    top = 2.30 if slim else 1.75
    lean = rng.normal(0, 0.07, 2)
    path = [np.array([lean[0] * t * t * 2 + 0.03 * math.sin(5 * t + seed), t * top, lean[1] * t * t * 2 + 0.03 * math.cos(4 * t)])
            for t in np.linspace(0, 1, 9)]
    path[0][1] = -0.10
    thick = 0.075 if slim else 0.125
    tube(wood, path, [thick * (1 - 0.72 * t) for t in np.linspace(0, 1, 9)], 9, 1.0, 1.0, 0.55 if slim else 0.85, seed)
    puffs = []
    if slim:
        puffs.append((path[-1] + [0, 0.42, 0], (0.36, 0.44, 0.36)))
        for k in range(6):
            a = k * 2.4 + rng.normal(0, 0.25)
            t = 0.52 + 0.085 * k
            reach = 0.50 - 0.045 * k
            base = path[int(t * 8)]
            tip = base + [math.cos(a) * reach, 0.26, math.sin(a) * reach]
            tube(wood, [base, (base + tip) / 2 + [0, 0.05, 0], tip], [0.026, 0.018, 0.008], 5, 0.4, 0.75)
            puffs.append((tip, (0.36, 0.30, 0.36)))
        crown(leaf, "birch", puffs, 250, 0.40, rng)
    else:
        puffs.append((path[-1] + [0, 0.46, 0], (0.60, 0.48, 0.60)))
        for k in range(6):
            a = k * math.tau / 6 + rng.normal(0, 0.22)
            low = k % 2
            reach = rng.uniform(0.62, 0.76) if low else rng.uniform(0.48, 0.62)
            base = path[5 if low else 7]
            tip = base + [math.cos(a) * reach, rng.uniform(0.30, 0.42), math.sin(a) * reach]
            tube(wood, [base, (base + tip) / 2 + [0, -0.04, 0], tip], [0.055, 0.036, 0.014], 6, 0.6, 0.8)
            puffs.append((tip, np.array((0.46, 0.36, 0.46)) * rng.uniform(0.88, 1.12)))
        crown(leaf, "broad", puffs, 330, 0.48, rng)
    return wood, leaf


def conifer(seed, kind):
    rng = np.random.default_rng(seed)
    wood, leaf = Mesh(), Mesh()
    spruce = kind == "spruce"
    height = 3.35 if spruce else 3.15
    bend = rng.normal(0, 0.05, 2)
    trunk = lambda t: np.array([bend[0] * t * t, t * height, bend[1] * t * t])
    path = [trunk(t) for t in np.linspace(0, 0.97, 8)]
    path[0][1] = -0.10
    tube(wood, path, [0.095 * (1 - 0.93 * t) for t in np.linspace(0, 1, 8)], 8, 1.0, 0.95, 0.75, seed)
    tiers = 13 if spruce else 9
    first = 0.15 if spruce else 0.34
    for tier in range(tiers):
        t = tier / (tiers - 1)
        at = trunk(first + (0.94 - first) * t ** 0.92)
        reach = (0.80 * (1 - t) ** 0.85 + 0.13) if spruce else (0.86 * math.sin(math.pi * (0.24 + 0.70 * t)) ** 0.9 + 0.05)
        count = 9 if t < 0.45 else (7 if t < 0.8 else 5)
        for k in range(count):
            a = k * math.tau / count + tier * 1.1 + rng.normal(0, 0.13)
            out = np.array([math.cos(a), 0, math.sin(a)])
            side = np.array([-out[2], 0, out[0]])
            size = reach * rng.uniform(0.86, 1.14)
            drop = (0.42 - 0.75 * t ** 2) if spruce else (0.02 - 0.55 * t)
            half = size * (0.40 if spruce else 0.48)
            own = rng.normal(0, 0.10)
            roll = rng.normal(0, 0.16)
            pos, uv, nrm, col = [], [], [], []
            for row, s in enumerate((0.0, 0.5, 1.0)):
                # Boughs sag in the middle and lift their tips.
                sink = -drop * size * (s ** 1.2) + (0.13 * size * max(0.0, s - 0.5) * 2 if spruce else 0.10 * size * s)
                mid = at + out * size * s + [0, sink + 0.03, 0]
                for edge in (-1, 0, 1):
                    fold = -0.20 * half * abs(edge) + roll * half * edge
                    pos.append(mid + side * half * edge + [0, fold, 0])
                    uv.append([0.5 + 0.5 * edge, 1 - s])
                    nrm.append(unit(out * (0.45 + 0.35 * s) + side * edge * 0.40 + [0, 0.85, 0]))
                    col.append([np.clip(0.02 + 0.72 * s + 0.20 * t + own - 0.10 * abs(edge), 0, 1),
                                np.clip(0.42 + 0.25 * s + rng.normal(0, 0.05), 0, 1), 0.25 + 0.55 * t + 0.2 * s])
            idx = [[r * 3 + c + a_, r * 3 + c + b_, r * 3 + c + c_] for r in range(2) for c in range(2)
                   for a_, b_, c_ in ((0, 1, 4), (0, 4, 3))]
            leaf.add(pos, nrm, cell_uv(kind, uv, rng.random() < 0.5), col, idx)
    # The leader closes the top.
    for k in range(3):
        a = k * math.pi / 3
        out = np.array([math.cos(a), 0, math.sin(a)])
        size = 0.46
        card(leaf, kind, trunk(0.95) + [0, 0.10, 0], out, np.array([0, 1.0, 0]), size,
             lambda p: np.repeat([[out[0] * 0.3, 0.95, out[2] * 0.3]], len(p), 0), 0.95, 0.6, 1.0, False)
    return wood, leaf


def spray(mesh, name, count, size, tilt, rng, center=(0, 0, 0), spin=0.0, light=(0.45, 0.95)):
    """Cards rooted at one point: grass, flowers and fern fronds."""
    for k in range(count):
        a = spin + k * math.tau / count + rng.normal(0, 0.18)
        out = np.array([math.cos(a), 0, math.sin(a)])
        side = np.array([-out[2], 0, out[0]])
        own = size * rng.uniform(0.8, 1.15)
        rows = (0.0, 0.35, 0.7, 1.0)
        pos, uv, nrm, col = [], [], [], []
        for s in rows:
            lean = tilt * (s + 0.55 * s * s) * 0.65
            mid = np.asarray(center) + out * own * math.sin(lean) * s + [0, own * math.cos(min(lean, 1.75)) * s, 0]
            for edge in (-1, 1):
                pos.append(mid + side * own * (0.20 if name == "fern" else 0.36) * edge)
                uv.append([0.5 + 0.5 * edge, 1 - s])
                nrm.append(unit(out * 0.35 + [0, 1, 0]))
                col.append([light[0] + (light[1] - light[0]) * s, np.clip(rng.normal(0.5, 0.05), 0, 1), s * 0.5])
        idx = [[r * 2 + a_, r * 2 + b_, r * 2 + c_] for r in range(3) for a_, b_, c_ in ((0, 1, 3), (0, 3, 2))]
        mesh.add(pos, nrm, cell_uv(name, uv, rng.random() < 0.5), col, idx)


def bush(seed):
    rng = np.random.default_rng(seed)
    leaf = Mesh()
    puffs = [((0, 0.20, 0), (0.27, 0.23, 0.27)), ((0.24, 0.13, 0.07), (0.20, 0.17, 0.20)),
             ((-0.17, 0.13, 0.19), (0.20, 0.16, 0.20)), ((-0.05, 0.11, -0.24), (0.18, 0.15, 0.18))]
    crown(leaf, "bush", puffs, 60, 0.26, rng)
    return leaf


def save(name, wood, leaf, bark, normal):
    materials, images, surfaces = [], [], []

    def material(kind, base, bump=None):
        m = {"name": kind, "doubleSided": kind == "foliage",
             "pbrMetallicRoughness": {"metallicFactor": 0, "roughnessFactor": 0.9, "baseColorTexture": {"index": len(images)}}}
        images.append(base)
        if bump:
            m["normalTexture"] = {"index": len(images)}
            images.append(bump)
        materials.append(m)
        return len(materials) - 1

    if wood:
        surfaces.append(wood.surface(material("base", bark, normal)))
    surfaces.append(leaf.surface(material("foliage", "foliage.png")))
    j = {"asset": {"version": "2.0", "generator": "Crown of Ashes | forge"}, "scene": 0,
         "scenes": [{"name": name, "nodes": [0]}], "nodes": [{"name": "Body", "mesh": 0}],
         "materials": materials, "images": [{"uri": i} for i in images],
         "samplers": [{"magFilter": 9729, "minFilter": 9987, "wrapS": 10497, "wrapT": 10497}],
         "textures": [{"source": i, "sampler": 0} for i in range(len(images))]}
    w = glb.Writer(j)
    j["meshes"] = [{"name": "Body", "primitives": [glb.primitive(w, s, False) for s in surfaces]}]
    w.save(os.path.join(OUT, name + ".glb"))
    print(name, sum(len(s["idx"]) for s in surfaces), "triangles",
          [round(float(np.ptp(np.concatenate([s["pos"] for s in surfaces])[:, a])), 2) for a in range(3)])


def main():
    for name, seed in (("tree", 21), ("tree_b", 34), ("tree_c", 58)):
        save(name, *broadleaf(seed, "broad"), "bark.jpg", "bark_normal.jpg")
    for name, seed in (("birch", 5), ("birch_b", 18)):
        save(name, *broadleaf(seed, "birch"), "birch_bark.jpg", None)
    for name, seed in (("spruce", 3), ("spruce_b", 12)):
        save(name, *conifer(seed, "spruce"), "bark.jpg", "bark_normal.jpg")
    for name, seed in (("pine", 8), ("pine_b", 15)):
        save(name, *conifer(seed, "pine"), "bark.jpg", "bark_normal.jpg")
    rng = np.random.default_rng(4)
    save("bush", None, bush(2), None, None)
    fern = Mesh()
    spray(fern, "fern", 11, 0.36, 1.20, rng, spin=0.3)
    spray(fern, "fern", 4, 0.28, 0.60, rng)
    save("fern", None, fern, None, None)
    flower = Mesh()
    spray(flower, "flower", 3, 0.30, 0.30, rng)
    save("flowers", None, flower, None, None)
    tall = Mesh()
    for k in range(3):
        a = k * 2.1
        spray(tall, "blades", 3, 0.30, 0.42, rng, (0.10 * math.cos(a), 0, 0.10 * math.sin(a)), a)
    save("tall_grass", None, tall, None, None)


if __name__ == "__main__":
    main()
