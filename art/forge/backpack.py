"""Builds the pack that a fallen hero leaves on the ground: art/ash/loot/death_backpack.glb.
It stands on its blanket roll, the flap looks along +Z and the shoulder straps along -Z. Hero height is 0.9.
Usage: python3 backpack.py"""
import os
import bpy  # provides mathutils
import numpy as np
import glb
from human import BONES, smooth
from wear import RNG, folds, grid, tube
from people import HERE, TEX, materials, surfaces
from figure import rgb

OUT = os.path.join(HERE, "../ash/loot/death_backpack.glb")
W = np.zeros((1, len(BONES)))
HIDE, SEAM, STRAP = "3a2a1f", "120c08", "4a3221"
FUR, FUR_DARK, BLANKET = "a68661", "573c25", "232d47"
ROPE, GOLD, BONE_WHITE, AMBER = "8f8268", "95702f", "a0977f", "963f12"
LOW, TOP = .070, .372


def sack(angle, y, out=0.0):
    """Point of the sack. angle 0 looks along +Z, y goes from LOW to TOP."""
    t = np.clip((y - LOW) / (TOP - LOW), 0, 1)
    # Rounded bottom, full belly, shoulders that close at the top.
    round_ = np.clip(1 - np.clip((.12 - t) / .12, 0, 1) ** 2 * .45, 0, 1) * np.sqrt(np.clip(1 - np.clip((t - .55) / .47, 0, 1) ** 2.4, 0, 1))
    wide, deep = .108 * round_ * (1 + .05 * np.sin(t * np.pi)) + out, .070 * round_ * (1 + .22 * np.sin(np.clip(t * 1.25, 0, 1) * np.pi)) + out
    s, c = np.sin(angle), np.cos(angle)
    bow = lambda v, e: np.sign(v) * np.abs(v) ** e
    z = bow(c, .72) * deep
    # The back lies flat against the wearer.
    return np.stack([bow(s, .72) * wide, y + 0 * angle, np.where(z < 0, z * .72, z)], -1)


def body():
    a, y = np.meshgrid(np.arange(40) / 40 * 2 * np.pi, np.r_[LOW, LOW + .004, np.linspace(LOW + .012, TOP - .02, 22), TOP - .01, TOP - .003], indexing="xy")
    P = sack(a, y)
    P = P + folds(P.reshape(-1, 3), .0016, 4, 46).reshape(P.shape[:2] + (1,)) * np.stack([np.sin(a), 0 * a, np.cos(a)], -1)
    p = grid(P, W, "base", rgb(HIDE), True)
    r = len(P)
    p.f = np.r_[p.f, [[0, i + 1, i] for i in range(1, 39)], [[(r - 1) * 40, (r - 1) * 40 + i, (r - 1) * 40 + i + 1] for i in range(1, 39)]]
    return outwards(p, (0, .2, 0))


def outwards(p, middle):
    q = p.pos[p.f]
    if (np.cross(q[:, 1] - q[:, 0], q[:, 2] - q[:, 0]) * (q.mean(1) - middle)).sum() < 0:
        p.f = p.f[:, ::-1]
    return p


def scales(x, y, size=.027):
    """Tooled leather: rows of overlapping scales. Returns the relief from 0 to 1 and the groove between scales."""
    best, line = np.zeros_like(x), np.ones_like(x)
    row = np.floor(y / (size * .62))
    done = np.zeros(x.shape, bool)
    # The upper row covers the lower one.
    for k in (2, 1, 0):
        r = row + k
        shift = np.where(r % 2 == 0, 0, .5)
        cx = (np.floor(x / size - shift) + .5 + shift) * size
        cy = (r + .25) * size * .62
        d = np.hypot((x - cx) / (size * .54), (y - cy) / (size * .95))
        hit = (d < 1) & (y < cy + size * .35) & ~done
        best[hit] = (.35 + .65 * d ** 2 * (1 - smooth(.86, 1.0, d)))[hit]
        line[hit] = smooth(.80, .98, d)[hit]
        done |= hit
    return best, line


def edge(u):
    """Lower border of the flap."""
    return .128 + .095 * np.abs(u) ** 2.6


def flap():
    n, m, reach = 77, 67, 1.42
    u = np.linspace(-1, 1, n)
    v = np.linspace(0, 1, m)[:, None]
    y = edge(u) * (1 - v) + (TOP - .006) * v
    a = np.broadcast_to(u * reach, y.shape)
    base = sack(a, y)
    h, line = scales(base[..., 0], y)
    border = np.minimum((1 - np.abs(u)) * reach * .09, (y - edge(u))) / .013
    inside = smooth(.8, 1.3, border)
    thick = .0065 + inside * (h * .0070 - .0012)
    P = sack(a, y, 0)
    out = np.stack([np.sin(a), .15 + 0 * a, np.cos(a)], -1)
    p = grid(P + out * thick[..., None], W, "base", rgb(HIDE) * 1.12)
    p.paint(rgb("664832"), (smooth(.55, .95, h) * inside).ravel() * .6)
    p.paint(rgb(SEAM), (line * inside).ravel() * .95)
    p.paint(rgb(STRAP), 1 - inside.ravel())
    outwards(p, (0, .2, -.05))
    # Rolled rim along the border, stitched with a braid.
    rim = np.concatenate([[(P + out * .005)[i, 0] for i in range(m - 6, 0, -3)], (P + out * .005)[0, ::3], [(P + out * .005)[i, -1] for i in range(3, m - 6, 3)]])
    # Two more braids are sewn inside, one in the other.
    o = [p] + braid(rim, .0042, STRAP, 15)
    for k, wide in ((.030, .66), (.075, .34)):
        w = np.linspace(-1, 1, 41)
        side = np.sign(w) * np.minimum(np.abs(w) * 1.9, 1) * wide * reach
        high = edge(side / reach) + k + np.clip(np.abs(w) - .42, 0, 1) / .58 * (.335 - edge(wide) - k)
        o += braid(sack(side, high) + np.stack([np.sin(side), 0 * w, np.cos(side)], -1) * .0115, .0036, STRAP, 15)
    return o


def braid(path, r, col, turns, sides=5, strands=2):
    """Twisted cord along a path."""
    path = np.asarray(path, float)
    k = np.r_[0, np.cumsum(np.linalg.norm(np.diff(path, axis=0), axis=1))]
    n = max(len(path), int(turns * 6) + 1)
    s = np.linspace(0, k[-1], n)
    q = np.stack([np.interp(s, k, path[:, i]) for i in range(3)], 1)
    t = np.gradient(q, axis=0); t /= np.linalg.norm(t, axis=1, keepdims=True)
    up = np.array([.31, .22, .92])
    x = np.cross(t, up); x /= np.linalg.norm(x, axis=1, keepdims=True)
    z = np.cross(t, x)
    o = []
    for i in range(strands):
        w = s / k[-1] * turns * 2 * np.pi + i * 2 * np.pi / strands
        o.append(tube(q + (x * np.cos(w)[:, None] + z * np.sin(w)[:, None]) * r * .62, r * .72, W, "base", rgb(col) * (1 - .10 * i), sides))
    return o


def roll(middle, r, length, col, dark, seed, turns=3.2, sag=.0, lumps=.0022, mat="cloth"):
    """Rolled blanket or hide along X: wrinkled sleeve and the spiral at both ends."""
    sides, n = 26, 25
    x = np.linspace(-.5, .5, n)
    a = np.arange(sides) / sides * 2 * np.pi
    R = r * (1 - .10 * np.abs(2 * x) ** 6)[:, None] * (1 + .045 * np.sin(a * 2 + 1.1))
    P = np.stack([np.broadcast_to(x[:, None] * length, R.shape), np.sin(a) * R * .95 - sag * (2 * x[:, None]) ** 2, np.cos(a) * R], -1)
    q = P.reshape(-1, 3)
    w = folds(q * (.55, 1, 1), lumps, seed, 85).reshape(R.shape)
    P = P + np.stack([0 * w, np.sin(a) * w, np.cos(a) * w], -1)
    sleeve = grid(P + middle, W, mat, rgb(col), True)
    sleeve.paint(rgb(dark), smooth(.1, -1.1, w.ravel() / lumps) * .75)
    outwards(sleeve, np.asarray(middle))
    o = [sleeve]
    # The loose edge of the outer turn.
    b = a[3] - .2
    lip = np.stack([x * length * .985, np.sin(b) * R[:, 3] * .97 - sag * (2 * x) ** 2, np.cos(b) * R[:, 3]], 1) + middle
    o.append(tube(lip, np.full(n, r * .085), W, mat, rgb(col) * 1.08, 5))
    for s in (-1, 1):
        # A stepped disc closes the end, the spiral lies on it.
        rows = np.stack([np.stack([np.full(sides, s * (length * .5 - d)), np.sin(a) * R[0] * .95 * k - sag, np.cos(a) * R[0] * k], -1) for k, d in ((1.0, .001), (.9, .006), (.45, .007), (.03, .006))])
        cap = grid(rows + middle, W, mat, rgb(dark) * .75, True)
        n_ = cap.normals()
        if (n_[:, 0] * s).mean() < 0:
            cap.f = cap.f[:, ::-1]
        o.append(cap)
        t = np.linspace(0, 1, int(turns * 13))
        w_, k = t * turns * 2 * np.pi + seed, .10 + .82 * t
        o.append(tube(np.stack([np.full(len(t), s * (length * .5 - .004)), np.sin(w_) * r * k * .93 - sag, np.cos(w_) * r * k], 1) + middle, r * .105, W, mat, rgb(col), 5, 1.0, (1, 0, 0)))
    return o


def band(points, width, thick, col, across=(1, 0, 0)):
    """Flat leather strap through the points."""
    P = np.asarray(points, float)
    for _ in range(2):
        P = np.concatenate([P[:1], np.stack([P[:-1] * .75 + P[1:] * .25, P[:-1] * .25 + P[1:] * .75], 1).reshape(-1, 3), P[-1:]])
    t = np.gradient(P, axis=0); t /= np.linalg.norm(t, axis=1, keepdims=True)
    x = np.asarray(across, float)
    n = np.cross(t, x); n /= np.linalg.norm(n, axis=1, keepdims=True)
    h, k = width / 2, thick / 2
    ring = [(-h, 0), (-h * .8, k), (h * .8, k), (h, 0), (h * .8, -k), (-h * .8, -k)]
    G = np.stack([P + x * a + n * b for a, b in ring], 1)
    p = grid(G, W, "base", rgb(col), True)
    q = p.pos[p.f]
    near = P[np.argmin(((q.mean(1)[:, None] - P) ** 2).sum(-1), 1)]
    if (np.cross(q[:, 1] - q[:, 0], q[:, 2] - q[:, 0]) * (q.mean(1) - near)).sum() < 0:
        p.f = p.f[:, ::-1]
    return p


def ring(middle, r, wire, col):
    a = np.linspace(0, 2 * np.pi, 17)
    return tube(np.stack([np.cos(a) * r, np.sin(a) * r, 0 * a], 1) + middle, wire, W, "metal", rgb(col), 6, 1.0, (0, 0, 1), False)


def turned(at, rows, tilt, mat, sides=14):
    """Vessel around its own Y axis from (height, radius, colour) rows. tilt: lean along X and Z."""
    a = np.arange(sides) / sides * 2 * np.pi
    d = np.array([tilt[0], 1, tilt[1]]); d /= np.linalg.norm(d)
    x = np.cross(d, (0, 0, 1)); x /= np.linalg.norm(x)
    z = np.cross(x, d)
    P = np.array([at + d * h + r * (np.cos(a)[:, None] * x + np.sin(a)[:, None] * z) for h, r, _ in rows])
    p = grid(P, W, mat, (1, 1, 1), True)
    p.col = np.repeat([rgb(c) for *_, c in rows], sides, 0)
    n = len(rows)
    p.f = np.r_[p.f, [[0, i + 1, i] for i in range(1, sides - 1)], [[(n - 1) * sides, (n - 1) * sides + i, (n - 1) * sides + i + 1] for i in range(1, sides - 1)]]
    q = p.pos[p.f]
    c = at + d * ((q.mean(1) - at) @ d)[:, None]
    if (np.cross(q[:, 1] - q[:, 0], q[:, 2] - q[:, 0]) * (q.mean(1) - c)).sum() < 0:
        p.f = p.f[:, ::-1]
    return p


def pack():
    o = [body()] + flap()
    top = np.array([0, .378, -.004])
    o += roll(top, .046, .36, FUR, FUR_DARK, 3, sag=.012, lumps=.0042, mat="base")
    under = np.array([0, .043, .012])
    o += roll(under, .042, .255, BLANKET, "0f1424", 8, lumps=.0030)
    # Rope around the blanket.
    a = np.linspace(-.35, 2 * np.pi - .15, 30)
    for x in (-.0095, .0095):
        o += braid(np.stack([np.full(30, x), np.sin(a) * .0465, np.cos(a) * .0485], 1) + under, .0085, ROPE, 9)
    o += braid([(.004, .088, .055), (.012, .070, .062), (.018, .040, .063), (.021, .022, .062)], .0065, ROPE, 3)
    # Straps that hold the hide, with a ring on the front of each.
    for s in (-1, 1):
        x = s * .080
        a = np.linspace(-.9, np.pi + .75, 15)
        loop = np.stack([np.full(15, x), np.sin(a) * .0505, np.cos(a) * .0525], 1) + top - (0, .012 * (.08 / .18) ** 2, 0)
        o.append(band(loop, .017, .005, STRAP))
        o.append(ring((x, .366, .0555), .0125, .0030, GOLD))
        o += braid([(x, .356, .057), (x * 1.02, .335, .062), (x * 1.08, .310, .066), (x * 1.13, .285, .064)], .0046, GOLD, 5)
        # Shoulder straps.
        o.append(band([(s * .045, .345, -.035), (s * .050, .350, -.062), (s * .058, .300, -.094), (s * .066, .210, -.098), (s * .068, .130, -.078), (s * .066, .095, -.046)], .026, .008, STRAP))
        # Lower flap strap with a buckle, towards the blanket.
        o.append(band([(s * .062, .178, .086), (s * .062, .140, .087), (s * .060, .100, .073), (s * .058, .082, .056)], .013, .005, STRAP))
        o.append(ring((s * .061, .125, .0875), .0095, .0022, GOLD))
    # Ivory case for maps on the left, amber flask on the right.
    dark, white = "37332d", BONE_WHITE
    o.append(turned(np.array([-.130, .092, .022]), [(0, .008, dark), (.003, .0165, dark), (.014, .0172, dark), (.015, .0160, white), (.060, .0170, white), (.092, .0172, "776e59"), (.093, .0186, dark), (.104, .0186, dark), (.105, .0174, white),
        (.150, .0182, white), (.151, .0198, dark), (.163, .0198, dark), (.164, .0186, white), (.176, .0180, white), (.177, .0120, dark), (.172, .0100, "241f1a")], (-.05, .02), "skin"))
    o += braid([(-.137, .255, .036), (-.122, .285, .050), (-.100, .325, .058), (-.082, .352, .058)], .0034, ROPE, 5)
    amber = "74300c"
    o.append(turned(np.array([.133, .098, .020]), [(0, .012, amber), (.004, .0215, amber), (.018, .0245, AMBER), (.046, .0240, AMBER), (.066, .0180, "b4601f"), (.080, .0100, "b4601f"), (.100, .0085, "b4601f"), (.101, .0110, white), (.108, .0110, white), (.109, .0075, "8a6a48"), (.121, .0070, "8a6a48")], (.03, .02), "glass"))
    a = np.linspace(0, 2 * np.pi, 22)
    for y, r in ((.120, .0252), (.146, .0246), (.186, .0110)):
        o += braid(np.stack([np.cos(a) * r, 0 * a, np.sin(a) * r], 1) + (.133 + (y - .098) * .03, y, .0205), .0030, ROPE, 7)
    o += braid([(.137, .192, .031), (.134, .235, .048), (.112, .305, .062), (.083, .352, .059)], .0034, ROPE, 7)
    return o


def write(parts):
    for p in parts:
        p.tile = .14
    all_m = materials() + [{"name": "glass", "pbrMetallicRoughness": {"metallicFactor": 0, "roughnessFactor": .22}}]
    names = [m["name"] for m in all_m]
    j = {"asset": {"version": "2.0", "generator": "Crown of Ashes | forge"}, "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"name": "death_backpack", "mesh": 0}]}
    w = glb.Writer(j)
    s = surfaces(parts, (1, 1, 1), skinned=False, dirt=False, index=names)
    low = min(x["pos"][:, 1].min() for x in s)
    used = sorted({x["material"] for x in s})
    j["materials"] = [all_m[i] for i in used]
    j["images"] = [{"uri": f"../fabric/{t}_{k}.png"} for t in TEX for k in ("grain", "normal")]
    j["samplers"] = [{"magFilter": 9729, "minFilter": 9987, "wrapS": 10497, "wrapT": 10497}]
    j["textures"] = [{"source": i, "sampler": 0} for i in range(len(j["images"]))]
    for x in s:
        x["pos"] = x["pos"] - (0, low, 0)
        x["material"] = used.index(x["material"])
    j["meshes"] = [{"name": "death_backpack", "primitives": [glb.primitive(w, x, False) for x in s]}]
    w.save(OUT)
    P = np.concatenate([x["pos"] for x in s])
    print(sum(len(x["idx"]) for x in s), "triangles", P.min(0).round(3), P.max(0).round(3))


if __name__ == "__main__":
    write(pack())
