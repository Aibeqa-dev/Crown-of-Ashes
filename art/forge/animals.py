"""Builds pig, chicken, wolf, deer and bear in art/ash/animals: smooth sculpted parts that match the joints
of scripts/world_models_3d.gd (Body, Head and Leg0..n, all in model space)."""
import os, sys
import bpy
import numpy as np
from scipy.spatial import cKDTree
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


def coat(p, n, length, width, flow, paint, seed=0, lift=.22, where=None, vary=.13, relief=1.0):
    """Locks of fur on a sculpted part: small ridged wedges that lie along the flow and cover each other.
    length, width: numbers or functions of the position. flow: function of position and normal.
    relief: thickness of a lock, 1 is shaggy."""
    r = RNG(seed)
    q = p.pos[p.f]
    nn = np.cross(q[:, 1] - q[:, 0], q[:, 2] - q[:, 0])
    area = np.linalg.norm(nn, axis=1)
    if where is not None:
        area = area * np.clip(where(q.mean(1)), 0, 1)
    # Even spacing: take far too many points and keep those that are not too close to each other.
    pick = r.choice(len(area), n * 6, p=area / area.sum())
    a, b = r.uniform(size=(2, n * 6))
    a, b = np.where(a + b > 1, 1 - a, a), np.where(a + b > 1, 1 - b, b)
    at = q[pick, 0] + (q[pick, 1] - q[pick, 0]) * a[:, None] + (q[pick, 2] - q[pick, 0]) * b[:, None]
    gap, near, keep = np.sqrt(area.sum() / 2 / n) * .72, cKDTree(at), np.ones(len(at), bool)
    for i in range(len(at)):
        if keep[i]:
            j = np.array(near.query_ball_point(at[i], gap))
            keep[j[j > i]] = False
    at, up = at[keep], unit(nn[pick[keep]])
    n = len(at)
    d = flow(at, up) + r.normal(size=(n, 3)) * .16
    d = unit(d - up * (d * up).sum(1)[:, None])
    side = np.cross(d, up)
    L = (length(at) if callable(length) else np.full(n, length)) * r.uniform(.75, 1.25, n)
    w = (width(at) if callable(width) else np.full(n, width)) * r.uniform(.8, 1.2, n)
    L, w = L[:, None], w[:, None]
    pos = np.stack([at - side * w - up * w * .30, at + side * w - up * w * .30, at + up * w * .30 * relief - d * L * .12,
        at + d * L * .55 + side * w * .72 + up * L * lift * .45, at + d * L * .55 - side * w * .72 + up * L * lift * .45,
        at + d * L * .50 + up * (L * lift * .5 + w * .40 * relief), at + d * L + up * L * lift * .55], 1)
    tri = np.array([[1, 3, 5], [1, 5, 2], [0, 2, 5], [0, 5, 4], [3, 6, 5], [4, 5, 6]])
    f = (np.arange(n)[:, None, None] * 7 + tri).reshape(-1, 3)
    c = np.clip(paint(at, up), 0, 1) * r.uniform(1 - vary, 1 + vary, (n, 1))
    out = Part(pos.reshape(-1, 3), f, W0, p.mat, np.clip(c[:, None] * (1 + relief * np.array([-.20, -.20, -.10, 0, 0, .05, .14]))[:, None], 0, 1).reshape(-1, 3))
    out.tile, out.fur = p.tile, True
    return out


def ear(root, tip, front, w, hide, inside, bend=.18, thick=.007):
    """Cupped ear: a leaf from root to tip, open towards front."""
    root, tip = np.asarray(root, float), np.asarray(tip, float)
    along = tip - root
    side = unit(np.cross(along, front))
    out = unit(np.cross(side, along))
    m, n = 9, 9
    P = np.zeros((m, n, 3))
    for i in range(m):
        t = i / (m - 1)
        half = w * (np.interp(t, [0, .3, .7, 1], [.78, 1, .62, .03]))
        for k in range(n):
            u = k / (n - 1) * 2 - 1
            P[i, k] = root + along * t + side * u * half + out * (u * u * half * .75 - np.sin(t * np.pi) * bend * w)
    from wear import grid
    e = grid(P, W0, "base", hide)
    nn = e.normals()
    front_faces = (nn @ out).mean() > 0
    back = e.copy()
    e.pos, back.pos = e.pos + nn * thick * .5, back.pos - nn * thick * .5
    back.f = back.f[:, ::-1]
    for q, inner in ((e, front_faces), (back, not front_faces)):
        q.paint(inside if inner else hide)
        if inner:
            edge = np.abs(np.tile(np.linspace(-1, 1, n), m))
            q.paint(hide * 1.1, smooth(.62, .95, edge))
        q.tile = .5
    return [e, back]


def wolf():
    grey, dark, light, tan = rgb("85807a"), rgb("37342f"), rgb("cfc6b8"), rgb("9a8163")
    black = rgb("191614")
    def pelt(P, n):
        x, y, z = P.T
        wave = .022 * np.sin(z * 17 + 1) + .016 * np.sin(z * 31 + x * 20)
        c = np.tile(grey, (len(P), 1))
        c = blend(c, tan, smooth(.60, .72, y) * smooth(.80, .70, y) * .55)
        c = blend(c, light, smooth(.60, .47, y + wave))
        c = blend(c, dark, smooth(.665, .755, y + wave - .10 * smooth(.25, .45, z)) * smooth(.44, .34, z) * .95)
        return blend(c, light, smooth(.33, .45, z) * smooth(.80, .72, y) * .75)
    def trunk(P):
        f = ell(P, (0, .615, .17), (.150, .205, .27))
        f = join(f, ell(P, (0, .650, -.12), (.128, .150, .34)), .10)
        f = join(f, ell(P, (0, .650, -.38), (.128, .150, .19)), .09)
        f = join(f, cone(P, (0, .670, .25), (0, .800, .44), .160, .112), .09)
        for s in (-1, 1):
            f = join(f, ell(P, (s * .100, .60, .235), (.066, .170, .115)), .05)
            f = join(f, ell(P, (s * .106, .545, -.390), (.084, .175, .140)), .05)
            f = join(f, cone(P, (s * .118, .50, .245), (s * .118, .40, .245), .066, .050), .04)
        return f
    hull = sculpt(trunk, (-.30, .30, -.66), (.30, 1.00, .62), .0165, 1800, pelt)
    def back(P, n):
        d = np.tile((0., -.34, -1.), (len(P), 1))
        d[:, 1] -= .8 * smooth(.70, .50, P[:, 1])
        throat = (smooth(.34, .44, P[:, 2]) * smooth(.0, .4, n[:, 2]))[:, None]
        return d * (1 - throat) + np.array([0, -1.6, .25]) * throat
    long = lambda P: .075 + .045 * smooth(.05, .30, P[:, 2]) - .035 * smooth(.38, .48, P[:, 2]) + .030 * smooth(.70, .80, P[:, 1]) + .020 * smooth(.52, .44, P[:, 1])
    body = [hull, coat(hull, 1700, long, lambda P: .0115 + .004 * smooth(.05, .36, P[:, 2]), back, pelt, 3, .15, lambda P: np.maximum(smooth(.445, .385, P[:, 2]), smooth(.84, .79, P[:, 1]) * smooth(.550, .515, P[:, 2])), .10, .55)]
    # Tail: a full brush that hangs behind the hocks
    path = np.array([(0, .705, -.52), (0, .690, -.60), (0, .610, -.68), (0, .500, -.725), (0, .390, -.750), (0, .300, -.785)])
    def brush(P, n):
        c = blend(np.tile(grey, (len(P), 1)), light, smooth(.2, .8, n[:, 2]) * smooth(.66, .58, P[:, 1]) * .5)
        c = blend(c, dark, smooth(.62, .69, P[:, 1]) * .6)
        c = blend(c, dark, smooth(.1, .8, -n[:, 2]) * .75)
        return blend(c, black, smooth(.40, .33, P[:, 1]))
    rad = [.040, .050, .064, .070, .052, .012]
    def rope(P):
        f = cone(P, path[0], path[1], rad[0], rad[1])
        for i in range(1, 5):
            f = join(f, cone(P, path[i], path[i + 1], rad[i], rad[i + 1]), .02)
        return f
    tail = sculpt(rope, (-.13, .24, -.92), (.13, .80, -.42), .0125, 420, brush)
    body += [tail, coat(tail, 400, .085, .012, lambda P, n: np.stack([P[:, 0] * 0, -np.ones(len(P)), -.55 + .9 * smooth(.70, .45, P[:, 1])], 1), brush, 5, .22, None, .10, .55)]

    def skull(P):
        f = ell(P, (0, .905, .555), (.092, .082, .115))
        f = join(f, cone(P, (0, .790, .38), (0, .885, .535), .124, .094), .05)
        f = join(f, cone(P, (0, .886, .620), (0, .864, .795), .064, .043), .035)
        f = join(f, cone(P, (0, .842, .600), (0, .832, .770), .047, .031), .014)         # jaw
        f = join(f, ell(P, (0, .868, .808), (.036, .031, .026)), .012)
        for s in (-1, 1):
            f = join(f, ell(P, (s * .066, .868, .560), (.046, .062, .075)), .04)         # cheeks
            f = join(f, ell(P, (s * .043, .943, .645), (.029, .013, .040)), .018)         # brow
            f = cut(f, ell(P, (s * .068, .9205, .664), (.021, .0125, .024)), .014)
            f = cut(f, cone(P, (s * .012, .8475, .840), (s * .078, .853, .655), .0035, .0045), .006)     # mouth
        return f
    def face(P, n):
        x, y, z = np.abs(P[:, 0]), P[:, 1], P[:, 2]
        c = np.tile(grey, (len(P), 1))
        c = blend(c, dark, smooth(.90, .965, y) * smooth(.72, .60, z) * .80)
        c = blend(c, tan, smooth(.66, .74, z) * smooth(.872, .892, y) * .75)              # bridge of the nose
        c = blend(c, light, smooth(.888, .866, y + .20 * np.clip(z - .66, 0, 1)) * smooth(.40, .50, z))
        c = blend(c, light, smooth(.030, .014, np.hypot(x - .034, (y - .957) * 1.4) + .4 * np.abs(z - .640)) * .7)
        c = blend(c, dark, smooth(.42, .36, z) * smooth(.80, .86, y) * .6)
        # Dark rim that slants from the eye
        d = np.linalg.norm((P * (0, 1, 1) + x[:, None] * (1, 0, 0) - (.056, .922, .660)) * (1, 1.3, .8), axis=1)
        c = blend(c, black, smooth(.031, .018, d) * .9)
        lip = np.abs(y - (.8475 + .04 * np.clip(.84 - z, 0, .2)))
        return blend(c, black, smooth(.0075, .003, lip) * smooth(.655, .69, z) * .85)
    skin = sculpt(skull, (-.20, .62, .24), (.20, 1.05, .88), .0092, 2600, face)
    head = [skin]
    def ruff(P, n):
        d = np.stack([np.sign(P[:, 0]) * .30, np.full(len(P), -.42), np.full(len(P), -1.)], 1)
        d[:, 1] -= .7 * smooth(.86, .78, P[:, 1])
        return d
    head.append(coat(skin, 720, lambda P: .034 + .070 * smooth(.60, .46, P[:, 2]), lambda P: .0068 + .006 * smooth(.60, .48, P[:, 2]), ruff, face, 7, .15,
        lambda P: smooth(.635, .575, P[:, 2]) * (1 - smooth(.045, .025, np.hypot(np.abs(P[:, 0]) - .058, P[:, 2] - .545)) * (P[:, 1] > .93)), .09, .55))
    def clear(P):                      # keeps the eyes, the lips and the nose free of fur
        x, y, z = np.abs(P[:, 0]), P[:, 1], P[:, 2]
        eye = np.linalg.norm(np.stack([x, y, z], 1) - (.058, .920, .660), axis=1)
        return smooth(.60, .64, z) * smooth(.785, .745, z) * smooth(.026, .034, eye) * smooth(.008, .016, np.abs(y - .850))
    head.append(coat(skin, 420, lambda P: .030 - .012 * smooth(.62, .76, P[:, 2]), .0050, lambda P, n: np.stack([np.sign(P[:, 0]) * .25, np.full(len(P), -.12), np.full(len(P), -1.)], 1),
        face, 9, .07, clear, .06, .35))
    head.append(ball((0, .876, .831), (.0235, .0180, .0150), W0, "eye", rgb("15110f"), 12, 8))
    for s in (-1, 1):
        eye = np.array([s * .0500, .9190, .6530])
        head.append(ball(eye, (.0135,) * 3, W0, "eye", rgb("c98f2e"), 14, 10))
        head.append(ball(eye + (s * .0068, -.0008, .0072), (.0052,) * 3, W0, "eye", rgb("0c0908"), 8, 6))
        # Lids: the upper one drops towards the nose, which gives the stare of a hunter.
        def height(P, eye=eye, s=s):
            q = P - eye
            return q[:, 1] + .42 * (q @ np.array([-s * .65, 0, .76]))
        head.append(ball(eye, (.0157,) * 3, W0, "base", dark * .75, 18, 14).clip(lambda P: height(P) - .0056))
        head.append(ball(eye, (.0152,) * 3, W0, "base", black, 18, 14).clip(lambda P: -height(P) - .0075))
        head += ear((s * .058, .945, .545), (s * .086, 1.050, .532), (s * .45, .05, 1), .049, blend(grey[None], dark, np.array([.45]))[0], light * .80)
    legs, shins = [], []
    for x, z in ((-.118, .245), (.118, .245), (-.118, -.395), (.118, -.395)):
        hind = z < 0
        foot = z - .030 if hind else z + .005
        # Both parts end in a ball around the knee, so the joint stays closed when it bends.
        def thigh(P, x=x, z=z, hind=hind):
            return cone(P, (x, .50, z), (x, .355, z + .052), .060, .047) if hind else cone(P, (x, .50, z), (x, .290, z - .015), .056, .034)
        def leg(P, x=x, z=z, hind=hind, foot=foot):
            if hind:
                f = cone(P, (x, .355, z + .052), (x, .215, z - .062), .046, .027)
                f = join(f, cone(P, (x, .220, z - .066), (x, .060, foot - .010), .027, .024), .015)
            else:
                f = cone(P, (x, .290, z - .015), (x, .075, foot - .008), .0335, .025)
            f = join(f, ell(P, (x, .036, foot + .014), (.040, .034, .050)), .02)
            for k, u in enumerate((-1.5, -.5, .5, 1.5)):
                f = join(f, ell(P, (x + u * .0185, .022, foot + .052 - .010 * (abs(u) > 1)), (.0125, .021, .026)), .005)
            return cut(f, P[..., 1] - .001, .004)
        def sock(P, n, hind=hind):
            c = blend(np.tile(light, (len(P), 1)), tan, smooth(.10, .34, P[:, 1]) * .55)
            c = blend(c, grey, smooth(.34, .50, P[:, 1]) * .7)
            return c * (.92 + .08 * np.sin(P[:, 1:2] * 70))
        upper = sculpt(thigh, (x - .11, .22, z - .14), (x + .11, .60, z + .15), .0100, 300, sock)
        shank = sculpt(leg, (x - .11, -.02, z - .14), (x + .11, .44, z + .15), .0082, 800, sock)
        claws = [ball((x + u * .0185, .013, foot + .078 - .010 * (abs(u) > 1)), (.0045, .0055, .011), W0, "base", black, 6, 5) for u in (-1.5, -.5, .5, 1.5)]
        fluff = coat(upper, 70, lambda P: .030 + .040 * smooth(.25, .45, P[:, 1]), .010, lambda P, n: np.tile((0., -1., -.35), (len(P), 1)), sock, 11 + len(legs), .10,
            lambda P: smooth(.24, .38, P[:, 1]), .06, .5)
        legs.append([upper, fluff])
        shins.append([shank, *claws])
    return [body, head, *legs, *shins]


def deer():
    red, dark, cream, mane = rgb("8a5b3a"), rgb("4b3425"), rgb("d8c09a"), rgb("4a3326")
    black, bone, pale = rgb("1b1512"), rgb("7d6547"), rgb("d9c8a4")
    def hide(P, n):
        x, y, z = P.T
        wave = .02 * np.sin(z * 11) + .012 * np.sin(z * 23 + 2)
        c = np.tile(red, (len(P), 1))
        c = blend(c, dark, smooth(1.09, 1.19, y) * smooth(.40, .20, z) * .60)
        c = blend(c, cream, smooth(.80, .70, y + wave) * smooth(-.35, -.75, n[:, 1]) * .8)
        c = blend(c, mane, smooth(.22, .48, z + .25 * (y - .95)) * .8)
        rump = np.linalg.norm((P - (0, 1.02, -.74)) * (1, .85, 1), axis=1)
        return blend(c, cream, smooth(.205, .165, rump + .3 * wave))
    def trunk(P):
        f = ell(P, (0, .925, .20), (.182, .250, .33))
        f = join(f, ell(P, (0, .955, -.15), (.185, .212, .42)), .12)
        f = join(f, ell(P, (0, .975, -.45), (.172, .210, .25)), .11)
        f = join(f, cone(P, (0, .960, .32), (0, 1.150, .48), .185, .130), .10)
        for s in (-1, 1):
            f = join(f, ell(P, (s * .115, .90, .275), (.085, .215, .150)), .06)
            f = join(f, ell(P, (s * .122, .870, -.465), (.108, .235, .185)), .06)
            f = join(f, cone(P, (s * .135, .78, .285), (s * .135, .66, .285), .078, .055), .05)
            f = join(f, cone(P, (s * .135, .80, -.450), (s * .135, .67, -.410), .095, .066), .05)
        return f
    hull = sculpt(trunk, (-.36, .54, -.84), (.36, 1.36, .70), .021, 2800, hide)
    def lie(P, n):
        d = np.tile((0., -.30, -1.), (len(P), 1))
        d[:, 1] -= 1.1 * smooth(.28, .50, P[:, 2])
        return d
    front = lambda P: smooth(.30, .50, P[:, 2] + .35 * (P[:, 1] - .95))
    body = [hull, coat(hull, 520, lambda P: .060 + .050 * front(P), lambda P: .0150 + .003 * front(P), lie, hide, 21, .08, front, .06, .5)]
    def flag(P, n):
        return blend(np.tile(cream, (len(P), 1)), red, smooth(.1, .5, -n[:, 2] + n[:, 1] * .4) * .85)
    scut = sculpt(lambda P: join(cone(P, (0, 1.075, -.665), (0, 1.02, -.735), .034, .036), cone(P, (0, 1.02, -.735), (0, .905, -.755), .036, .014), .02),
        (-.08, .86, -.84), (.08, 1.14, -.60), .011, 260, flag)
    body += [scut, coat(scut, 60, .055, .012, lambda P, n: np.tile((0., -1., -.15), (len(P), 1)), flag, 23, .15)]

    def skull(P):
        f = cone(P, (0, 1.10, .425), (0, 1.455, .640), .148, .078)
        f = join(f, cone(P, (0, 1.04, .435), (0, 1.34, .640), .115, .060), .05)
        f = join(f, ell(P, (0, 1.515, .705), (.072, .078, .115)), .05)
        f = join(f, cone(P, (0, 1.510, .770), (0, 1.425, .960), .060, .036), .04)
        f = join(f, cone(P, (0, 1.455, .735), (0, 1.398, .925), .040, .022), .018)
        f = join(f, ell(P, (0, 1.420, .972), (.036, .031, .026)), .012)
        for s in (-1, 1):
            f = join(f, ell(P, (s * .050, 1.556, .765), (.024, .015, .036)), .02)
            f = cut(f, ell(P, (s * .076, 1.528, .782), (.022, .019, .025)), .012)
            f = join(f, cone(P, (s * .036, 1.575, .690), (s * .046, 1.612, .680), .026, .023), .015)      # pedicles
            f = cut(f, cone(P, (s * .010, 1.397, .985), (s * .055, 1.440, .850), .003, .004), .006)
        return f
    def face(P, n):
        x, y, z = np.abs(P[:, 0]), P[:, 1], P[:, 2]
        c = blend(np.tile(red, (len(P), 1)), mane, smooth(1.46, 1.32, y) * .85)
        c = blend(c, dark, smooth(.040, .015, x) * smooth(.74, .82, z) * smooth(1.44, 1.50, y + .4 * (z - .80)) * .55)
        c = blend(c, cream, smooth(.030, .010, y - (1.445 - .55 * (z - .85))) * smooth(.70, .76, z) * .85)
        d = np.linalg.norm(P * (0, 1, 1) + x[:, None] * (1, 0, 0) - (.070, 1.528, .782), axis=1)
        c = blend(c, cream, smooth(.050, .036, d) * .6)
        c = blend(c, black, smooth(.031, .022, d) * .85)
        c = blend(c, cream, smooth(.925, .940, z) * smooth(.962, .945, z) * .7)
        return blend(c, black, smooth(.950, .966, z) * smooth(1.400, 1.412, y))
    skin = sculpt(skull, (-.21, .90, .26), (.21, 1.66, 1.03), .0115, 2800, face)
    head = [skin, coat(skin, 520, lambda P: .055 + .055 * smooth(1.40, 1.15, P[:, 1]), lambda P: .011 + .006 * smooth(1.40, 1.15, P[:, 1]),
        lambda P, n: np.tile((0., -1., -.42), (len(P), 1)), face, 25, .16, lambda P: smooth(1.49, 1.38, P[:, 1] + 1.6 * np.clip(P[:, 2] - .66, 0, 1)), .10, .6)]
    r = RNG(8)
    def branch(points, radii, sides=8):
        P = np.array(points, float)
        # Smooth the path through its points
        t = np.linspace(0, len(P) - 1, (len(P) - 1) * 3 + 1)
        i = np.clip(t.astype(int), 0, len(P) - 2)
        u = (t - i)[:, None]
        g = np.gradient(P, axis=0)
        Q = (2 * u ** 3 - 3 * u ** 2 + 1) * P[i] + (u ** 3 - 2 * u ** 2 + u) * g[i] + (3 * u ** 2 - 2 * u ** 3) * P[i + 1] + (u ** 3 - u ** 2) * g[i + 1]
        rr = np.interp(t, np.arange(len(P)), radii)
        b = tube(Q, rr, W0, "base", bone, sides)
        k = np.repeat(np.clip((.0125 - rr) / .008, 0, 1), sides)
        b.col = blend(b.col, pale, k) * r.uniform(.86, 1.10, (len(b.pos), 1))
        b.tile = .25
        return b
    for s in (-1, 1):
        S = np.array([s, 1, 1])
        head.append(branch(S * [(.046, 1.600, .682), (.085, 1.690, .635), (.165, 1.810, .575), (.240, 1.940, .560), (.262, 2.060, .610), (.235, 2.165, .680)], [.0265, .0235, .0205, .0180, .0135, .0035]))
        head.append(ball(S * (.047, 1.608, .680), (.034, .013, .034), W0, "base", bone * .8, 10, 6))                   # burr
        head.append(branch(S * [(.062, 1.640, .665), (.085, 1.665, .765), (.090, 1.735, .845)], [.0155, .0125, .003], 7))
        head.append(branch(S * [(.112, 1.735, .610), (.150, 1.765, .705), (.155, 1.840, .775)], [.0145, .0115, .003], 7))
        head.append(branch(S * [(.205, 1.875, .562), (.262, 1.930, .640), (.285, 2.015, .705)], [.0140, .0110, .003], 7))
        head.append(branch(S * [(.255, 2.010, .585), (.320, 2.080, .560), (.350, 2.170, .580)], [.0130, .0100, .003], 7))
        head.append(branch(S * [(.258, 2.050, .605), (.262, 2.120, .540), (.250, 2.200, .510)], [.0120, .0095, .003], 7))
        head.append(ball((s * .0635, 1.528, .7800), (.0185,) * 3, W0, "eye", rgb("1a0f0a"), 12, 9))
        head += ear((s * .060, 1.560, .655), (s * .225, 1.640, .625), (s * .15, -.25, 1), .042, red * .9, cream * .85, .25)
    legs, shins = [], []
    for x, z in ((-.135, .285), (.135, .285), (-.135, -.470), (.135, -.470)):
        hind = z < 0
        foot = z - .040 if hind else z + .005
        def thigh(P, x=x, z=z, hind=hind):
            return cone(P, (x, .80, z + .02), (x, .615, z + .070), .090, .058) if hind else cone(P, (x, .78, z), (x, .455, z + .005), .078, .037)
        def leg(P, x=x, z=z, hind=hind, foot=foot):
            if hind:
                f = cone(P, (x, .615, z + .070), (x, .425, z - .070), .0575, .032)
                f = join(f, ell(P, (x, .430, z - .080), (.028, .045, .034)), .02)
                f = join(f, cone(P, (x, .420, z - .074), (x, .130, foot - .022), .027, .021), .02)
            else:
                f = ell(P, (x, .455, z + .005), (.0365, .046, .0375))
                f = join(f, cone(P, (x, .450, z + .004), (x, .130, foot - .012), .027, .021), .02)
            f = join(f, ell(P, (x, .122, foot - .018), (.027, .030, .030)), .015)
            f = join(f, cone(P, (x, .120, foot - .015), (x, .060, foot + .012), .023, .025), .012)
            for s in (-1, 1):
                f = join(f, cone(P, (x + s * .0165, .058, foot + .012), (x + s * .0175, .012, foot + .034), .0175, .0205), .004)
                f = join(f, ell(P, (x + s * .017, .102, foot - .046), (.009, .013, .010)), .005)
            return cut(f, P[..., 1] - .001, .004)
        def stocking(P, n, foot=foot):
            c = blend(np.tile(red, (len(P), 1)), dark, smooth(.52, .30, P[:, 1]) * .50)
            c = blend(c, cream, smooth(.03, .10, np.abs(P[:, 0]) * -1 + .135) * smooth(.45, .70, P[:, 1]) * .45)
            c = blend(c, black, smooth(.072, .060, P[:, 1]))
            return c * (.95 + .05 * np.sin(P[:, 1:2] * 55))
        legs.append([sculpt(thigh, (x - .13, .36, z - .16), (x + .13, .94, z + .18), .0110, 360, stocking)])
        shins.append([sculpt(leg, (x - .13, -.02, z - .16), (x + .13, .72, z + .18), .0088, 900, stocking)])
    return [body, head, *legs, *shins]


def bear():
    """A heavy brown bear: a hump over the shoulders, a broad head, flat paws with long claws."""
    brown, dark, tip, tan = rgb("493a2f"), rgb("2b221d"), rgb("6d5746"), rgb("8a745e")
    black, claw = rgb("17110e"), rgb("c0ab8b")
    def pelt(P, n):
        x, y, z = P.T
        wave = .030 * np.sin(z * 13 + 1) + .020 * np.sin(z * 27 + x * 16)
        c = np.tile(brown, (len(P), 1))
        c = blend(c, tip, smooth(.88, 1.10, y + wave) * .60)                               # sun-bleached back
        c = blend(c, dark, smooth(.62, .40, y + wave) * .75)
        return blend(c, tan, smooth(.13, .04, np.abs(z - .60 - .3 * (y - .8))) * smooth(.92, .70, y) * .35)   # pale collar
    def trunk(P):
        f = ell(P, (0, .735, .300), (.275, .335, .37))
        f = join(f, ell(P, (0, .700, -.10), (.300, .320, .46)), .12)
        f = join(f, ell(P, (0, .690, -.47), (.280, .310, .33)), .12)
        f = join(f, ell(P, (0, 1.030, .270), (.175, .160, .28)), .12)                      # hump
        f = join(f, cone(P, (0, .860, .42), (0, .900, .80), .245, .165), .10)
        for s in (-1, 1):
            f = join(f, ell(P, (s * .185, .700, .340), (.125, .260, .180)), .07)
            f = join(f, ell(P, (s * .190, .650, -.520), (.140, .270, .220)), .07)
            f = join(f, cone(P, (s * .200, .600, .360), (s * .205, .450, .360), .125, .100), .06)
        return f
    hull = sculpt(trunk, (-.48, .28, -.92), (.48, 1.26, 1.00), .024, 2200, pelt)
    def back(P, n):
        d = np.tile((0., -.42, -1.), (len(P), 1))
        d[:, 1] -= 1.1 * smooth(.85, .55, P[:, 1])
        throat = (smooth(.55, .72, P[:, 2]) * smooth(.0, .4, n[:, 2]))[:, None]
        return d * (1 - throat) + np.array([0, -1.5, .2]) * throat
    long = lambda P: .110 + .035 * smooth(.95, 1.10, P[:, 1]) + .045 * smooth(.62, .45, P[:, 1])
    body = [hull, coat(hull, 2100, long, .0185, back, pelt, 31, .16, lambda P: smooth(.90, .80, P[:, 2]), .13, .60)]
    stub = sculpt(lambda P: cone(P, (0, .82, -.76), (0, .74, -.87), .055, .035), (-.12, .64, -.98), (.12, .94, -.66), .014, 120, pelt)
    body += [stub, coat(stub, 60, .075, .016, lambda P, n: np.tile((0., -1., -.4), (len(P), 1)), pelt, 32, .2)]

    def skull(P):
        f = ell(P, (0, .950, .930), (.190, .168, .175))
        f = join(f, cone(P, (0, .895, .66), (0, .930, .88), .205, .160), .07)
        f = join(f, cone(P, (0, .900, 1.000), (0, .872, 1.190), .122, .086), .050)
        f = join(f, cone(P, (0, .832, .980), (0, .812, 1.160), .090, .060), .020)           # jaw
        f = join(f, ell(P, (0, .895, 1.240), (.060, .048, .034)), .020)
        for s in (-1, 1):
            f = join(f, ell(P, (s * .125, .880, .930), (.095, .110, .120)), .06)            # cheeks
            f = join(f, ell(P, (s * .072, 1.018, 1.040), (.046, .024, .048)), .030)          # brow
            f = cut(f, ell(P, (s * .092, .976, 1.078), (.024, .019, .026)), .016)
            f = cut(f, cone(P, (s * .014, .838, 1.262), (s * .085, .846, 1.045), .0045, .006), .008)
        return f
    def face(P, n):
        x, y, z = np.abs(P[:, 0]), P[:, 1], P[:, 2]
        c = blend(np.tile(brown, (len(P), 1)), dark, smooth(.88, .78, y) * smooth(1.02, .85, z) * .5)
        c = blend(c, tan, smooth(1.03, 1.13, z) * .85)                                      # muzzle
        c = blend(c, dark, smooth(.030, .012, x) * smooth(1.00, 1.08, z) * smooth(.90, .93, y) * .35)
        d = np.linalg.norm(np.stack([x, y, z], 1) - (.088, .976, 1.076), axis=1)
        c = blend(c, black, smooth(.040, .022, d) * .85)
        lip = np.abs(y - (.838 + .035 * np.clip(1.26 - z, 0, .25)))
        return blend(c, black, smooth(.010, .004, lip) * smooth(1.04, 1.08, z) * .85)
    skin = sculpt(skull, (-.32, .64, .46), (.32, 1.16, 1.32), .0135, 2600, face)
    head = [skin]
    def ruff(P, n):
        d = np.stack([np.sign(P[:, 0]) * .35, np.full(len(P), -.30), np.full(len(P), -1.)], 1)
        d[:, 1] -= .8 * smooth(.92, .82, P[:, 1])
        return d
    head.append(coat(skin, 800, lambda P: .050 + .055 * smooth(.98, .78, P[:, 2]), lambda P: .0105 + .006 * smooth(.98, .80, P[:, 2]), ruff, face, 33, .15,
        lambda P: smooth(1.020, .960, P[:, 2]), .11, .6))
    def clear(P):
        x, y, z = np.abs(P[:, 0]), P[:, 1], P[:, 2]
        eye = np.linalg.norm(np.stack([x, y, z], 1) - (.090, .976, 1.076), axis=1)
        return smooth(.95, 1.00, z) * smooth(1.195, 1.140, z) * smooth(.034, .046, eye) * smooth(.012, .022, np.abs(y - .842))
    head.append(coat(skin, 420, .032, .0075, lambda P, n: np.stack([np.sign(P[:, 0]) * .25, np.full(len(P), -.12), np.full(len(P), -1.)], 1),
        face, 34, .07, clear, .07, .4))
    head.append(ball((0, .908, 1.268), (.042, .032, .022), W0, "eye", rgb("15110f"), 12, 8))
    for s in (-1, 1):
        eye = np.array([s * .0810, .9770, 1.0620])
        head.append(ball(eye, (.0205,) * 3, W0, "eye", rgb("4a270f"), 14, 10))
        head.append(ball(eye + (s * .0090, .0010, .0125), (.0090,) * 3, W0, "eye", rgb("0c0908"), 8, 6))
        def height(P, eye=eye, s=s):
            q = P - eye
            return q[:, 1] + .40 * (q @ np.array([-s * .65, 0, .76]))
        head.append(ball(eye, (.0232,) * 3, W0, "base", dark * .8, 18, 14).clip(lambda P: height(P) - .0100))
        head += ear((s * .125, 1.060, .880), (s * .172, 1.150, .865), (s * .35, .05, 1), .070, brown * .85, tan * .75, .20, .016)
        root = ball((s * .146, 1.092, .872), (.060, .060, .026), W0, "base", brown * .85, 12, 8)
        root.tile = .5
        head += [root, coat(root, 60, .040, .010, lambda P, n, s=s: np.tile((s * .4, 1., -.3), (len(P), 1)), lambda P, n: np.tile(brown * .95, (len(P), 1)), 35, .15)]
    legs, shins = [], []
    for x, z in ((-.205, .360), (.205, .360), (-.205, -.520), (.205, -.520)):
        hind = z < 0
        foot = z - .015 if hind else z + .015
        def thigh(P, x=x, z=z, hind=hind):
            return cone(P, (x, .56, z), (x, .325, z + .045), .150, .098) if hind else cone(P, (x, .58, z), (x, .310, z - .005), .125, .088)
        def leg(P, x=x, z=z, hind=hind, foot=foot):
            if hind:
                f = cone(P, (x, .325, z + .045), (x, .100, foot - .045), .097, .070)
            else:
                f = cone(P, (x, .310, z - .005), (x, .090, foot - .010), .087, .072)
            f = join(f, ell(P, (x, .050, foot + (.020 if hind else .030)), (.088, .055, .125 if hind else .105)), .035)
            for u in (-2, -1, 0, 1, 2):
                f = join(f, ell(P, (x + u * .034, .034, foot + .125 - .012 * abs(u)), (.021, .032, .034)), .010)
            return cut(f, P[..., 1] - .001, .005)
        def sock(P, n):
            c = blend(np.tile(dark, (len(P), 1)), brown, smooth(.22, .50, P[:, 1]) * .8)
            return c * (.93 + .07 * np.sin(P[:, 1:2] * 60))
        upper = sculpt(thigh, (x - .20, .17, z - .22), (x + .20, .76, z + .22), .0150, 320, sock)
        shank = sculpt(leg, (x - .20, -.02, z - .22), (x + .20, .47, z + .24), .0120, 900, sock)
        claws = [tube([(x + u * .034, .040, foot + .145 - .012 * abs(u)), (x + u * .035, .034, foot + .175 - .012 * abs(u)), (x + u * .036, .010, foot + .200 - .012 * abs(u))],
            [.0085, .0070, .0015], W0, "base", claw, 6) for u in (-2, -1, 0, 1, 2)]
        down = lambda P, n: np.tile((0., -1., -.35), (len(P), 1))
        legs.append([upper, coat(upper, 170, .085, .0170, down, sock, 41 + len(legs), .12, None, .10, .55)])
        shins.append([shank, coat(shank, 150, .055, .0140, down, sock, 51 + len(shins), .10, lambda P: smooth(.10, .16, P[:, 1]), .08, .5), *claws])
    return [body, head, *legs, *shins]


def fur_heap():
    """What the bear sleeps on: a nest of dry grass, and the pelts that lie on it as a node of their own."""
    straw, r = rgb("a08a58"), RNG(61)
    def bed(P):
        f = ell(P, (0, .02, 0), (.46, .075, .40))
        return cut(f, ell(P, (0, .13, 0), (.30, .08, .26)), .05)
    nest = sculpt(bed, (-.54, -.03, -.48), (.54, .14, .48), .022, 420, lambda P, n: np.tile(straw * .6, (len(P), 1)))
    def around(P, n):
        return np.stack([-P[:, 2], np.full(len(P), .10), P[:, 0]], 1) * r.choice([-1, 1], (len(P), 1))
    grass = coat(nest, 620, .17, .0075, around, lambda P, n: np.tile(straw, (len(P), 1)) * r.uniform(.6, 1.2, (len(P), 1)), 62, .25, lambda P: smooth(-.01, .02, P[:, 1]), .2, .6)
    furs = []
    for i, (at, size, turn, col) in enumerate((((-.04, .085, .02), (.34, .062, .25), .35, "6b472c"), ((.07, .165, -.02), (.29, .055, .22), -.5, "8a6038"),
            ((-.05, .235, .03), (.24, .052, .19), .9, "4d3320"))):
        R, c = rot((0, 1, 0), turn), rgb(col)
        def fold(P, at=at, size=size, R=R):
            q = (P - at) @ R
            f = ell(q, (0, 0, 0), size)
            f = join(f, ell(q, (0, .018, size[2] * .55), (size[0] * .96, size[1] * .62, size[2] * .40)), .03)      # rolled edge
            return f + .008 * np.sin(q[..., 0] * 23 + i) * np.sin(q[..., 2] * 17)
        paint = lambda P, n, c=c: np.tile(c, (len(P), 1)) * (1 + .18 * np.sin(P[:, :1] * 19 + i))
        skin = sculpt(fold, (-.50, -.05, -.42), (.50, .36, .42), .017, 520, paint)
        along = R @ np.array([1., 0, 0])
        furs += [skin, coat(skin, 460, .085, .0140, lambda P, n, along=along: np.tile(along, (len(P), 1)) + n * (0, .1, 0) + (0, -.35, 0), paint, 63 + i, .16, None, .12, .6)]
    return [[nest, grass], furs]


def write(name, parts, names, out=OUT):
    os.makedirs(out, exist_ok=True)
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
    w.save(f"{out}/{name}.glb")
    print(name, n)


if __name__ == "__main__":
    for name in sys.argv[1:] or ("pig", "chicken", "wolf", "deer", "bear", "fur_heap"):
        if name == "fur_heap":
            write(name, fur_heap(), ["Nest", "Furs"], os.path.join(HERE, "../ash/places"))
            continue
        parts = {"pig": pig, "chicken": chicken, "wolf": wolf, "deer": deer, "bear": bear}[name]()
        names = [f"Leg{i}" for i in range(len(parts) - 2)] if name in ("pig", "chicken") else [f"{part}{i}" for part in ("Leg", "Shin") for i in range(4)]
        write(name, parts, ["Body", "Head"] + names)
