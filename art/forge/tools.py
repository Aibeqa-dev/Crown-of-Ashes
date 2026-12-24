"""Builds art/ash/tools/*.glb: everything a hand can hold. Origin at the grip, shaft along +Y, edge along +Z.
Usage: python3 tools.py [names]"""
import os, sys
import bpy  # provides mathutils
import numpy as np
import glb
from human import unit, rot, smooth
from wear import *
from people import materials, surfaces, TEX
from figure import rgb, STEEL, IRON, BRASS, LEATHER, DARK, STRAP

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../ash/tools")
W = bone("Chest")
WOOD, PALE, STONE = "7d5a38", "a88458", "8d8f8a"


def shaft(lo, hi, r=.0125, col=WOOD, bend=.006, wrap=None):
    y = np.linspace(lo, hi, 9)
    path = np.stack([0 * y, y, bend * np.sin((y - lo) / (hi - lo) * np.pi * 1.6)], 1)
    k = np.interp(y, [lo, lo + .04, (lo + hi) / 2, hi], [r * 1.35, r * 1.02, r * .95, r * 1.08])
    out = [tube(path, k, W, "base", rgb(col), 8, 1.18, (1, 0, 0))]
    if wrap:
        for a, b in wrap:
            out.append(tube([(0, a, 0), (0, (a + b) / 2, 0), (0, b, 0)], [r * 1.22, r * 1.3, r * 1.22], W, "base", rgb(DARK), 8, 1.15, (1, 0, 0)))
    return out


def inside(P, q):
    """Which points q lie inside the polygon P (ray casting)."""
    hit = np.zeros(len(q), bool)
    for a, b in zip(P, np.roll(P, -1, 0)):
        if a[1] == b[1]:
            continue
        cross = (a[1] > q[:, 1]) != (b[1] > q[:, 1])
        hit ^= cross & (q[:, 0] < a[0] + (q[:, 1] - a[1]) / (b[1] - a[1]) * (b[0] - a[0]))
    return hit


def plate(outline, thick, col, mat="metal", edge=None, edge_col=None):
    """Blade from an outline in the YZ plane with a thin edge. thick is a function of the point."""
    from scipy.spatial import Delaunay
    P = np.array(outline, float)
    # Fill with inner rows, so that the thickness can swell.
    c = P.mean(0)
    inner = np.concatenate([c + (P - c) * k for k in (.72, .4)] + [[c]])
    Q = np.concatenate([P, inner])
    t = Delaunay(Q).simplices
    keep = inside(P, Q[t].mean(1))
    t = t[keep]
    h = np.array([thick(q, i < len(P)) for i, q in enumerate(Q)])
    A = np.stack([h, Q[:, 0], Q[:, 1]], 1); B = np.stack([-h, Q[:, 0], Q[:, 1]], 1)
    n = len(Q)
    f = []
    for a, b, d in t:
        v = np.cross(A[b] - A[a], A[d] - A[a])
        tri = [a, b, d] if v[0] > 0 else [a, d, b]
        f += [tri, [n + tri[0], n + tri[2], n + tri[1]]]
    m = len(P)
    for i in range(m):
        j = (i + 1) % m
        f += [[i, j, n + j], [i, n + j, n + i]]
    p = Part(np.r_[A, B], f, W, mat, rgb(col))
    q = p.pos[p.f]; nn = np.cross(q[:, 1] - q[:, 0], q[:, 2] - q[:, 0])
    out = q.mean(1) - np.array([0, *c])
    side = np.arange(len(p.f)) >= 2 * len(t)
    flip = side & ((nn * out).sum(1) < 0)
    p.f[flip] = p.f[flip][:, ::-1]
    p.flat = True
    if edge_col:
        p.paint(rgb(edge_col), np.r_[[edge(q) for q in Q]] .repeat(1).tolist() * 2)
    return p


def axe():
    o = shaft(-.33, .47, .0125, wrap=[(-.06, .07)])
    out = [(.36, .015), (.375, .07), (.325, .150), (.345, .172), (.40, .184), (.455, .172), (.475, .152), (.435, .07), (.44, .015), (.44, -.045), (.37, -.045)]
    o.append(plate(out, lambda q, rim: .003 if q[1] > .15 else (.0165 if q[1] < .03 else .010) * (.8 if rim else 1), "7e8689", edge=lambda q: float(q[1] > .145), edge_col="d3dadd"))
    o.append(tube([(0, .355, 0), (0, .450, 0)], [.021, .021], W, "metal", rgb(IRON), 8, 1.3, (1, 0, 0)))
    return o


def pickaxe(col=STONE, tip="b4b6b0"):
    o = shaft(-.33, .47, .0135, wrap=[(-.06, .07)])
    t = np.linspace(-1, 1, 11)
    path = np.stack([0 * t, .455 - .085 * t ** 2, .235 * t], 1)
    r = np.interp(np.abs(t), [0, .5, .9, 1], [.021, .017, .010, .003])
    k = tube(path, r, W, "metal", rgb(col), 6, 1.15, (0, 1, 0))
    k.paint(rgb(tip), smooth(.17, .21, np.abs(k.pos[:, 2])))
    o += [k, tube([(0, .415, 0), (0, .485, 0)], [.025, .025], W, "metal", rgb(IRON), 8, 1.2, (1, 0, 0))]
    return o


def sword(blade="9a9c96", edge="c9cbc4", guard=IRON, length=.70, width=.026):
    o = [tube([(0, -.075, 0), (0, -.02, 0), (0, .045, 0)], [.0115, .0135, .0120], W, "base", rgb(DARK), 8, 1.2, (1, 0, 0))]
    for y in (-.05, -.015, .02):
        o.append(tube([(0, y - .003, 0), (0, y + .003, 0)], [.0148, .0148], W, "metal", rgb(BRASS) * .8, 8, 1.2, (1, 0, 0)))
    o.append(ball((0, -.096, 0), (.014, .021, .021), W, "metal", rgb(guard), 12, 8))
    o.append(tube([(0, .062, -.098), (0, .054, -.05), (0, .052, 0), (0, .054, .05), (0, .062, .098)], [.010, .0085, .011, .0085, .010], W, "metal", rgb(guard), 7, 1.0, (0, 1, 0)))
    y = [.06, .25, .06 + length * .82, .06 + length * .94, .06 + length]
    hw = [width, width * .96, width * .78, width * .5, .001]
    rows = []
    for yy, h in zip(y, hw):
        rows.append([(0.0012, yy, -h), (.0062 * h / width + .0008, yy, -h * .3), (.0040 * h / width + .0008, yy, 0), (.0062 * h / width + .0008, yy, h * .3), (.0012, yy, h),
                     (-.0012, yy, h), (-.0062 * h / width - .0008, yy, h * .3), (-.0040 * h / width - .0008, yy, 0), (-.0062 * h / width - .0008, yy, -h * .3), (-.0012, yy, -h)])
    b = grid(np.array(rows), W, "metal", rgb(blade), True)
    q = b.pos[b.f]
    if (np.cross(q[:, 1] - q[:, 0], q[:, 2] - q[:, 0]) * (q.mean(1) * (1, 0, 1))).sum() < 0:
        b.f = b.f[:, ::-1]
    b.paint(rgb(edge), (np.abs(b.pos[:, 0]) < .0016).astype(float))
    b.flat = True
    return o + [b]


def knife(blade="9a9c96", edge="c9cbc4"):
    o = [tube([(0, -.06, 0), (0, .0, 0), (0, .045, 0)], [.0115, .0125, .0110], W, "base", rgb(WOOD) * .8, 7, 1.3, (1, 0, 0)), tube([(0, .043, 0), (0, .052, 0)], [.019, .019], W, "metal", rgb(IRON), 8, 1.2, (1, 0, 0))]
    o.append(plate([(.05, -.014), (.05, .016), (.15, .024), (.205, .012), (.235, -.010), (.15, -.014)], lambda q, rim: .0015 if rim else .0045, blade, edge=lambda q: float(q[1] > .010), edge_col=edge))
    return o


def shovel(col=STONE):
    o = shaft(-.42, .36, .0135)
    o.append(tube([(0, -.42, -.05), (0, -.425, 0), (0, -.42, .05)], [.012, .0135, .012], W, "base", rgb(WOOD), 7))
    rows = []
    for y, h, d in ((.33, .022, 0), (.37, .075, .004), (.45, .083, .012), (.53, .072, .010), (.585, .035, .002), (.60, .004, 0)):
        x = np.linspace(-1, 1, 7)
        rows.append(np.stack([d - .014 * (1 - x ** 2), np.full(7, y), x * h], 1))
    p = grid(np.array(rows), W, "metal", rgb(col))
    back = p.copy(); back.pos = back.pos - (.004, 0, 0); back.f = back.f[:, ::-1]
    return o + [p, back, tube([(-.006, .26, 0), (-.007, .40, 0)], [.018, .012], W, "metal", rgb(IRON), 8)]


def hammer():
    return shaft(-.12, .25, .0115, wrap=[(-.07, .05)]) + [
        box((0, .255, .012), (.044, .050, .110), W, "metal", rgb("6f777b")), box((0, .255, .068), (.052, .058, .022), W, "metal", rgb("9aa3a7")), box((0, .255, -.052), (.030, .044, .030), W, "metal", rgb("6f777b"))]


def curve_bow(tip=.60, back=-.150):
    t = np.linspace(-1, 1, 25)
    z = back * np.abs(t) ** 1.9 + .035 * np.clip((np.abs(t) - .84) / .16, 0, 1) ** 1.5 + .012
    return np.stack([0 * t, tip * np.sign(t) * np.abs(t) ** .96, z], 1), t


def bow():
    P, t = curve_bow()
    r = np.interp(np.abs(t), [0, .1, .16, .7, 1], [.0150, .0150, .0130, .0095, .0055])
    o = [tube(P, r, W, "base", rgb("6b4326"), 8, 1.35, (1, 0, 0))]
    o.append(tube([(0, -.055, .012), (0, 0, .013), (0, .055, .012)], [.0175, .0185, .0175], W, "base", rgb(DARK), 9, 1.1, (1, 0, 0)))
    for y in (-.42, -.25, .25, .42):
        i = np.argmin(np.abs(P[:, 1] - y))
        o.append(tube([P[i] - (0, .008, 0), P[i] + (0, .008, 0)], [.0145, .0145], W, "base", rgb("b08a4c"), 8, 1.2, (1, 0, 0)))
    return o


def arrow():
    o = [tube([(0, 0, 0), (0, 0, .62)], [.0034, .0034], W, "base", rgb(PALE), 6, 1, (0, 1, 0))]
    o.append(tube([(0, 0, .60), (0, 0, .62), (0, 0, .665)], [.004, .0095, .0005], W, "metal", rgb(STEEL), 5, .5, (0, 1, 0)))
    for a in (0, 2.09, 4.19):
        v = np.array([np.cos(a), np.sin(a), 0])
        q = [v * .003 + (0, 0, .02), v * .016 + (0, 0, .012), v * .015 + (0, 0, .085), v * .003 + (0, 0, .105)]
        n = np.cross(v, (0, 0, 1)) * .0008
        o.append(Part([x + n for x in q] + [x - n for x in q], [[0, 1, 2, 3], [7, 6, 5, 4]], W, "base", rgb("d9d2bf" if a else "a5483a")))
    return o


def shield():
    """Round wooden shield with a boss. The arm is behind it."""
    n, o = 40, []
    a = np.arange(n) / n * 2 * np.pi
    R0 = .255
    rows = [np.stack([np.sin(a) * R0 * k, np.cos(a) * R0 * k, np.full(n, .075 - .045 * k ** 2)], 1) for k in (.001, .2, .45, .7, .9, 1)]
    face = grid(np.array(rows), W, "base", rgb("7a5634"), True)
    if face.normals()[n + 3][2] < 0:
        face.f = face.f[:, ::-1]
    r, th = np.hypot(face.pos[:, 0], face.pos[:, 1]), np.arctan2(face.pos[:, 0], face.pos[:, 1])
    face = face.split()
    x, y = face.pos[:, 0], face.pos[:, 1]
    face.paint(rgb("8c2f2a"), ((x * y) > 0).astype(float)).paint(rgb("d8c79a"), ((x * y) <= 0).astype(float))
    face.col *= (1 - .30 * np.exp(-(((x / .052) % 1 - .5) / .07) ** 2))[:, None]
    back = face.copy(); back.pos = back.pos - (0, 0, .012); back.f = back.f[:, ::-1]; back.paint(rgb("6b4a30"))
    ring = np.stack([np.sin(a) * R0, np.cos(a) * R0, np.full(n, .026)], 1)
    k = np.arange(7) / 6 * 2 * np.pi
    rim = grid(np.array([ring * (1 + .045 * np.cos(q), 1 + .045 * np.cos(q), 1) + (0, 0, .012 * np.sin(q)) for q in k]), W, "metal", rgb(IRON), True)
    if (rim.normals() * (rim.pos - np.tile(ring, (7, 1)))).sum() < 0:
        rim.f = rim.f[:, ::-1]
    boss = ball((0, 0, .066), (.062, .062, .045), W, "metal", rgb(STEEL), 18, 7, 0, np.pi / 2, np.array([[1, 0, 0], [0, 0, -1], [0, 1, 0]]).T @ np.eye(3))
    o += [face, back, rim, boss]
    for q in a[::5]:
        o.append(ball((np.sin(q) * R0 * .90, np.cos(q) * R0 * .90, .040), (.0085, .0085, .006), W, "metal", rgb(STEEL), 8, 5))
    o.append(tube([(0, -.05, .008), (0, 0, -.004), (0, .05, .008)], [.011, .012, .011], W, "base", rgb(DARK), 6))
    return o


def spear():
    o = shaft(-.98, .86, .0125, col=PALE, bend=.004, wrap=[(-.10, .12)])
    o.append(plate([(.86, -.012), (.93, -.032), (1.08, 0), (.93, .032), (.86, .012)], lambda q, rim: .002 if rim else .009, "9aa3a8", edge=lambda q: float(abs(q[1]) > .025), edge_col="d6dde0"))
    o.append(tube([(0, .79, 0), (0, .88, 0)], [.018, .013], W, "metal", rgb(IRON), 8))
    for k in range(5):
        a = k * 1.256
        o.append(tube([(.012 * np.cos(a), .80, .012 * np.sin(a)), (.022 * np.cos(a), .77, .022 * np.sin(a)), (.018 * np.cos(a), .72, .018 * np.sin(a))], [.007, .008, .002], W, "base", rgb("9c2f2a"), 5))
    return o


def fork():
    o = shaft(-.62, .56, .0125, col=PALE)
    for x in (-1, 0, 1):
        o.append(tube([(0, .54, 0), (0, .60, .065 * x), (.006, .72, .075 * x), (.022, .84, .070 * x)], [.010, .0085, .0075, .002], W, "base" if x else "base", rgb("8a6842"), 6, 1, (1, 0, 0)))
    return o


def rod():
    y = np.linspace(-.25, 1.35, 12)
    P = np.stack([0 * y, y, .10 * np.clip((y - .2) / 1.15, 0, 1) ** 2], 1)
    return [tube(P, np.linspace(.013, .0035, 12), W, "base", rgb(PALE), 7), tube([P[-1], P[-1] * (1, .8, 1) + (0, 0, .05), (0, .55, .13), (0, .12, .02)], [.0012] * 4, W, "base", rgb("e6dfc8"), 4)]


def ladle():
    return shaft(-.12, .30, .0085, col=PALE) + [ball((0, .335, .012), (.036, .036, .028), W, "base", rgb("8a6842"), 12, 8)]


def basket():
    """Hangs from the hand: down is -Z of the grip while the arm rests."""
    n = 26; a = np.arange(n) / n * 2 * np.pi
    rows = []
    for z, r in ((0, .001), (0, .075), (.03, .090), (.07, .099), (.105, .105), (.11, .100), (.08, .092), (.04, .084), (.02, .001)):
        rows.append(np.stack([np.cos(a) * r * 1.25, np.sin(a) * r, np.full(n, z)], 1))
    p = grid(np.array(rows), W, "base", rgb("a27a45"), True)
    if (p.normals()[n * 2:n * 4] * (p.pos[n * 2:n * 4] * (1, 1, 0))).sum() < 0:
        p.f = p.f[:, ::-1]
    p.col *= (1 + .16 * np.sign(np.sin(np.tile(a, len(rows)) * 13) * np.sin(np.repeat(np.arange(len(rows)), n) * 3.1)))[:, None]
    t = np.linspace(0, np.pi, 9)
    o = [p, tube(np.stack([0 * t, np.cos(t) * .10, .095 + np.sin(t) * .13], 1), .007, W, "base", rgb("8a6438"), 6)]
    r = RNG(4)
    for k in range(9):
        c = np.array([r.uniform(-.075, .075), r.uniform(-.05, .05), .085])
        for j in range(3):
            d = unit(np.array([r.normal() * .5, r.normal() * .5, 1]))
            o.append(tube([c, c + d * .035, c + d * .062], [.003, .011, .001], W, "base", rgb(("6f9a4c", "557f3d", "8bb35a")[k % 3]), 5, .4))
    # Turn the opening to the thumb side of a hanging hand: up is +Z of the edge axis reversed.
    for q in o:
        x, y, z = q.pos.T
        q.pos = np.stack([x, y, -(z - .225)], 1)
        q.f = q.f[:, ::-1]
    return o


def crate():
    o = []
    s = np.array([.34, .24, .26])
    for y in (-.08, 0, .08):
        o.append(box((0, y, 0), (s[0], .072, s[2]), W, "base", rgb("93703f") * (1 + .10 * np.sign(y)), bevel=.06))
    for x in (-1, 1):
        for z in (-1, 1):
            o.append(box((x * .155, 0, z * .118), (.040, .262, .036), W, "base", rgb("6f5230"), bevel=.12))
    return o


STEELY = ("b2bbbf", "e4eaec")
TOOLS = {"axe": axe, "pickaxe": pickaxe, "iron_pickaxe": lambda: pickaxe("868f94", "ccd3d6"), "stone_sword": sword, "iron_sword": lambda: sword(*STEELY, BRASS, .74, .024),
         "stone_knife": knife, "iron_knife": lambda: knife(*STEELY), "shovel": shovel, "iron_shovel": lambda: shovel("8f989d"), "hammer": hammer, "bow": bow, "arrow": arrow,
         "shield": shield, "spear": spear, "fork": fork, "rod": rod, "ladle": ladle, "basket": basket, "crate": crate}


def write(name):
    parts = TOOLS[name]()
    for p in parts:
        p.tile = .12
    j = {"asset": {"version": "2.0", "generator": "Crown of Ashes | forge"}, "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"name": name, "mesh": 0}]}
    w = glb.Writer(j)
    s = surfaces(parts, (1, 1, 1), skinned=False, dirt=False)
    used = sorted({x["material"] for x in s})
    all_m = materials()
    j["materials"] = [all_m[i] for i in used]
    j["images"] = [{"uri": f"../fabric/{t}_{k}.png"} for t in TEX for k in ("grain", "normal")]
    j["samplers"] = [{"magFilter": 9729, "minFilter": 9987, "wrapS": 10497, "wrapT": 10497}]
    j["textures"] = [{"source": i, "sampler": 0} for i in range(len(j["images"]))]
    for x in s:
        x["material"] = used.index(x["material"])
    j["meshes"] = [{"name": name, "primitives": [glb.primitive(w, x, False) for x in s]}]
    os.makedirs(OUT, exist_ok=True)
    w.save(f"{OUT}/{name}.glb")
    print(name, sum(len(x["idx"]) for x in s))


if __name__ == "__main__":
    for n in sys.argv[1:] or TOOLS:
        write(n)
