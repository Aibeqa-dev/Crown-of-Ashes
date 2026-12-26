"""The building kit: walls, frames, roofs and yard props. village.py assembles buildings from it.

Y is up, the front looks at +Z. A hero is 0.9 tall. Colours are linear.
"""
import json, os, zlib
import numpy as np
from scipy.spatial import ConvexHull
import buildings as B
import glb

B.TEX = ("timber", "stone", "masonry", "plaster", "thatch", "cloth", "metal")
B.NAMES = B.TEX + ("light", "tar")      # tar is plain and shiny, without textures
B.TILE.update(masonry=.80, thatch=.55, timber=.36, tar=.5)
B.ROUGH.update(masonry=.92, thatch=.97, tar=.16)
B.STEP.update(masonry=.13, stone=.5, timber=.34, plaster=.13)
B.mute = lambda c, mat, rng: c

DARK, OAK, PINE, GREY = (.050, .031, .019), (.105, .066, .038), (.215, .140, .078), (.150, .122, .092)
LIME, OCHRE, CLAY = (.62, .54, .40), (.55, .39, .20), (.50, .36, .24)
ROCK, PALE, IRON = (.225, .200, .160), (.37, .325, .245), (.045, .045, .05)
CRIMSON, LINEN = (.26, .022, .020), (.56, .48, .35)
GLOW = (1., .62, .26)
ROOFS = {
    "clay": [(.215, .082, .045), (.175, .066, .040), (.255, .118, .066), (.140, .060, .042)],
    "slate": [(.080, .092, .108), (.062, .072, .088), (.108, .116, .125), (.090, .088, .092)],
    "shake": [(.135, .105, .076), (.110, .085, .062), (.165, .135, .102), (.090, .070, .052)],
    "green": [(.070, .092, .062), (.055, .076, .056), (.092, .108, .076), (.075, .080, .064)],
}
MOSS = np.array((.075, .095, .028))
V = lambda *a: np.array(a, float)


class Side:
    """A wall plane: u runs right, v up, d outwards."""
    def __init__(self, face, hx, hz, cx=0, cz=0):
        at, right, out = {"f": ((0, 0, hz), (1, 0, 0), (0, 0, 1)), "b": ((0, 0, -hz), (-1, 0, 0), (0, 0, -1)),
                          "r": ((hx, 0, 0), (0, 0, -1), (1, 0, 0)), "l": ((-hx, 0, 0), (0, 0, 1), (-1, 0, 0))}[face]
        self.at, self.right, self.out = V(*at) + (cx, 0, cz), V(*right), V(*out)
        self.half = hx if face in "fb" else hz

    def __call__(self, u, v, d=0):
        return self.at + self.right * u + self.out * d + V(0, v, 0)


class Kit:
    def __init__(self, name):
        self.name, self.parts = name, []
        self.floor = 0      # nothing hangs below the ground, except in a pit
        self.rng = np.random.default_rng(zlib.crc32(name.encode()))
        self.turn, self.move = np.eye(3), np.zeros(3)

    # --- solids -----------------------------------------------------------
    def tint(self, c, amount=.12):
        r = self.rng
        return np.clip(np.array(c, float) * (1 + r.uniform(-amount, amount)) * (1 + r.uniform(-.03, .03, 3)), 0, 1)

    def solid(self, mat, points, col, amount=.12, vary=True):
        """Convex body around the points, with worn edges."""
        q = np.array(points, float) @ self.turn.T + self.move
        h = ConvexHull(q, qhull_options="QJ" if len(q) > 24 else "Qt")
        t = h.simplices.copy()
        n = np.cross(q[t[:, 1]] - q[t[:, 0]], q[t[:, 2]] - q[t[:, 0]])
        flip = (n * h.equations[:, :3]).sum(1) < 0
        t[flip] = t[flip][:, ::-1]
        c = self.tint(col, amount) if vary else np.array(col, float)
        r = B.refine(mat, q, t, np.repeat(c[None], len(t), 0), self.rng)
        if r:
            if mat in ("masonry", "plaster"):
                self.lay(r, mat)
            self.parts.append(r)
        return r

    def lay(self, r, mat):
        """Courses of a wall stay level."""
        p, n = r["pos"], np.cross(r["pos"][:, 1] - r["pos"][:, 0], r["pos"][:, 2] - r["pos"][:, 0])
        k = np.abs(n).argmax(1)[:, None]
        u = np.where(k == 0, p[..., 2], p[..., 0]) + np.where(k == 0, .37, 0)
        v = np.where(k == 1, p[..., 2], -p[..., 1])
        r["uv"] = np.stack([u, v], -1) / B.TILE[mat]

    def box(self, mat, at, size, col, yaw=0, tilt=0, roll=0, taper=0, **k):
        s = np.array(size, float) / 2
        q = np.array([(x, y, z) for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)], float)
        q[:, [0, 2]] *= 1 - taper * (q[:, 1:2] > 0)
        return self.solid(mat, spin(q * s, yaw, tilt, roll) + at, col, **k)

    def beam(self, a, b, w, h, col, mat="timber", up=(0, 1, 0), **k):
        a, b = np.array(a, float), np.array(b, float)
        d = B.unit(b - a)
        s = np.cross(d, up)
        s = B.unit(s) if np.linalg.norm(s) > .05 else np.cross(d, (0, 0, 1.))
        s = B.unit(s)
        n = np.cross(s, d)
        return self.solid(mat, [e + s * i * w / 2 + n * j * h / 2 for e in (a, b) for i in (-1, 1) for j in (-1, 1)], col, **k)

    def pole(self, a, b, r0, r1, col, mat="timber", n=7, **k):
        a, b = np.array(a, float), np.array(b, float)
        d = B.unit(b - a)
        s = B.unit(np.cross(d, (.31, .2, .93)))
        t = np.cross(d, s)
        g = np.arange(n) * 2 * np.pi / n + self.rng.uniform(0, 6)
        ring = np.cos(g)[:, None] * s + np.sin(g)[:, None] * t
        return self.solid(mat, np.concatenate([a + ring * r0, b + ring * r1]), col, **k)

    def rock(self, at, size, col=ROCK, mat="stone", n=11):
        p = B.unit(self.rng.normal(size=(n, 3))) * self.rng.uniform(.82, 1, (n, 1))
        p = np.concatenate([p, np.array([(x, y, z) for x in (-.62, .62) for y in (-.62, .62) for z in (-.62, .62)]) * self.rng.uniform(.85, 1.15, (8, 3))])
        p = spin(p * np.array(size) / 2, self.rng.uniform(-.25, .25)) + at
        p[:, 1] = np.maximum(p[:, 1], 0)
        return self.solid(mat, p, col, .22)

    def lathe(self, mat, at, rows, col, n=12):
        """Rows of (radius, height), bottom to top."""
        g = np.linspace(0, 2 * np.pi, n + 1)
        P = np.array([[(np.sin(a) * r, y, np.cos(a) * r) for a in g] for r, y in rows]) + at
        self.grid(mat, P, self.tint(col))

    def grid(self, mat, P, col, uv=None, both=False, keep=False):
        """Smooth sheet through an array of points. Rows go up, columns go right as seen from outside."""
        P = P @ self.turn.T + self.move
        n, m = P.shape[:2]
        C = np.broadcast_to(np.array(col, float), P.shape)
        if uv is None:
            along = np.r_[0, np.cumsum(np.linalg.norm(np.diff(P[n // 2], axis=0), axis=1))]
            up = np.r_[0, np.cumsum(np.linalg.norm(np.diff(P[:, m // 2], axis=0), axis=1))]
            uv = np.stack(np.broadcast_arrays(along[None], -up[:, None]), -1) / B.TILE[mat]
        a = np.arange(n * m).reshape(n, m)
        t = np.concatenate([np.stack([a[:-1, :-1], a[:-1, 1:], a[1:, 1:]], -1).reshape(-1, 3), np.stack([a[:-1, :-1], a[1:, 1:], a[1:, :-1]], -1).reshape(-1, 3)])
        p = P.reshape(-1, 3)
        f = np.cross(p[t[:, 1]] - p[t[:, 0]], p[t[:, 2]] - p[t[:, 0]])
        ok = np.linalg.norm(f, axis=1) > 1e-9
        t, f = t[ok], f[ok]
        N = np.zeros_like(p)
        for k in range(3):
            np.add.at(N, t[:, k], f)
        N = B.unit(N)
        part = {"mat": mat, "pos": p[t], "nrm": N[t], "uv": np.array(uv).reshape(-1, 2)[t], "col": C.reshape(-1, 3)[t].copy(), "keep": keep}
        self.parts.append(part)
        if both:
            self.parts.append({"mat": mat, "pos": p[t][:, ::-1].copy(), "nrm": -N[t][:, ::-1], "uv": part["uv"][:, ::-1].copy(), "col": part["col"][:, ::-1].copy()})

    # --- walls --------------------------------------------------------------
    def stone_base(self, hx, hz, h, cx=0, cz=0, col=PALE, big=True):
        self.box("masonry", (cx, h / 2, cz), (2 * hx, h, 2 * hz), col, vary=False)
        if not big:
            return
        for face in "fblr":
            s = Side(face, hx, hz, cx, cz)
            u = -s.half
            while u < s.half - .02:
                w = self.rng.uniform(.09, .17)
                k = self.rng.uniform(.45, .8) * h
                self.rock(s(min(u + w / 2, s.half - .03), k / 2, 0), (w, k, .055) if face in "fb" else (.055, k, w), col=(.27, .25, .215))
                u += w * self.rng.uniform(.95, 1.5)
        for x in (-1, 1):
            for z in (-1, 1):
                y = 0
                while y < h - .02:
                    k = min(self.rng.uniform(.06, .09), h - y)
                    self.box("stone", (cx + x * hx, y + k / 2, cz + z * hz), (.10, k * .96, .07) if self.rng.random() > .5 else (.07, k * .96, .10), (.27, .25, .215))
                    y += k

    def frame(self, s, y0, y1, posts, wood=DARK, rail=None, braces=(), w=.042, out=.014):
        """Posts, plates and braces on a plaster wall."""
        half = s.half
        flat = lambda a, b, k=w: self.beam(s(*a, 0), s(*b, 0), k, 2 * out, wood, up=s.out)
        flat((-half - out, y0 + w / 2), (half + out, y0 + w / 2), w * 1.15)
        flat((-half - out, y1 - w / 2), (half + out, y1 - w / 2), w * 1.15)
        for u in posts:
            j = self.rng.uniform(-.006, .006)
            flat((u + j, y0), (u - j, y1))
        if rail:
            flat((-half, rail), (half, rail + self.rng.uniform(-.006, .006)), w * .85)
        for a, b in braces:
            mid = ((a[0] + b[0]) / 2 + (b[1] - a[1]) * .07, (a[1] + b[1]) / 2 - abs(b[0] - a[0]) * .05)
            flat(a, mid, w * .85), flat(mid, b, w * .85)

    def walls(self, hx, hz, y0, y1, col=LIME, cx=0, cz=0, mat="plaster"):
        self.box(mat, (cx, (y0 + y1) / 2, cz), (2 * hx, y1 - y0, 2 * hz), col, vary=False)

    def window(self, s, u, v, w=.13, h=.16, wood=OAK, shutters=None, flowers=False, glow=GLOW):
        self.box_on(s, "light", (u, v, .006), (w, h, .012), glow)
        for x in (-1, 1):
            self.box_on(s, "timber", (u + x * (w / 2 + .010), v, .012), (.022, h + .03, .034), wood)
        self.box_on(s, "timber", (u, v + h / 2 + .013, .015), (w + .075, .028, .044), wood)
        self.box_on(s, "timber", (u, v - h / 2 - .011, .020), (w + .075, .022, .058), wood)
        if w > .1:
            self.box_on(s, "timber", (u, v, .014), (.012, h, .012), DARK)
        self.box_on(s, "timber", (u, v + h * .10, .014), (w, .012, .012), DARK)
        if shutters:
            for x in (-1, 1):
                k = w * .52
                a, b = s(u + x * (w / 2 + .020), 0, .022), s(u + x * (w / 2 + .020 + k * .93), 0, .022 + k * .30)
                for i in range(2):
                    p, q = a + (b - a) * (i * .5 + .02), a + (b - a) * (i * .5 + .48)
                    self.solid("timber", [e + V(0, v + y * h / 2, 0) + s.out * d for e in (p, q) for y in (-1, 1) for d in (0, .012)], shutters, .18)
                self.solid("timber", [e + V(0, v + y, 0) + s.out * d for e in (a, b) for y in (h * .25, h * .37) for d in (.010, .019)], np.array(shutters) * .7)
        if flowers:
            self.box_on(s, "timber", (u, v - h / 2 - .042, .042), (w + .03, .042, .05), OAK)
            for i in range(9):
                c = [(.05, .10, .025), (.07, .13, .03), (.42, .05, .05), (.50, .30, .06)][i % 4 if i > 3 else i % 2]
                p = s(u + self.rng.uniform(-.5, .5) * w, v - h / 2 - .010 + self.rng.uniform(-.01, .018), .042 + self.rng.uniform(-.015, .02))
                self.rock(p, (.034, .030, .034), c, "plaster", 7)

    def box_on(self, s, mat, at, size, col, **k):
        c = s(*at)
        return self.solid(mat, [c + s.right * x * size[0] / 2 + V(0, y * size[1] / 2, 0) + s.out * z * size[2] / 2
                                for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)], col, **k)

    def door(self, s, u, y0, w=.19, h=.40, wood=OAK, stone=False, step=True, paint=None):
        for i in range(4):
            k = w / 4
            self.box_on(s, "timber", (u - w / 2 + k * (i + .5), y0 + h / 2, .010), (k * .94, h, .024 + self.rng.uniform(0, .005)), paint or PINE, amount=.2)
        for v in (.2, .78):
            self.box_on(s, "metal", (u - .012, y0 + h * v, .025), (w * .86, .020, .010), IRON)
        self.box_on(s, "metal", (u + w * .33, y0 + h * .5, .028), (.020, .034, .016), (.10, .08, .045))
        if stone:
            for x in (-1, 1):
                y = y0
                while y < y0 + h - .02:
                    k = self.rng.uniform(.055, .085)
                    self.box_on(s, "stone", (u + x * (w / 2 + .026), y + k / 2, .014), (self.rng.uniform(.048, .070), k * .95, .052), (.29, .27, .235))
                    y += k
            for i in range(5):
                g = np.pi * (i + .5) / 5
                r = w / 2 + .034
                c = s(u - np.cos(g) * r, y0 + h + np.sin(g) * .055 + .01, .014)
                self.solid("stone", [c + s.right * x * .030 + V(0, y * .034, 0) + s.out * z * .028 for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)], (.31, .29, .25))
        else:
            for x in (-1, 1):
                self.box_on(s, "timber", (u + x * (w / 2 + .018), y0 + h / 2, .016), (.036, h + .02, .046), wood)
            self.box_on(s, "timber", (u, y0 + h + .02, .018), (w + .11, .042, .054), wood)
        if step and y0 > .03:
            n = 2 if y0 > .1 else 1
            for i in range(n):
                k = y0 * (n - i) / (n + 1) if n > 1 else y0 * .6
                self.box_on(s, "stone", (u, k / 2, .035 + i * .045), (w + .07 - i * .01, k, .07 + i * .04), (.29, .27, .235))

    def joists(self, s, y, reach, n, wood=OAK):
        """Ends of floor beams under an overhanging storey, with brackets in the corners."""
        for u in np.linspace(-s.half + .03, s.half - .03, n):
            self.box_on(s, "timber", (u, y, reach / 2), (.036, .038, reach + .02), wood)
        for u in (-s.half + .03, s.half - .03):
            self.beam(s(u, y - .10, .008), s(u, y - .01, reach), .032, .032, wood)

    # --- roofs --------------------------------------------------------------
    def roof(self, L, S, eave, ridge, skin="clay", axis="z", at=(0, 0), wall=.09, flare=.20, sag=.030, prow=.035, clip=0, wood=OAK, gable=LIME, ends=(1, 1),
             moss=.25, attic=True, thick=.03, tails=True, gable_mat="plaster", window=True, tile=(.066, .058), body=None, mid=0):
        """Gabled roof. L and S are half length and half span with overhangs, wall is the overhang depth.
        body is the half width of the wall below the gable, mid its offset from the ridge."""
        keep = self.turn, self.move
        if axis == "x":
            self.turn = V((0, 0, 1), (0, 1, 0), (-1, 0, 0))
        self.move = self.move + (at[0], 0, at[1])
        rise = ridge - eave
        if skin == "thatch":
            S, L, ridge, rise = S - .055, L - .015, ridge - .05, rise - .05   # straw is thick
        wave = self.rng.uniform(0, 6, 3)

        def P(side, x, t, up=0):
            """x along the ridge -1..1, t from eave 0 to ridge 1, up off the surface."""
            x, t = np.asarray(x, float), np.asarray(t, float)
            y = eave + rise * np.sign(t) * np.abs(t) ** (1 + flare) - sag * (1 - x ** 2) * (.25 + .75 * t) + .006 * np.sin(x * 5 + wave[0]) * (1 - t)
            slope = np.arctan2(rise, S)
            out = S * (1 - t) + np.sin(slope) * up
            return np.stack(np.broadcast_arrays(side * out, y + np.cos(slope) * up, x * (L - prow * (1 - t))), -1)
        self.P = P
        width = lambda y: S * (1 - np.clip((y - eave) / rise, 0, 1) ** (1 / (1 + flare)))
        n = max(6, int(L * 2 / .12))
        slope_len = float(np.hypot(S, rise))
        xs, ts = np.linspace(-1, 1, n), np.linspace(0, 1, 8)
        for side in (-1, 1):
            X, T = np.meshgrid(xs * -side, ts)
            if skin != "thatch":
                self.grid("timber", P(side, X, T, -.004), np.array(DARK) * .8, keep=True)
            self.grid("timber", P(side, X[:, ::-1], T, -thick), np.array(wood) * .8)
            if skin == "thatch":
                self.thatch(P, side, L, slope_len, xs, moss)
            else:
                self.tiles(P, side, L, slope_len, ROOFS[skin], tile if skin != "shake" else (.060, .085), skin, moss)
            if tails:
                for x in np.linspace(-.93, .93, max(4, int(L * 2 / .13))):
                    a, b = P(side, x, .015, -thick - .012), P(side, x, .16, -thick - .012)
                    self.beam(a, b, .024, .026, wood)
        # Ridge
        if skin == "thatch":
            self.thatch_ridge(P, L, slope_len, wood)
        else:
            m = max(4, int(2 * L / .085))
            for i in range(m):
                a, b = -1 + 2 * i / m, -1 + 2 * (i + 1.12) / m
                pa, pb = P(1, a, 1, .012), P(1, min(b, 1.0), 1, .020)
                pa[0] = pb[0] = 0
                r = .030
                g = np.linspace(0, np.pi, 5)
                pts = [e + V(np.cos(q) * r, np.sin(q) * r * .85 - .012, 0) for e in (pa, pb) for q in g]
                self.solid("stone" if skin != "shake" else "timber", pts, ROOFS[skin][i % 4], .15)
        # Barge boards and gables
        for e, z in enumerate((1, -1)):
            for side in (-1, 1):
                t = np.linspace(-.01, .985, 5)
                p = P(side, z * 1.012, t, -.012 if skin != "thatch" else -.030)
                for a, b in zip(p[:-1], p[1:]):
                    self.beam(a, b + B.unit(b - a) * .008, .020, .052, wood)
            tip = P(1, z * 1.012, 1)
            tip[0] = 0
            if skin == "thatch" or ends[e]:
                for side in (-1, 1):
                    self.beam(tip + V(side * .035, -.06, 0), tip + V(-side * .050, .045, 0), .018, .026, wood)
            if attic:
                zz = z * (L - wall)
                ys = np.linspace(eave - .02, ridge - .05, 9)
                w = np.maximum(width(ys + thick + .02) - .008, .002)
                w[0] = min(w[0], S - .045)
                a, b = -w, w
                if body:
                    a, b = np.maximum(a, mid - body), np.minimum(b, mid + body)
                Q = np.stack([(a[:, None] + (b - a)[:, None] * np.linspace(0, 1, 7)[None])[:, ::int(z)], np.repeat(ys[:, None], 7, 1), np.full((9, 7), zz)], -1)
                Q[..., 1] -= sag * .25
                self.grid(gable_mat, Q, np.array(gable))
                face = lambda x, y: V(x, y, zz + z * .004)
                bar = lambda a, b, k=.036: gable_mat != "masonry" and self.beam(face(*a), face(*b), k, .030, DARK, up=(0, 0, z))
                yc = eave + rise * .36
                span = width(yc + .04) - .02
                bar((-span, yc), (span, yc))
                bar((0, yc), (0, ridge - .10))
                if rise > .5:
                    hi = eave + rise * .66
                    k = width(hi + .04) - .015
                    bar((-k, hi), (k, hi), .030)
                for side in (-1, 1):
                    bar((side * span * .55, yc), (side * .012, yc + rise * .25), .030)
                if window and ends[e]:
                    self.turn_window(z, zz, yc - rise * .19 if rise > .55 else None, eave)
        self.turn, self.move = keep

    def turn_window(self, z, zz, y, eave):
        if y is None:
            return
        s = Side("f" if z > 0 else "b", 1, abs(zz))
        self.window(s, 0, y, .10, .12)

    def tiles(self, P, side, L, length, palette, size, skin, moss):
        r = self.rng
        w, e = size
        rows = max(5, int(round(length / e)))
        mat = "timber" if skin == "shake" else "stone"
        pos, uv, col = [], [], []
        low = r.uniform(0, 6, 4)
        for k in range(rows):
            t0 = k / rows - .012
            x = -L - r.uniform(0, w)
            while x < L:
                ww = w * r.uniform(.82, 1.18)
                a, b = max(x + .0015, -L) / L, min(x + ww - .0015, L) / L
                x += ww
                if b - a < .012 / L or r.random() < .0012:
                    continue
                drop = r.normal(0, .10) / rows if skin != "shake" else r.uniform(-.35, .1) / rows
                lift, skew = r.uniform(.010, .020) + (r.random() < .04) * .010, r.normal(0, .0022)
                t = np.clip([t0 + drop, t0 + 1.55 / rows], -.02, 1)
                hump = .006 if skin == "clay" else 0
                q = np.concatenate([P(side, np.array([a, (a + b) / 2, b]), t[0], np.array([lift + skew, lift + hump, lift - skew])),
                                    P(side, np.array([a, (a + b) / 2, b]), t[1], np.array([.002, .002 + hump, .002]))])
                base = P(side, np.array([a, b]), t[0], -.002)
                f = [(q[0], q[1], q[4]), (q[0], q[4], q[3]), (q[1], q[2], q[5]), (q[1], q[5], q[4]),
                     (base[0], base[1], q[2]), (base[0], q[2], q[1]), (base[0], q[1], q[0]), (base[0], q[0], q[3]), (base[1], q[5], q[2])]
                if side > 0:
                    f = [t_[::-1] for t_ in f]
                c = np.array(palette[r.integers(4)]) * r.uniform(.80, 1.18)
                mid = q.mean(0)
                patch = np.sin(mid[2] * 4 + low[0]) * np.sin(mid[1] * 5 + low[1]) + .5 * np.sin(mid[2] * 11 + low[2])
                g = np.clip((patch - .55 + (1 - t0) * .35 + r.normal(0, .25)) * 1.4, 0, .75) * moss * 2
                c = c * (1 - g) + MOSS * g * r.uniform(.7, 1.2)
                c = c * (1 + .12 * patch)
                shift = r.uniform(0, 1, 2)
                for tri in f:
                    tri = np.array(tri)
                    pos.append(tri)
                    uv.append(np.stack([tri[:, 2], np.hypot(tri[:, 0], tri[:, 1])], -1)[:, ::(-1 if skin == "shake" else 1)] / .34 + shift)
                    col.append(np.repeat(c[None], 3, 0))
        pos = np.array(pos)
        n = B.unit(np.cross(pos[:, 1] - pos[:, 0], pos[:, 2] - pos[:, 0]))
        if skin == "shake":
            uv = [u[:, ::-1] for u in uv]
        self.parts.append({"mat": mat, "pos": pos @ self.turn.T + self.move, "nrm": np.repeat((n @ self.turn.T)[:, None], 3, 1), "uv": np.array(uv), "col": np.array(col)})

    def thatch(self, P, side, L, length, xs, moss):
        r = self.rng
        n = max(16, int(2 * L / .05))
        x = np.linspace(-1, 1, n) * -side
        # Under the eave, round the lip, then up the slope.
        prof = [(.05, -.030), (-.005, -.030), (-.030, -.010), (-.030, .022), (-.008, .052)] + [(t, .060) for t in np.linspace(.04, 1, 13)]
        bump = r.normal(0, 1, (len(prof), n))
        bump = (bump + np.roll(bump, 1, 0) + np.roll(bump, -1, 0)) / 1.7
        T, U = np.array([p[0] for p in prof]), np.array([p[1] for p in prof])
        lip = r.normal(0, .010, n)
        Q = np.array([P(side, x, t + lip * (i < 6), u + bump[i] * .0055 * (i > 2)) for i, (t, u) in enumerate(zip(T, U))])
        # The outer edges of the roof are rounded too.
        edge = np.clip((np.abs(x) - .93) / .07, 0, 1) ** 2
        Q[3:] -= (P(side, x, .5, .030) - P(side, x, .5, 0))[None] * edge[None, :, None]
        streak = r.normal(0, 1, n)
        base = np.array((.345, .250, .120))
        tone = 1 + .10 * streak[None] + .05 * bump
        C = base * tone[..., None]
        C[:4] *= .62
        w = np.clip(.5 + .5 * np.sin(x * 4 + r.uniform(0, 6))[None] * np.sin(T * 5 + r.uniform(0, 6))[:, None], 0, 1)[..., None]
        C = C * (1 - .35 * w) + np.array((.20, .175, .125)) * .35 * w
        g = np.clip(np.sin(x * 6 + r.uniform(0, 6))[None] * np.sin(T * 4 + r.uniform(0, 6))[:, None] - .45, 0, 1)[..., None] * moss * 2
        C = C * (1 - g) + MOSS * g
        self.grid("thatch", Q, C)
        for z in (0, -1):
            strip = np.stack([P(side, x[z], np.clip(T[5:], 0, 1), -.03), Q[5:, z]], 1)
            strip = strip if (z == 0) != (side > 0) else strip[:, ::-1]
            strip = strip[:, ::-1] if side > 0 else strip[:, ::-1]
            self.grid("thatch", strip, base * .55, both=True)

    def thatch_ridge(self, P, L, length, wood):
        n = max(12, int(2 * L / .05))
        x = np.linspace(-1, 1, n)
        for side in (-1, 1):
            xx = x * -side
            cut = .80 + .045 * np.abs(np.sin(xx * L * 13))
            rows = [P(side, xx, cut, .062), P(side, xx, cut, .080)] + [P(side, xx, cut + (1 - cut) * k, .084) for k in (.35, .7, 1)]
            top = P(side, xx, 1, .092)
            top[:, 0] = 0
            Q = np.array(rows + [top])
            C = np.full(Q.shape, (.285, .200, .095))
            C[:2] *= .7
            self.grid("thatch", Q, C)
            m = max(3, int(2 * L / .17))
            for i in range(m):
                a, b = -1 + 2 * (i + .15) / m, -1 + 2 * (i + .85) / m
                for u, v in ((a, b), (b, a)):
                    self.beam(P(side, u * .97, .865, .088), P(side, v * .97, .97, .090), .010, .010, PINE)
        for z in (-1, 1):
            p = P(1, z, 1, .05)
            self.solid("thatch", [(px, p[1] + py, p[2] + pz * .02) for px, py in ((-.055, -.07), (.055, -.07), (-.04, .02), (.04, .02), (0, .045)) for pz in (-1, .3 * z)], (.26, .185, .09))

    def canopy(self, a, b, drop, reach, s, skin="shake", wood=OAK, y=.6, posts=True, stripes=None):
        """Lean-to on a wall from u=a to u=b."""
        n = max(3, int((b - a) / .10))
        for i in range(n if not stripes else 0):
            for k in range(4):
                u0 = a + (b - a) * i / n
                d0, d1 = reach * k / 4, reach * (k + 1.35) / 4
                f = lambda u, d, o: s(u, y - drop * d / reach + o, d)
                w = (b - a) / n * .95
                lo, hi = f(u0, d1, .020 - .012 * .3), f(u0, d0, .008)
                self.solid("timber" if skin == "shake" else "stone", [p + s.right * q + V(0, o, 0) for p in (lo, hi) for q in (0, w) for o in (0, .012)], ROOFS[skin][self.rng.integers(4)], .2)
        if stripes:
            m = max(5, int((b - a) / .062)) | 1
            for i in range(m):
                d = np.linspace(0, 1, 6)
                rows = []
                for q in d[::-1]:
                    y_ = y - drop * q + .022 * np.sin(q * np.pi) * -1
                    rows.append([s(a + (b - a) * (i + j) / m, y_, reach * q) for j in (0, 1)])
                hem = [s(a + (b - a) * (i + j) / m, y - drop - .055 + (.012 if j in (0, 1) else -.004), reach + .003) for j in (0, .5, 1)]
                self.grid("cloth", np.array([[hem[0], hem[2]]] + rows), stripes[i % 2], both=True)
        self.beam(s(a - .02, y - drop - .016, reach - .015), s(b + .02, y - drop - .016, reach - .015), .028, .030, wood)
        for u in (a + .02, b - .02):
            if posts:
                self.beam(s(u, 0, reach - .02), s(u, y - drop - .02, reach - .02), .032, .032, wood)
                self.beam(s(u, y - drop - .11, reach - .02), s(u + (.09 if u < (a + b) / 2 else -.09), y - drop - .025, reach - .02), .020, .022, wood)
            self.beam(s(u, y - .02, 0), s(u, y - drop - .02, reach), .024, .026, wood)

    def chimney(self, x, z, y0, y1, w=.13, d=.12, col=PALE, pot=True):
        self.solid("masonry", [(x + i * w * k / 2, y, z + j * d * k / 2) for y, k in ((y0, 1.15), (y1 - .05, .95)) for i in (-1, 1) for j in (-1, 1)], col, vary=False)
        self.box("stone", (x, y1 - .040, z), (w * 1.22, .026, d * 1.22), (.30, .28, .24))
        for i in (-1, 1):
            for j in (-1, 1):
                self.box("stone", (x + i * w * .42, y1 - .015, z + j * d * .42), (w * .24, .034, d * .24), (.30, .28, .24))
        self.box("stone", (x, y1 - .026, z), (w * .7, .01, d * .7), (.012, .010, .010))
        if pot:
            self.box("stone", (x, y1 + .006, z), (w * 1.25, .016, d * 1.25), (.24, .225, .195))

    def dormer(self, side, x, t, w, h, axis, at, P, skin="clay", depth=.30):
        """Small gabled window standing in the roof slope."""
        p = P(side, x, t)
        turn = np.eye(3) if axis == "z" else V((0, 0, 1), (0, 1, 0), (-1, 0, 0))
        c = turn @ p + (at[0], 0, at[1])
        out = turn @ V(side, 0, 0)
        right = np.cross(V(0, 1, 0), out)
        keep = self.turn, self.move
        self.turn, self.move = np.stack([right, V(0, 1, 0), out], 1), np.array(c)
        self.solid("plaster", [(i * w / 2, y, z) for i in (-1, 1) for y in (-.02, h) for z in (-depth, .0)], LIME, vary=False)
        s = Side("f", w / 2, .0)
        self.window(s, 0, h * .52, w * .52, h * .62)
        for i in (-1, 1):
            self.box("timber", (i * w / 2, h / 2, .002), (.028, h, .028), DARK)
        inner = self.turn, self.move
        for i in (-1, 1):
            for z in np.arange(4):
                for k in range(3):
                    a = (w / 2 + .045) * (1 - k / 3)
                    b = (w / 2 + .045) * (1 - min((k + 1.4) / 3, 1))
                    hh = lambda q: h + .16 * (1 - q / (w / 2 + .045)) - .012
                    z0 = .045 - z * (depth + .02) / 4
                    self.solid("stone" if skin != "shake" else "timber", [(i * q, hh(q) + o + e, z0 - g) for q, e in ((a, .012), (b, .002)) for o in (0, .012) for g in (.002, (depth + .02) / 4)], ROOFS[skin][self.rng.integers(4)], .2)
            self.beam((i * (w / 2 + .045), h - .018, .048), (0, h + .142, .048), .018, .034, OAK)
        self.solid("plaster", [(-w / 2, h - .01, -.002), (w / 2, h - .01, -.002), (0, h + .12, -.002), (-w / 2, h - .01, -depth), (w / 2, h - .01, -depth), (0, h + .12, -depth)], LIME, vary=False)
        self.pole((0, h + .152, .055), (0, h + .152, -depth), .014, .014, ROOFS[skin][0], "stone", 6)
        self.turn, self.move = keep

    # --- yard ---------------------------------------------------------------
    def barrel(self, x, z, h=.17, r=.062, y=0, open_=False, col=PINE):
        k = [(r * .82, 0), (r * .96, h * .25), (r, h * .5), (r * .96, h * .75), (r * .82, h)]
        self.lathe("timber", (x, y, z), k, col, 12)
        for q in (.16, .84):
            b = r * .93
            self.lathe("metal", (x, y + h * q, z), [(b * .98, -.010), (b * 1.03, -.008), (b * 1.03, .008), (b * .98, .010)], IRON, 12)
        self.lathe("timber" if not open_ else "stone", (x, y + h - .012, z), [(r * .84, 0), (.001, .001)], np.array(col) * .8 if not open_ else (.03, .045, .05), 12)

    def crate(self, x, z, s=.13, y=0, yaw=0, fill=None):
        self.box("timber", (x, y + s * .42, z), (s, s * .84, s), PINE, yaw)
        for k in (.10, .74):
            self.box("timber", (x, y + s * k, z), (s * 1.08, s * .13, s * 1.08), OAK, yaw)
        if fill:
            for i in range(9):
                p = self.rng.uniform(-.36, .36, 2) * s
                self.rock((x + p[0], y + s * .86, z + p[1]), (s * .30,) * 3, fill, "plaster", 7)

    def sack(self, x, z, s=.10, y=0, col=(.34, .265, .165)):
        yaw = self.rng.uniform(0, 3)
        rows = [(.30, 0), (.52, .08), (.58, .35), (.50, .70), (.24, .95), (.13, 1.05), (.20, 1.18), (.02, 1.20)]
        self.lathe("cloth", (x, y, z), [(r * s, h * s) for r, h in rows], col, 10)

    def bucket(self, x, z, h=.075, y=0):
        self.lathe("timber", (x, y, z), [(h * .42, 0), (h * .56, h), (h * .46, h), (h * .40, h * .75), (.001, h * .74)], PINE, 10)
        self.lathe("metal", (x, y + h * .7, z), [(h * .52, -.006), (h * .56, 0), (h * .53, .006)], IRON, 10)

    def logs(self, x, z, n=4, r=.030, length=.30, axis="z", y=0):
        for k in range(n):
            for i in range(n - k):
                o = (i - (n - k - 1) / 2) * r * 2.02
                h = y + r + k * r * 1.75
                j = self.rng.uniform(-.018, .018)
                a, b = (V(x + o, h, z - length / 2 + j), V(x + o, h, z + length / 2 + j)) if axis == "z" else (V(x - length / 2 + j, h, z + o), V(x + length / 2 + j, h, z + o))
                self.pole(a, b, r, r * .95, OAK, amount=.2)
                for e, d in ((a, -1), (b, 1)):
                    q = B.unit(b - a) * d * .002
                    self.pole(e, e + q, r * .80, r * .80, (.33, .225, .125))

    def lantern(self, p, s=.034):
        p = np.array(p, float)
        self.box("light", p, (s, s * 1.3, s), GLOW)
        self.box("metal", p + (0, s * .82, 0), (s * 1.5, s * .3, s * 1.5), IRON, taper=.5)
        self.box("metal", p - (0, s * .75, 0), (s * 1.3, s * .2, s * 1.3), IRON)
        for x in (-1, 1):
            for z in (-1, 1):
                self.box("metal", p + (x * s * .52, 0, z * s * .52), (.006, s * 1.35, .006), IRON)

    def lamp(self, s, u, v, reach=.09):
        self.box_on(s, "metal", (u, v, reach / 2), (.012, .012, reach), IRON)
        self.box_on(s, "metal", (u, v - .02, reach * .3), (.010, .035, .010), IRON)
        self.lantern(s(u, v - .055, reach))

    def ivy(self, s, u, v0, v1, w, n=150):
        """Climbing leaves, denser near the root."""
        r, tri, col = self.rng, [], []
        for _ in range(n):
            h = r.random() ** 1.3
            c = s(u + r.normal(0, w * (1 - .55 * h)), v0 + (v1 - v0) * h, r.uniform(.010, .036))
            a, k = r.uniform(0, 6.3), r.uniform(.016, .027)
            d = s.right * np.cos(a) + V(0, np.sin(a), 0)
            e = np.cross(s.out, d)
            tip, back = c + d * k + s.out * -.004, c - d * k * .8 + s.out * .006
            l, m = c + e * k * .72 + s.out * .010, c - e * k * .72 + s.out * .010
            tri += [(back, tip, l), (back, m, tip)]
            g = np.array((.050, .088, .022)) * r.uniform(.6, 1.6) * (1, 1, r.uniform(.6, 1.2))
            col += [np.repeat(g[None], 3, 0)] * 2
        tri = np.array(tri)
        nrm = B.unit(np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]))
        wrong = nrm @ s.out < 0
        tri[wrong], nrm[wrong] = tri[wrong][:, ::-1], -nrm[wrong]
        self.parts.append({"mat": "plaster", "pos": tri, "nrm": np.repeat(nrm[:, None], 3, 1), "uv": tri[..., :2] * 3, "col": np.array(col)})

    def banner(self, s, u, top, w=.13, h=.34, d=.03, col=CRIMSON):
        n = np.linspace(0, 1, 7)
        cut = lambda x: h * (1 - .16 * (1 - abs(x) * 2))
        rows = [[s(u + x * w, top - cut(x) * (1 - k), d + .012 * np.sin((1 - k) * 5 + x * 3) * (1 - k)) for x in (-.5, -.25, 0, .25, .5)] for k in n]
        self.grid("cloth", np.array(rows), col, both=True)
        for a, b in (((0, .09), (.038, 0)), ((.038, 0), (0, -.09)), ((0, -.09), (-.038, 0)), ((-.038, 0), (0, .09))):
            m = top - h * .45
            self.beam(s(u + a[0], m + a[1] * .7, d + .012), s(u + b[0], m + b[1] * .7, d + .012), .011, .008, (.62, .55, .42), "cloth", up=s.out)
        self.beam(s(u - w * .62, top + .004, d), s(u + w * .62, top + .004, d), .018, .018, OAK)

    def fence(self, a, b, h=.17, wood=GREY, rails=2, step=.17):
        a, b = np.array(a, float), np.array(b, float)
        n = max(1, int(round(np.linalg.norm(b - a) / step)))
        for i in range(n + 1):
            p = a + (b - a) * i / n
            self.pole(p, p + V(self.rng.normal(0, .006), h * self.rng.uniform(.95, 1.12), self.rng.normal(0, .006)), .016, .013, wood, n=6)
        for k in range(rails):
            y = h * (.42 + .42 * k)
            self.beam(a + V(0, y + self.rng.normal(0, .006), 0), b + V(0, y + self.rng.normal(0, .006), 0), .014, .026, wood)

    def table(self, x, z, w=.26, d=.12, h=.17, wood=PINE):
        self.box("timber", (x, h, z), (w, .020, d), wood)
        for i in (-1, 1):
            for j in (-1, 1):
                self.beam((x + i * w * .42, 0, z + j * d * .38), (x + i * w * .38, h, z + j * d * .30), .018, .018, OAK)

    def wheel(self, c, r, out=(0, 0, 1)):
        c, out = np.array(c, float), B.unit(np.array(out, float))
        s = B.unit(np.cross(out, (0, 1, 0)))
        t = np.cross(s, out)
        at = lambda g, k=r: c + (s * np.cos(g) + t * np.sin(g)) * k
        for i in range(10):
            self.beam(at(i * .6283), at((i + 1.04) * .6283), .026, .024, OAK, up=out)
        for i in range(4):
            self.beam(at(i * np.pi / 4), at(i * np.pi / 4 + np.pi), .014, .014, PINE, up=out)
        self.pole(c - out * .025, c + out * .025, .026, .026, OAK)

    # --- output ---------------------------------------------------------------
    def finish(self):
        for p in self.parts:
            p["pos"][..., 1] = np.maximum(p["pos"][..., 1], self.floor)
        return self.parts


def spin(q, yaw=0, tilt=0, roll=0):
    c, s = np.cos, np.sin
    Y = V((c(yaw), 0, s(yaw)), (0, 1, 0), (-s(yaw), 0, c(yaw)))
    X = V((1, 0, 0), (0, c(tilt), -s(tilt)), (0, s(tilt), c(tilt)))
    Z = V((c(roll), -s(roll), 0), (s(roll), c(roll), 0), (0, 0, 1))
    return np.asarray(q) @ (Y @ X @ Z).T


LIGHT = {"name": "light", "pbrMetallicRoughness": {"metallicFactor": 0, "roughnessFactor": .83}, "emissiveFactor": [.95, .34, .055]}


def write(name, groups, clips=()):
    """groups: (node name, translation, parts). clips: (clip, times, [(node index, path, values)])."""
    where = [np.array(t, float) for _, t, g in groups for _ in g]
    B.shade([p for _, _, g in groups for p in g], where, cull=not clips, rays=24)
    j = {"asset": {"version": "2.0", "generator": "Crown of Ashes | forge"}, "scene": 0, "scenes": [{"name": name, "nodes": list(range(len(groups)))}],
         "nodes": [{"name": n, "translation": [float(x) for x in t]} for n, t, _ in groups]}
    w = glb.Writer(j)
    used = [m for m in B.NAMES if any(p["mat"] == m and len(p["pos"]) for _, _, g in groups for p in g)]
    j["animations"] = []
    for clip, times, tracks in clips:
        t = w.array(np.array(times, "<f4"), "SCALAR", 5126, bounds=True)
        a = {"name": clip, "samplers": [], "channels": []}
        for node, path, values in tracks:
            a["channels"].append({"sampler": len(a["samplers"]), "target": {"node": node, "path": path}})
            a["samplers"].append({"input": t, "output": w.array(np.array(values, "<f4"), "VEC4" if path == "rotation" else "VEC3", 5126), "interpolation": "LINEAR"})
        j["animations"].append(a)
    if not clips:
        del j["animations"]
    files = [f"../fabric/{m}_{k}.png" for m in used if m not in ("light", "tar") for k in ("grain", "normal")] + ["../fabric/window_glow.png"] * ("light" in used)
    j["materials"] = []
    for m in used:
        if m == "tar":
            j["materials"].append({"name": m, "pbrMetallicRoughness": {"metallicFactor": 0, "roughnessFactor": B.ROUGH[m]}})
            continue
        i = files.index("../fabric/window_glow.png" if m == "light" else f"../fabric/{m}_grain.png")
        d = json.loads(json.dumps(LIGHT)) if m == "light" else {"name": m, "pbrMetallicRoughness": {"metallicFactor": .6 if m == "metal" else 0, "roughnessFactor": B.ROUGH[m]},
            "normalTexture": {"index": i + 1, "scale": 1.0 if m in ("masonry", "thatch") else .8}}
        d["pbrMetallicRoughness"]["baseColorTexture"] = {"index": i}
        if m == "light":
            d["emissiveTexture"] = {"index": i}
        j["materials"].append(d)
    j["images"] = [{"uri": f} for f in files]
    j["samplers"] = [{"magFilter": 9729, "minFilter": 9987, "wrapS": 10497, "wrapT": 10497}]
    j["textures"] = [{"source": i, "sampler": 0} for i in range(len(files))]
    j["meshes"], total, lo, hi = [], 0, [], []
    for i, (n, t, parts) in enumerate(groups):
        prims = []
        for m in used:
            s = B.weld([p for p in parts if len(p["pos"])], m)
            if s:
                s["material"] = used.index(m)
                total += len(s["idx"])
                lo.append(s["pos"].min(0) + t), hi.append(s["pos"].max(0) + t)
                prims.append(glb.primitive(w, s, skinned=False))
        j["nodes"][i]["mesh"] = i
        j["meshes"].append({"name": n, "primitives": prims})
    path = os.path.join(B.OUT, name + ".glb")
    w.save(path)
    print(f"{name:14}{total:7} triangles {os.path.getsize(path) // 1024:5} KB  {np.round(np.min(lo, 0), 2)} {np.round(np.max(hi, 0), 2)}", flush=True)
