"""Builds art/ash/animals/pig.glb and chicken.glb: smooth sculpted parts that match the joints
of scripts/world_models_3d.gd (Body, Head and Leg0..n, all in model space)."""
import os, sys
import bpy
import numpy as np
from skimage.measure import marching_cubes
import glb
from human import unit, smooth, rot, BONES
from wear import Part, tube, ball, RNG, merge
from figure import rgb, simplify
from people import surfaces, materials, HERE

OUT = os.path.join(HERE, "../ash/animals")
W0 = np.zeros((1, len(BONES)))


def ell(P, c, r, R=None):
    q = P - np.asarray(c, float)
    if R is not None:
        q = q @ R
    r = np.asarray(r, float)
    k = np.linalg.norm(q / r, axis=-1)
    return k * (k - 1) / np.maximum(np.linalg.norm(q / r ** 2, axis=-1), 1e-6)


def cone(P, a, b, ra, rb):
    a, b = np.asarray(a, float), np.asarray(b, float)
    d = b - a
    t = np.clip((P - a) @ d / (d @ d), 0, 1)
    return np.linalg.norm(P - a - t[..., None] * d, axis=-1) - (ra + (rb - ra) * t)


def join(a, b, k=.05):
    h = np.clip(.5 + .5 * (b - a) / k, 0, 1)
    return b + (a - b) * h - k * h * (1 - h)


def cut(a, b, k=.02):
    return -join(-a, b, k)


def sculpt(f, lo, hi, step, target, paint, mat="base"):
    axes = [np.arange(l, h + step, step) for l, h in zip(lo, hi)]
    G = np.stack(np.meshgrid(*axes, indexing="ij"), -1)
    v, t, _, _ = marching_cubes(f(G), 0, spacing=(step,) * 3)
    p = Part(v + lo, t, W0, mat)
    q = p.pos[p.f]
    n = np.cross(q[:, 1] - q[:, 0], q[:, 2] - q[:, 0])
    if (q.mean(1) * n).sum() < 0:
        p.f = p.f[:, ::-1]
    p.relax(2, .4)
    p = simplify(p, target)
    p.col = np.clip(paint(p.pos, p.normals()), 0, 1)
    p.tile = .5
    return p


def tuft(parts, at, d, L, r0, col, sides=4, flat=.5):
    parts.append(tube([at, at + d * L * .5, at + d * L + (0, -L * .15, 0)], [r0, r0 * .8, r0 * .08], W0, "base", col, sides, flat, (0, 1, .1)))


def blend(a, b, t):
    return a * (1 - t[:, None]) + b * t[:, None]


def pig():
    hide, dark, pink, pale = rgb("c9aaa0"), rgb("5f4a40"), rgb("dfb0a6"), rgb("dcc2b6")
    r = RNG(4)
    def spots(P):
        s = np.sin(P[:, 0] * 7 + 1.3) * np.sin(P[:, 1] * 6 + P[:, 2] * 3) + .7 * np.sin(P[:, 2] * 8.5 + 2 * np.sin(P[:, 1] * 5))
        return smooth(.42, .62, s)
    def skin(P, n):
        c = blend(np.tile(hide, (len(P), 1)), pale, smooth(.42, .22, P[:, 1]) * .8)
        c = blend(c, dark, spots(P) * .85)
        return c * (.94 + .06 * np.sin(P[:, 1:2] * 60 + P[:, 2:] * 23))
    def trunk(P):
        f = ell(P, (0, .50, -.30), (.315, .300, .46))
        f = join(f, ell(P, (0, .515, -.02), (.320, .315, .40)), .12)
        f = join(f, ell(P, (0, .53, .24), (.255, .260, .27)), .12)
        f = join(f, ell(P, (0, .39, -.10), (.26, .20, .46)), .10)       # belly
        for s in (-1, 1):
            f = join(f, ell(P, (s * .205, .41, -.48), (.135, .235, .185)), .07)
            f = join(f, ell(P, (s * .200, .42, .275), (.120, .200, .145)), .07)
            f = join(f, cone(P, (s * .25, .36, -.49), (s * .25, .20, -.49), .115, .082), .05)
            f = join(f, cone(P, (s * .25, .36, .30), (s * .25, .20, .30), .105, .078), .05)
        # Shallow crease along the hindquarter
        return f + .004 * np.sin(P[..., 1] * 26) * np.exp(-((P[..., 2] - .40) / .08) ** 2)
    body = [sculpt(trunk, (-.45, .06, -.88), (.45, .92, .60), .022, 2600, skin)]
    tail = [np.array([0, .60, -.735])]
    for k in range(1, 15):
        a = k * .62
        tail.append(np.array([np.sin(a) * .040, .60 + (1 - np.cos(a)) * .038, -.735 - .0115 * k]))
    body.append(tube(tail, np.linspace(.020, .009, 15), W0, "base", pink, 7))
    for k in range(120):           # bristles along the spine
        z = r.uniform(-.60, .40); x = r.normal() * .040
        y = .50 + .315 * np.sqrt(max(0, 1 - ((z + .10) / .72) ** 2)) - .6 * x * x * 6
        tuft(body, np.array([x, y - .014, z]), unit(np.array([x * 5, .75, -.9 + r.normal() * .15])), r.uniform(.045, .075), .0085, dark * r.uniform(.75, 1.3))

    def skull(P):
        f = ell(P, (0, .575, .43), (.205, .215, .215))
        f = join(f, ell(P, (0, .50, .36), (.225, .220, .20)), .08)
        f = join(f, cone(P, (0, .545, .50), (0, .470, .79), .158, .088), .06)
        f = join(f, ell(P, (0, .420, .56), (.105, .070, .20)), .05)
        for s in (-1, 1):
            f = join(f, ell(P, (s * .115, .475, .485), (.088, .105, .115)), .05)
            f = join(f, ell(P, (s * .098, .650, .555), (.046, .026, .055)), .03)       # brow
            f = cut(f, ell(P, (s * .128, .603, .600), (.034, .026, .030)), .018)
        f = join(f, ell(P, (0, .462, .815), (.100, .080, .030)), .014)                 # snout disc
        for s in (-1, 1):
            f = cut(f, ell(P, (s * .036, .466, .846), (.017, .026, .030)), .010)
            f = cut(f, cone(P, (s * .02, .392, .74), (s * .095, .425, .60), .008, .009), .010)   # mouth
        return f
    def face(P, n):
        c = skin(P, n)
        c = blend(c, pink, smooth(.60, .80, P[:, 2]))
        for s in (-1, 1):
            d = np.linalg.norm(P - (s * .036, .466, .835), axis=1)
            c = blend(c, rgb("5b3430"), smooth(.028, .014, d))
            d = np.linalg.norm(P - (s * .125, .603, .585), axis=1)
            c = blend(c, dark * .8, smooth(.055, .030, d) * .7)
        return c
    head = [sculpt(skull, (-.33, .22, .10), (.33, .86, .92), .0125, 3000, face)]
    for s in (-1, 1):
        head.append(ball((s * .117, .600, .577), (.024,) * 3, W0, "eye", rgb("1d1310"), 10, 8))
        # Folded ears lean forward.
        n, m = 9, 9
        P = np.zeros((m, n, 3))
        for i in range(m):
            t = i / (m - 1)
            w = .092 * np.sin(np.pi * (.22 + .78 * t) ** .85) + .004
            c = np.array([s * (.115 + .085 * t), .720 + .185 * np.sin(t * 1.5), .420 + .085 * t ** 2.2])
            for k in range(n):
                u = k / (n - 1) * 2 - 1
                P[i, k] = c + u * w * unit(np.array([1, -.30 * s, -.45 * s])) + (1 - u * u) * .030 * np.array([0, .1, -1])
        from wear import grid
        e = grid(P, W0, "base", hide)
        back = e.copy()
        nn = e.normals()
        e.pos, back.pos = e.pos + nn * .006, back.pos - nn * .006
        back.f = back.f[:, ::-1]
        front = e if nn[:, 2].mean() > 0 else back
        for q in (e, back):
            q.paint(pink * .92 if q is front else hide * .85)
        head += [e, back]
    legs = []
    for x, z in ((-.25, .30), (.25, .30), (-.25, -.49), (.25, -.49)):
        hind = z < 0
        def leg(P, x=x, z=z, hind=hind):
            k = -.025 if hind else .008
            f = cone(P, (x, .335, z), (x, .215, z + k), .092 if hind else .084, .056)
            f = join(f, cone(P, (x, .215, z + k), (x, .095, z + .004), .054, .043), .03)
            f = join(f, ell(P, (x, .080, z + .012), (.050, .034, .052)), .02)
            for s in (-1, 1):
                f = join(f, cut(ell(P, (x + s * .024, .034, z + .026), (.028, .052, .052)), P[..., 1] - .002, .006), .006)
            return f
        def coat(P, n):
            c = skin(P, n)
            return blend(blend(c, dark, smooth(.20, .10, P[:, 1]) * .8), rgb("2e2420"), smooth(.066, .054, P[:, 1]))
        legs.append([sculpt(leg, (x - .13, -.02, z - .14), (x + .13, .46, z + .14), .0115, 700, coat)])
    return [body, head, *legs]


def chicken():
    rust, gold, cream, dark, tailc = rgb("8f5a3c"), rgb("c0935a"), rgb("e0bd86"), rgb("54301f"), rgb("20332f")
    r = RNG(9)
    def trunk(P):
        f = ell(P, (0, .345, -.045), (.165, .150, .230), rot((1, 0, 0), .20))
        f = join(f, ell(P, (0, .335, .070), (.140, .140, .130)), .07)
        f = join(f, cone(P, (0, .390, .085), (0, .505, .140), .105, .068), .05)
        f = join(f, cone(P, (0, .385, -.17), (0, .475, -.300), .100, .040), .06)
        for s in (-1, 1):
            f = join(f, ell(P, (s * .085, .250, -.005), (.062, .085, .075)), .04)
        return f
    def plum(P, n):
        c = blend(np.tile(rust, (len(P), 1)), gold, smooth(-.02, .12, P[:, 2]) * smooth(.25, .42, P[:, 1]))
        c = blend(c, cream, smooth(.30, .22, P[:, 1]) * .7)
        row = np.sin(P[:, 1] * 95 + 1.5 * np.sin(np.arctan2(P[:, 0], P[:, 2] + .05) * 16))
        return c * (1 + .10 * row[:, None])
    body = [sculpt(trunk, (-.26, .12, -.40), (.26, .62, .28), .0135, 1700, plum)]
    from wear import grid
    def feather(base, d, side, L, w, col, bend=(0, -.2, 0), rows=6, thick=.004):
        """A flat vane with a raised quill."""
        P = np.zeros((rows, 5, 3))
        up = unit(np.cross(side, d))
        for i in range(rows):
            t = i / (rows - 1)
            c = base + d * L * t + np.asarray(bend) * L * t * t
            ww = w * (np.sin(np.pi * (.18 + .80 * t)) ** .7)
            for k in range(5):
                u = k / 4 * 2 - 1
                P[i, k] = c + side * ww * u + up * (1 - abs(u)) * thick * 1.6
        a = grid(P, W0, "base", col)
        a.col *= (np.linspace(.78, 1.18, rows).repeat(5) * np.tile([.82, 1, 1.15, 1, .82], rows))[:, None]
        b = a.copy(); b.pos = b.pos - a.normals() * thick; b.f = b.f[:, ::-1]
        return [a, b]
    for s in (-1, 1):                  # wings: three overlapping rows
        for row, (n, L, col) in enumerate(((7, .215, dark * 1.15), (7, .155, rust * .85), (6, .105, rust * 1.12))):
            for k in range(n):
                t = k / (n - 1)
                b = np.array([s * (.158 + .012 * row - .018 * abs(t - .4)), .425 - .125 * t + .010 * row, .055 - .030 * t - .010 * row])
                d = unit(np.array([s * .02, -.10 - .28 * t, -1]))
                body += feather(b, d, unit(np.array([s * .16, 1, -.10])), L * (1 - .18 * t), .031, col * r.uniform(.9, 1.12), (-s * .06, .06, 0))
    for k in range(9):                 # sickle tail
        u = k / 8 * 2 - 1
        b = np.array([u * .030, .452, -.262])
        d = unit(np.array([u * .50, .95 - .30 * abs(u), -.62]))
        body += feather(b, d, unit(np.cross((1, 0, u * 1.1), d)), .225 - .045 * abs(u), .036, (tailc if k % 2 else tailc * 1.5) * r.uniform(.9, 1.2), (0, -.34, -.42), 8)
    for k in range(80):                # hackles
        a = r.uniform(-np.pi, np.pi); t = r.uniform(0, 1)
        c = np.array([0, .515 - .135 * t, .140 - .055 * t]); rad = .066 + .046 * t
        o = np.array([np.sin(a), .1, np.cos(a)])
        b = c + o * rad
        body += feather(b - o * .004, unit(o * .28 + (0, -1, -.12)), unit(np.cross(o, (0, 1, 0))), r.uniform(.050, .070), .0125, gold * r.uniform(.85, 1.25), (0, 0, 0), 4, .003)

    def skull(P):
        f = ell(P, (0, .600, .185), (.066, .068, .078))
        return join(f, cone(P, (0, .590, .175), (0, .490, .140), .058, .070), .03)
    def face(P, n):
        c = blend(np.tile(gold, (len(P), 1)), rust, smooth(.58, .64, P[:, 1]) * .6)
        for s in (-1, 1):
            d = np.linalg.norm((P - (s * .058, .598, .215)) * (1, 1.1, .9), axis=1)
            c = blend(c, rgb("b8372c"), smooth(.046, .034, d))
        return c
    head = [sculpt(skull, (-.12, .42, .05), (.12, .70, .30), .009, 700, face)]
    red = rgb("bf2f27")
    def crest(P):
        f = cone(P, (0, .655, .235), (0, .650, .125), .016, .015)
        for z, h in ((.236, .688), (.207, .712), (.175, .720), (.143, .706), (.112, .682)):
            f = join(f, cone(P, (0, .655, z + .006), (0, h, z - .006), .013, .0085), .012)
        return f
    head.append(sculpt(crest, (-.04, .62, .07), (.04, .75, .28), .0055, 420, lambda P, n: np.tile(red, (len(P), 1)) * (.8 + 3.2 * (P[:, 1:2] - .65))))
    for s in (-1, 1):
        head.append(ball((s * .020, .533, .238), (.014, .032, .015), W0, "base", red, 8, 7, R=rot((0, 0, 1), s * .1)))
        head.append(ball((s * .0595, .612, .218), (.0135,) * 3, W0, "eye", rgb("d98a2b"), 10, 7))
        head.append(ball((s * .0675, .613, .2215), (.0075,) * 3, W0, "eye", rgb("120c0a"), 8, 6))
    head.append(tube([(0, .596, .245), (0, .592, .280), (0, .574, .318)], [.026, .018, .003], W0, "base", rgb("dba247"), 8, .75))
    head.append(tube([(0, .578, .245), (0, .574, .272), (0, .566, .295)], [.020, .012, .003], W0, "base", rgb("b98238"), 8, .55))
    legs = []
    ochre = rgb("cf9a45")
    for x in (-.09, .09):
        z, L = .02, []
        L.append(tube([(x, .235, z - .030), (x, .190, z - .030), (x, .150, z - .026)], [.052, .040, .016], W0, "base", rust * .95, 9))
        L.append(tube([(x, .165, z - .028), (x, .100, z - .012), (x, .016, z - .006)], [.0135, .0105, .012], W0, "base", ochre, 7))
        for a, l in ((-.55, .060), (0, .072), (.55, .060), (np.pi, .034)):
            d = np.array([np.sin(a), 0, np.cos(a)])
            f0 = np.array([x, .014, z - .006])
            L.append(tube([f0, f0 + d * l * .55 + (0, .002, 0), f0 + d * l * .85 + (0, -.004, 0), f0 + d * l + (0, -.012, 0)], [.0095, .0085, .0065, .002], W0, "base", ochre * .95, 6))
        for k in range(6):
            L.append(ball((x, .032 + k * .019, z - .004 - .0012 * k + .002), (.0105, .0045, .0105), W0, "base", ochre * 1.12, 7, 5))
        legs.append(L)
    return [body, head, *legs]


def write(name, parts, names):
    os.makedirs(OUT, exist_ok=True)
    j = {"asset": {"version": "2.0", "generator": "Crown of Ashes | forge"}, "scene": 0, "scenes": [{"nodes": list(range(len(parts)))}], "nodes": [], "meshes": []}
    w = glb.Writer(j)
    allp = [p for q in parts for p in q]
    j["materials"] = [m for m in materials() if m["name"] in ("base", "eye")]
    j["materials"][0] = {"name": "base", "pbrMetallicRoughness": {"metallicFactor": 0, "roughnessFactor": .82, "baseColorTexture": {"index": 0}}, "normalTexture": {"index": 1, "scale": .10}}
    j["images"] = [{"uri": "../fabric/leather_grain.png"}, {"uri": "../fabric/leather_normal.png"}]
    j["samplers"] = [{"magFilter": 9729, "minFilter": 9987, "wrapS": 10497, "wrapT": 10497}]
    j["textures"] = [{"source": i, "sampler": 0} for i in range(2)]
    n = 0
    for q, nm in zip(parts, names):
        s = surfaces(q, (1, 1, 1), skinned=False, dirt=False, index=["base", "eye"])
        n += sum(len(x["idx"]) for x in s)
        j["meshes"].append({"name": nm, "primitives": [glb.primitive(w, x, False) for x in s]})
        j["nodes"].append({"name": nm, "mesh": len(j["meshes"]) - 1})
    w.save(f"{OUT}/{name}.glb")
    print(name, n)


if __name__ == "__main__":
    for name in sys.argv[1:] or ("pig", "chicken"):
        parts = {"pig": pig, "chicken": chicken}[name]()
        write(name, parts, ["Body", "Head"] + [f"Leg{i}" for i in range(len(parts) - 2)])
