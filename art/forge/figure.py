"""Wardrobe: every method adds parts to the figure."""
import numpy as np
from scipy.spatial import cKDTree
from human import BONES, BI, J, unit, smooth, rot, body
from wear import *

SKIN = "d6a27d"   # reference colours, the game tints relative to them
HAIR = "493129"
STEEL, IRON, BRASS = "9aa3a8", "6d7478", "c79a4c"
LEATHER, DARK, STRAP = "7a4e31", "4a3226", "5c3a26"


def rgb(h):
    return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)]) / 255


def push_out(P, cast, off, limit=.05, floor=0.0):
    """Keep a layer outside everything below it. Rays leave the trunk axis."""
    q = P.reshape(-1, 3).copy()
    for i, p in enumerate(q):
        if p[1] < floor:
            continue
        o = np.array([p[0] * .45, min(p[1] - .02, 1.16), -.008]) if p[1] > 1.10 else np.array([0, p[1], -.008])
        v = p - o
        d = np.linalg.norm(v)
        need = cast.outer(o, v, .5) + off
        if d < need < d + limit:
            q[i] = o + v / d * need
    return q.reshape(P.shape)


def shade(h, k):
    return np.clip(rgb(h) * k, 0, 1)


class Figure:
    def __init__(self, base, targets, seed=1, female=False, **kw):
        self.base, self.seed, self.female = base, seed, female
        self.pos, self.w = body(base, targets, **kw)
        self.parts = []
        g = base.groups
        self.full = self._mesh(g["body"])
        self.nude = Cast([self.full])
        head_faces = [f for f in g["body"] if self.pos[f][:, 1].min() > 1.30]
        self.head = self._mesh(head_faces)
        self.skull = Cast([self.head])
        self.suit = self._mesh(g["helper-tights"])
        self.arm = self.suit.w[:, [BI[b + s] for s in "+-" for b in ("Arm", "Fore", "Palm")]].sum(1)
        self.shoulder = kw.get("shoulder", .225)
        self.mouth = base.joint(self.pos, "mouth")
        self.eyes = {s: self.pos[sorted({i for f in g[f"helper-{s}-eye"] for i in f})] for s in "lr"}
        self.brow = np.mean([e.mean(0) for e in self.eyes.values()], 0)
        h = self.head.pos[(self.head.pos[:, 1] > self.brow[1] + .03)]
        self.cz = (h[:, 2].min() + h[:, 2].max()) / 2      # middle of the skull
        # Soft arm mask, so armholes get a clean curve.
        e = np.unique(np.sort(np.concatenate([self.suit.f[:, [0, 1]], self.suit.f[:, [1, 2]], self.suit.f[:, [2, 0]]]), 1), axis=0)
        deg = np.maximum(1, np.bincount(e.ravel(), minlength=len(self.arm)))
        for _ in range(10):
            t = np.zeros_like(self.arm)
            np.add.at(t, e[:, 0], self.arm[e[:, 1]]); np.add.at(t, e[:, 1], self.arm[e[:, 0]])
            self.arm = self.arm * .5 + t / deg * .5

    def stripe(self, p, value, col):
        """Paint where value > 0 with a sharp border."""
        d = np.asarray(value(p.pos) if callable(value) else value, float)
        if (d > 0).all() or (d <= 0).all():
            return p.paint(rgb(col)) if (d > 0).all() else p
        return merge([p.clip(d).paint(rgb(col)), p.clip(-d)])

    def _mesh(self, faces):
        return Part(self.pos, faces, self.w).compact()

    def add(self, *parts):
        self.parts += [p for p in parts if len(p.f)]
        return parts[0]

    # -- body -------------------------------------------------------------
    def face(self, low=1.285, stubble=0.0, age=0.0, brows=HAIR, thick=1.0, lips=1.0, eye="5a4632"):
        faces = [f for f in self.base.groups["body"] if self.pos[f][:, 1].max() > low - .02 and self.w[f][:, [BI["Head"], BI["Chest"]]].sum(1).min() > .9]
        p = self._mesh(faces)
        # Drop what can never be seen: mouth, sockets, nostrils.
        n = p.normals()
        t = p.bvh()
        c = p.pos[p.f].mean(1)
        fn = unit(np.cross(p.pos[p.f[:, 1]] - p.pos[p.f[:, 0]], p.pos[p.f[:, 2]] - p.pos[p.f[:, 0]]))
        dirs = unit(RNG(3).normal(size=(24, 3)))
        seen = [any(d @ m > .05 and t.ray_cast(Vector(q + m * 2e-4), Vector(d), .5)[0] is None for d in dirs) for q, m in zip(c, fn)]
        p.f = p.f[np.array(seen)]
        p.compact()
        p.clip(lambda P: P[:, 1] - low)
        p.mat, q = "skin", p.pos
        base = rgb(SKIN)
        p.paint(base)
        front = smooth(.02, .06, q[:, 2])
        # Warm cheeks, nose and ears, cooler jaw.
        for ex in (-1, 1):
            d = np.linalg.norm((q - (ex * .045, self.brow[1] - .045, .085)) * (1, 1.2, 1), axis=1)
            p.paint(base * (1.02, .86, .82), .55 * np.exp(-(d / .028) ** 2))
            e = np.linalg.norm((q - (ex * abs(self.eyes["l"][:, 0].mean()), self.brow[1] + .002, self.brow[2] + .01)) * (.8, 1.25, .5), axis=1)
            p.paint(base * (.70, .58, .56), .62 * np.exp(-(e / .021) ** 2))
        nose = np.linalg.norm(q - (0, self.brow[1] - .045, .125), axis=1)
        p.paint(base * (1.02, .84, .80), .5 * np.exp(-(nose / .017) ** 2))
        jaw = front * (1 - smooth(self.mouth[1] + .008, self.mouth[1] + .035, q[:, 1])) * smooth(1.345, 1.375, q[:, 1])
        if stubble:
            p.paint(base * (.62, .60, .62), jaw * stubble)
        m = (q - self.mouth) / (.0235, .0088, .05)
        lip = np.exp(-(np.abs(m) ** 3).sum(1)) * (q[:, 2] > self.mouth[2] - .02)
        p.paint(base * (.86, .55, .52), .8 * lips * lip)
        p = simplify(p, 2600)
        self.add(p)
        self.skin = p
        for s, e in self.eyes.items():
            c, r = e.mean(0), (e.max(0) - e.min(0)).max() / 2
            look = unit(np.array([.10 * np.sign(c[0]), -.05, 1]))
            z = look; x = unit(np.cross((0, 1, 0), z)); y = np.cross(z, x)
            b = ball(c, (r, r, r), bone("Head"), "eye", rgb("e9e2d6"), 10, 9, 0, np.pi * .55, np.stack([x, z, -y], 1))
            a = np.arccos(np.clip(unit(b.pos - c) @ look, -1, 1))
            b.paint(rgb(eye), a < .56).paint(rgb("17110e"), a < .27)
            self.add(b)
            # Brows
            sx = np.sign(c[0])
            path = []
            for t in np.linspace(0, 1, 6):
                o = np.array([c[0] + sx * (-.018 + .040 * t), c[1] + .0215 + .0065 * np.sin(t * 2.4) - .004 * t - (.0 if self.female else .003), 0])
                z = self.skull.outer((o[0] * .4, o[1], .0), (o[0] * .6, 0, .12), .4, .1)
                path.append(np.array([o[0] * .4, o[1], 0]) + unit((o[0] * .6, 0, .12)) * (z + .0008))
            rad = np.array([.6, 1, 1, .9, .65, .15]) * (.0040 if self.female else .0056) * thick
            k = tube(path, rad, bone("Head"), "hair", rgb(brows) * .8, 5, .45, (0, 0, 1))
            k.uv = np.zeros((len(k.pos), 2))
            self.add(k)
        return p

    def hands(self, glove=None, mat="base"):
        if not glove and getattr(self, "bare_arms", False):
            return
        for s in "+-":
            faces = [f for f in self.base.groups["body"] if self.w[f][:, BI["Palm" + s]].min() > .25]
            p = self._mesh(faces)
            p.mat = "skin"
            p.paint(rgb(SKIN))
            tips = smooth(.05, .085, np.linalg.norm(p.pos - J["Palm" + s], axis=1))
            p.paint(rgb(SKIN) * (1, .87, .84), tips * .5)
            if glove:
                p.mat = mat
                p.relax(2).inflate(.0045).paint(rgb(glove))
            self.add(simplify(p, 620))

    def arms(self, upper=False):
        """Bare skin for rolled or short sleeves."""
        k = [BI[b + s] for s in "+-" for b in (("Arm", "Fore", "Palm") if upper else ("Fore", "Palm"))]
        faces = [f for f in self.base.groups["body"] if self.w[f][:, k].sum(1).max() > (.35 if upper else .2)]
        p = self._mesh(faces)
        p.mat = "skin"
        p.paint(rgb(SKIN))
        self.add(simplify(p, 2000 if upper else 1600))
        self.bare_arms = True

    # -- clothes ----------------------------------------------------------
    def along(self, P, a, b):
        d = J[b] - J[a]
        return (P - J[a]) @ d / (d @ d)

    def trousers(self, col="6b5a49", off=.010, wrinkle=.0032):
        p = self.suit.copy().clip(lambda P: .86 - P[:, 1]).clip(lambda P: P[:, 1] - .16)
        p.relax(3).inflate(off)
        y = p.pos[:, 1]
        knee = np.exp(-((y - .46) / .05) ** 2) + np.exp(-((y - .34) / .04) ** 2) + .4
        p.inflate(folds(p.pos, wrinkle, self.seed, 55) * knee)
        p.mat = "legs"
        p.paint(rgb(col))
        self.legs = p
        return self.add(p)

    def tunic(self, col="8a7a5c", hem=.54, off=.016, mat="cloth", neck=1.318, vee=.0, sleeve="long", flare=.045, trim=None, wrinkle=.0036, ripples=9, slit=False, cuff=None, sleeve_col=None, puff=.0, amp=.012):
        base = self.suit.copy()
        base.arm = self.arm
        y = base.pos[:, 1]
        p = base.copy()
        w_arm = self.arm
        cutn = lambda P: neck + .03 * np.abs(P[:, 0]) / .06 - vee * smooth(.055, 0, np.abs(P[:, 0])) * (P[:, 2] > 0) - np.where(P[:, 2] > 0, .018, -.006) - P[:, 1]
        # Relax before cutting so anatomy does not show through.
        p.relax(7).inflate(off)
        far = {"long": .93, "elbow": -.02, "short": -.45, "none": -9}[sleeve]
        d = np.full(len(p.pos), 1.0)
        for s in "+-":
            t = self.along(p.pos, "Fore" + s, "Palm" + s)
            up = self.along(p.pos, "Arm" + s, "Fore" + s)
            on = p.w[:, [BI["Fore" + s], BI["Palm" + s]]].sum(1) > .5
            arm = p.w[:, [BI["Fore" + s], BI["Palm" + s], BI["Arm" + s]]].sum(1)
            if sleeve in ("long", "elbow"):
                d = np.where(arm > .3, np.minimum(d, np.where(on | (up > .7), far - t, 1)), d)
            elif sleeve == "short":
                d = np.where(arm > .1, np.minimum(d, .56 - up), d)
            else:
                d = np.where(arm > .02, np.minimum(d, .42 - arm), d)
        q = p.pos
        elbow = sum(np.exp(-(np.linalg.norm(q - J["Fore" + s], axis=1) / .075) ** 2) for s in "+-")
        waist = np.exp(-((q[:, 1] - .90) / .055) ** 2) * (w_arm < .2)
        p.inflate(folds(q, wrinkle, self.seed + 5, 48) * (.35 + elbow + .9 * waist))
        if sleeve == "short":
            puff = .007
        if puff:
            on = np.clip(w_arm * 1.4, 0, 1)
            p.inflate(puff * on)
        p.mat = mat
        p.paint(rgb(col))
        if sleeve_col:
            p.paint(rgb(sleeve_col), smooth(.35, .5, w_arm))
        p = p.clip(np.minimum(d, np.minimum(q[:, 1] - .80, cutn(q))))
        if sleeve in ("elbow", "short"):
            self.arms(sleeve == "short")
        self.torso_cast = Cast([p.copy().clip(lambda P: .30 - np.abs(P[:, 0]))])
        self.torso = p
        self.add(p.rim(.010))
        if hem:
            self.skirt(col, hem, flare, mat, trim, ripples, slit, amp=amp)
        return p

    def ring(self, y, n=48, pad=0.0):
        """Outline of the torso at a height."""
        r = self.torso_cast.ring(max(y, .815), n) if hasattr(self, "torso_cast") else self.nude.ring(y, n)
        r = np.where(r < .06, np.median(r), r)
        return soften(np.minimum(r, .215), 4) + pad

    def skirt(self, col, hem=.54, flare=.045, mat="cloth", trim=None, ripples=9, slit=False, top=.835, pad=0.0, n=48, amp=.012, rows=7, span=None, front=0.0):
        a = np.arange(n) / n * 2 * np.pi
        r0 = self.ring(top, n, pad)
        hip = soften(np.array([max(self.nude.ring(y, n)) * 0 + self.nude.ring(y, n) for y in (.78, .74, .70, .66)]).max(0), 3)
        hip = np.minimum(hip, .215) + .022 + pad
        P = []
        rr = RNG(self.seed + 9)
        ph = rr.uniform(0, 6.28, 3)
        wave = np.sin(a * ripples + ph[0] + .5 * np.sin(a * 2 + ph[1])) + .4 * np.sin(a * (ripples * 2 - 1) + ph[2])
        for i in range(rows):
            t = i / (rows - 1)
            y = top + (hem - top) * t
            r = r0 + (np.maximum(hip, r0) - r0) * smooth(top, .74, y) + flare * np.clip((.80 - y) / .28, 0, 2) + wave * amp * np.clip((top - y) / .30, 0, 1.5) ** 1.2
            P.append(np.stack([np.sin(a) * r, np.full(n, y) + .006 * wave * t, np.cos(a) * r], 1))
        P = np.array(P)
        p = grid(P, leg_weights(P.reshape(-1, 3)), mat, rgb(col), True)
        p.f = p.f[:, ::-1]
        ang = np.tile(a, rows)
        P1 = p.pos
        if span is not None:
            off = np.abs((ang + np.pi) % (2 * np.pi) - np.pi)
            p = p.clip(span - off)
        elif slit:
            off = np.abs(np.where(np.cos(ang) > 0, P1[:, 0], 1))
            p = p.clip(off - .02 * smooth(.74, hem, P1[:, 1]) * 1.4 + .002)
        if trim:
            h = hem + .022 + .006 * np.interp(np.arctan2(p.pos[:, 0], p.pos[:, 2]) % (2 * np.pi), a, wave)
            p = self.stripe(p, h - p.pos[:, 1], trim)
        p = p.rim(.008, None)
        p.hang = "skirt"
        return self.add(p)

    def shell(self, off, y0, y1, mat, col, arms=.35, relax=4, neck=None, front=None):
        """A rigid or leather layer over the torso."""
        p = self.suit.copy()
        p.relax(8).inflate(off).relax(relax)
        if hasattr(self, "torso"):
            m = self.arm < .5
            p.pos[m] = push_out(p.pos[m], Cast([self.torso]), .007, .03)
        d = np.minimum(p.pos[:, 1] - y0, y1 - p.pos[:, 1])
        d = np.minimum(d, (arms - self.arm) * .1)
        if neck:
            d = np.minimum(d, neck(p.pos))
        if front is not None:
            d = np.minimum(d, front(p.pos))
        p.mat = mat
        p.paint(rgb(col))
        p = p.clip(d)
        p.f = p.f
        return p

    def belt(self, y=.822, h=.030, col=STRAP, pad=.010, buckle=True, metal=BRASS, n=48):
        a = np.arange(n) / n * 2 * np.pi
        r = np.maximum(self.ring(y, n), self.ring(y + h, n)) + pad
        prof = [(-.5, -.004), (-.42, .003), (.42, .003), (.5, -.004)]
        P = np.array([np.stack([np.sin(a) * (r + o), np.full(n, y + h * k), np.cos(a) * (r + o)], 1) for k, o in prof])
        p = grid(P, bone("Pelvis"), "base", rgb(col), True)
        self.add(p)
        z = r[0] + .004
        self.belt_r, self.belt_y = r, y
        if buckle:
            b = h * .62
            pts = [(-b, -b), (b, -b), (b, b), (-b, b), (-b, -b)]
            for i in range(4):
                self.add(tube([(pts[i][0], y + pts[i][1], z + .004), (pts[i + 1][0], y + pts[i + 1][1], z + .004)], .0042, bone("Pelvis"), "metal", rgb(metal), 5))
            self.add(tube([(-b, y, z + .006), (b * 1.05, y, z + .006)], .003, bone("Pelvis"), "metal", rgb(metal), 5))
            # Loose strap end
            self.add(tube([(b, y, z + .003), (b + .02, y - .008, z + .004), (b + .032, y - .045, z + .006), (b + .034, y - .088, z + .010)], [.011, .011, .011, .008], bone("Pelvis"), "base", rgb(col) * .95, 6, .25, (0, 0, 1)))
        return p

    def on_belt(self, angle, drop=0.0, out=0.0):
        i = int(round(angle / (2 * np.pi) * len(self.belt_r))) % len(self.belt_r)
        r = self.belt_r[i] + out
        return np.array([np.sin(angle) * r, self.belt_y - drop, np.cos(angle) * r]), rot((0, 1, 0), angle)

    def hang(self, side):
        w = bone("Pelvis") * .75
        w[:, BI["Thigh" + side]] = .25
        return w

    def pouch(self, angle=.9, size=1.0, col=LEATHER):
        c, R = self.on_belt(angle, .035 * size, .022)
        w = self.hang("+" if np.sin(angle) > 0 else "-")
        self.add(box(c, np.array([.062, .064, .036]) * size, w, "base", rgb(col), R, .42))
        self.add(box(c + R @ np.array([0, .016, .004]) * size, np.array([.068, .038, .040]) * size, w, "base", rgb(col) * .78, R, .35))
        self.add(ball(c + R @ np.array([0, .0, .025]) * size, (.006,) * 3, w, "metal", rgb(BRASS), 8, 5))

    def knife(self, angle=-1.35, length=.15, grip="6b4a30"):
        c, R = self.on_belt(angle, 0, .014)
        w = self.hang("+" if np.sin(angle) > 0 else "-")
        d = unit(np.array([0, -1, -.25]))
        q = lambda t: c + R @ (d * t)
        self.add(tube([q(-.005), q(length * .7), q(length)], [.015, .012, .004], w, "base", rgb(DARK), 6, .45, R @ (1, 0, 0)))
        self.add(tube([q(-.010), q(-.004)], [.019, .019], w, "metal", rgb(IRON), 6, .5, R @ (1, 0, 0)))
        self.add(tube([q(-.062), q(-.035), q(-.010)], [.0085, .0068, .0072], w, "base", rgb(grip), 6))
        self.add(ball(q(-.066), (.0095,) * 3, w, "metal", rgb(IRON), 8, 5))

    def boots(self, col="5a3d2a", top=.33, cuff=True, off=.013, sole="2c211b"):
        p = self.suit.copy().clip(lambda P: top - P[:, 1])
        foot = p.w[:, [BI["Foot+"], BI["Foot-"]]].sum(1)
        p.relax(14, .5, smooth(.5, 1, foot) * .75).relax(3)
        p.inflate(off + .006 * smooth(.6, 1, foot))
        q = p.pos
        ank = np.exp(-((q[:, 1] - .16) / .035) ** 2)
        p.inflate(ank * .0035 * np.sin(q[:, 1] * 330 + 9 * q[:, 2]))
        q[:, 1] = np.where(q[:, 1] < .034, .012 + (np.maximum(q[:, 1], .0) - .0) * .30, q[:, 1])
        p.pos = q
        p.mat = "base"
        p.paint(rgb(col))
        p.paint(rgb(sole), smooth(.040, .032, p.pos[:, 1]))
        sy = np.clip((.036 - q[:, 1]) / .012, 0, 1)
        nn = p.normals() * (1, 0, 1)
        p.pos += unit(nn) * (sy * .005)[:, None] * (np.linalg.norm(nn, axis=1) > .4)[:, None]
        self.add(p.rim(.012))
        if cuff:
            for s in "+-":
                self.cuff("Shin" + s, "Foot" + s, (top - .035, top + .006), .007, np.clip(rgb(col) * 1.22, 0, 1), y_mode=True)
        return p

    def cuff(self, a, b, span, off, col, mat="base", y_mode=False, n=20, rows=3, extra=.0, bulge=0.0, flare=0.0):
        """Band around a limb between two positions, measured from everything worn so far."""
        s = a[-1]
        cast = Cast([p for p in self.parts if p.w[:, BI[a]].max() > .3])
        d = unit(J[b] - J[a]); L = np.linalg.norm(J[b] - J[a])
        x = unit(np.cross(d, (0, 0, 1) if abs(d[2]) < .8 else (0, 1, 0))); yv = np.cross(d, x)
        rows_p = []
        for i in range(rows):
            t = span[0] + (span[1] - span[0]) * i / (rows - 1)
            if y_mode:
                t = (J[a][1] - t) / (J[a][1] - J[b][1])
            c = J[a] + d * L * t
            r = np.array([cast.outer(c, x * np.cos(k) + yv * np.sin(k), .11, .0) for k in np.arange(n) / n * 2 * np.pi])
            good = r[(r > .02)]
            m = np.median(good) if len(good) else .045
            r = soften(np.where((r < .02) | (r > m * 1.45), m, r), 2)
            rows_p.append((c, r + off + bulge * np.sin(np.pi * i / (rows - 1)) + flare * i / (rows - 1)))
        k = np.arange(n) / n * 2 * np.pi
        P = np.array([c + r[:, None] * (np.cos(k)[:, None] * x + np.sin(k)[:, None] * yv) for c, r in rows_p])
        p = grid(P, bone(a), mat, np.clip(col if np.ndim(col) else rgb(col), 0, 1), True)
        c0 = P.mean(1)
        nn = np.cross(p.pos[p.f[:, 1]] - p.pos[p.f[:, 0]], p.pos[p.f[:, 2]] - p.pos[p.f[:, 0]])
        if ((p.pos[p.f].mean(1) - P.mean((0, 1))) * nn).sum() < 0:
            p.f = p.f[:, ::-1]
        near = self.suit.pos
        _, i = cKDTree(near).query(p.pos)
        p.w = self.suit.w[i]
        p = p.rim(off * .9 + .004)
        self.add(p)
        return p

    def bracers(self, col=LEATHER, span=(.36, .92), mat="base", straps=True, off=.007):
        for s in "+-":
            self.cuff("Fore" + s, "Palm" + s, span, off, rgb(col), mat, rows=5, bulge=.002, flare=-.004)
            if straps:
                for t in (.25, .72):
                    c = span[0] + (span[1] - span[0]) * t
                    self.cuff("Fore" + s, "Palm" + s, (c - .035, c + .035), .0045, rgb(STRAP) * .8, rows=2, n=16)

    def pauldrons(self, mat="metal", col=STEEL, lames=3, size=1.0, trim=None):
        cast = Cast(self.parts)
        for s, sx in (("+", 1), ("-", -1)):
            down = unit(J["Fore" + s] - np.array([sx * self.shoulder, 1.24, -.012]))
            c = np.array([sx * (self.shoulder - .004), 1.205, -.012])
            z = np.array([0, 0, 1.])
            up = unit(np.cross(z, down)); up = up * np.sign(up[1])
            for i in reversed(range(lames)):
                n, rows = 18, 6
                P = np.zeros((rows, n, 3))
                a0, a1 = -.62 + i * .42, .28 + i * .42        # sweep from the neck side down the arm
                for r_ in range(rows):
                    e = a0 + (a1 - a0) * r_ / (rows - 1)
                    for k in range(n):
                        h = (k / (n - 1) - .5) * 2 * (1.38 - .10 * i)
                        d = unit((up * np.cos(e) + down * np.sin(e)) * np.cos(h) + z * np.sin(h))
                        P[r_, k] = c + d * (np.clip(cast.outer(c, d, .3, .07), .060, .105) * size + .012 + .0045 * (lames - i) + .004 * np.sin(np.pi * r_ / (rows - 1)))
                for _ in range(4):
                    Q = P.copy()
                    Q[1:-1] = P[1:-1] * .5 + (P[:-2] + P[2:]) * .25
                    P = Q.copy()
                    P[:, 1:-1] = Q[:, 1:-1] * .5 + (Q[:, :-2] + Q[:, 2:]) * .25
                q = P.reshape(-1, 3)
                b = grid(P, bone("Chest", len(q)) * (.62 - .16 * i) + bone("Arm" + s, len(q)) * (.38 + .16 * i), mat, rgb(col) * (1.04 - .05 * i))
                if (b.normals() * (q - c)).sum() < 0:
                    b.f = b.f[:, ::-1]
                if trim:
                    b = self.stripe(b, np.repeat(np.arange(rows), n) - (rows - 1.7), trim)
                self.add(b.rim(.008))

    def cloak(self, col="5c3b34", hem=.36, wide=1.95, trim=None, ripples=7, mat="base", seed=3, out=.0, lining=None, clasp=BRASS, start=0.0, clear=0.0):
        """Back cape: over the shoulders, then hanging free."""
        n, rows = 37, 15
        a = np.linspace(-1, 1, n)
        cast = self.below()
        r = RNG(seed); ph = r.uniform(0, 6.28, 3)
        P = np.zeros((rows, n, 3))
        for i in range(rows):
            t = i / (rows - 1)
            for k, u in enumerate(a):
                th = np.pi + u * wide * (.92 if t < .3 else 1.0 - .10 * t)
                if t <= .25:
                    q = t / .25
                    rx, rz = .072 + (.205 - .072) * q, .078 + (.118 - .078) * q
                    y = 1.342 - .105 * q ** 1.7
                else:
                    q = (t - .25) / .75
                    rx = .222 + .040 * q - .03 * np.sin(np.pi * q)
                    rz = .135 + .105 * q ** .8 + out
                    y = 1.225 + (hem - 1.225) * q
                    f = np.sin(u * ripples * 1.7 + ph[0]) + .5 * np.sin(u * ripples * 3.1 + ph[1])
                    rz += .021 * f * q ** .7
                    rx += .008 * f * q
                P[i, k] = (np.sin(th) * rx, y + (.012 * np.sin(u * 5 + ph[2]) * t if t > .5 else 0), np.cos(th) * rz - .012)
        # Stay outside the clothes and the upper arms.
        for i in range(rows):
            for k in range(n):
                q = P[i, k]
                if q[1] > 1.18:
                    o = np.array([q[0] * .55, 1.10, -.01])
                    d = unit(q - o)
                    need = cast.outer(o, d, .5) + .011
                    if np.linalg.norm(q - o) < need:
                        P[i, k] = o + d * need
                else:
                    o = np.array([q[0] * .8, q[1], 0])
                    hit = cast.outer(o, (0, 0, -1), .4)
                    if q[2] < 0 and hit < .28:
                        P[i, k][2] = min(q[2], -hit - .012)
        for _ in range(3):
            P[1:-1, 1:-1] = P[1:-1, 1:-1] * .5 + (P[:-2, 1:-1] + P[2:, 1:-1] + P[1:-1, :-2] + P[1:-1, 2:]) * .125
        P[:9] = push_out(P[:9], cast, .010, floor=1.08)
        if clear:       # hang free of a wide skirt on every side
            need = np.zeros((rows, n))
            skirts = Cast([p for p in self.parts if getattr(p, "hang", "") == "skirt"])
            for i, k in np.ndindex(rows, n):
                q = P[i, k]
                if q[1] < .84:
                    r = np.hypot(q[0], q[2])
                    need[i, k] = max(skirts.outer((0, q[1], 0), (q[0] / r, 0, q[2] / r), .5) + clear - r, 0)
            for _ in range(3):
                need = np.maximum(need, (np.roll(need, 1, 1) + np.roll(need, -1, 1)) / 2)
                need[1:] = np.maximum(need[1:], need[:-1] * .92)
            r = np.hypot(P[..., 0], P[..., 2])[..., None]
            P[..., [0, 2]] *= 1 + need[..., None] / r
        q = P.reshape(-1, 3)
        w = np.zeros((len(q), len(BONES)))
        k = smooth(1.12, .62, q[:, 1])
        w[:, BI["Chest"]] = 1 - .55 * k
        w[:, BI["Pelvis"]] = .55 * k
        p = grid(P, w, mat, rgb(col))
        if ((p.normals()[len(q) // 2]) * (0, 0, -1)).sum() < 0:
            p.f = p.f[:, ::-1]
        if trim:
            v = np.repeat(np.arange(rows), n) / (rows - 1)
            uu = np.abs(np.tile(a, rows))
            p = self.stripe(p, np.maximum(v - .955, uu - .955), trim)
        back = p.copy()
        back.pos = back.pos - back.normals() * .006
        back.f = back.f[:, ::-1]
        back.paint(rgb(lining) if lining else rgb(col) * .62)
        self.add(p, back)
        # Joined edge
        e = p.border()
        off = len(p.pos)
        edge = Part(np.r_[p.pos, back.pos], [[y, x, x + off, y + off] for x, y in e], np.r_[p.w, back.w], mat, np.r_[p.col, back.col])
        self.add(edge)
        for q in (p, back, edge):
            q.hang = "cloak"
        if clasp:
            for sx in (-1, 1):
                z = cast.outer((sx * .062, 1.265, 0), (0, 0, 1), .4)
                self.add(ball((sx * .062, 1.268, z + .010), (.015, .015, .008), bone("Chest"), "metal", rgb(clasp), 10, 7))
            zz = cast.outer((0, 1.245, 0), (0, 0, 1), .4)
            pts = [(-.062, 1.264, cast.outer((-.062, 1.264, 0), (0, 0, 1), .4) + .008), (0, 1.243, zz + .009), (.062, 1.264, cast.outer((.062, 1.264, 0), (0, 0, 1), .4) + .008)]
            self.add(tube(pts, .0038, bone("Chest"), "metal", rgb(clasp) * .8, 5))

    def mantle(self, col, hem=1.13, mat="cloth", trim=None, off=.012, dag=0, n=52, top=1.352, seed=0):
        """Shoulder cape or cowl around the whole body."""
        cast = self.below()
        a = np.arange(n) / n * 2 * np.pi
        rows = 10
        P = []
        for i in range(rows):
            t = i / (rows - 1)
            ring = []
            for k, th in enumerate(a):
                h = hem - (.020 * abs(((k * dag / n) % 1) - .5) * 2 if dag else 0)
                el = 1.42 - 1.75 * t ** .85     # sweep from the neck to the side
                d = np.array([np.sin(th) * np.cos(el), np.sin(el), np.cos(th) * np.cos(el)])
                o = np.array([np.sin(th) * .10 * t, 1.17 + .0 * t, np.cos(th) * .02 - .01])
                r = cast.outer(o, d, .45, .1)
                q = o + d * (min(r, .24) + off)
                if t == 0 or q[1] > top:
                    q = np.array([np.sin(th) * .072, top, np.cos(th) * .074 + .0])
                q[1] = max(q[1], h)
                ring.append(q)
            P.append(ring)
        P = np.array(P)
        for _ in range(4):
            Q = P.copy()
            Q[1:-1] = P[1:-1] * .5 + (P[:-2] + P[2:] + np.roll(P, 1, 1)[1:-1] + np.roll(P, -1, 1)[1:-1]) * .125
            Q[-1] = P[-1] * .5 + (np.roll(P[-1], 1, 0) + np.roll(P[-1], -1, 0)) * .25
            P = Q
        P = push_out(P, cast, off * .9)
        q = P.reshape(-1, 3)
        q[:, [0, 2]] *= 1 + (.012 +.022 * np.sin(np.tile(a, rows) * 8 + seed) * np.repeat(np.linspace(0, 1, rows), n))[:, None]
        w = bone("Chest", len(q))
        arm = smooth(.17, .30, np.abs(q[:, 0])) * .45
        for s, sx in (("+", 1), ("-", -1)):
            m = arm * (q[:, 0] * sx > 0)
            w[:, BI["Arm" + s]] += m
            w[:, BI["Chest"]] -= m
        p = grid(q.reshape(P.shape), w, mat, rgb(col), True)
        nrm = p.normals()
        if (nrm * (q - (0, 1.1, 0))).sum() < 0:
            p.f = p.f[:, ::-1]
        if trim:
            p = self.stripe(p, np.repeat(np.arange(rows), n) - (rows - 1.6), trim)
        return self.add(p.rim(.009))

    # -- head gear --------------------------------------------------------
    def hairline(self, q, line=0.0):
        """How far a point lies above the lower edge of the hair."""
        c, front = self.brow, self.brow[1] + .066 + line
        a = np.arctan2(np.abs(q[:, 0]), q[:, 2] - self.cz)
        return q[:, 1] - np.interp(a, [0, .55, .95, 1.25, 1.6, 2.1, 3.15], [front, front - .008, c[1] + .022 + line * .3, c[1] - .008, c[1] + .012, c[1] - .035, c[1] - .078])

    def scalp(self, off=.004, col=HAIR, line=0.0, mat="hair", ears=True, thick=0.0):
        """Skin-tight cap under the hair. line lowers or raises the hairline."""
        p = self.head.copy()
        c = self.brow
        p = p.clip(self.hairline(p.pos, line))
        n = p.normals()
        # The ears must stay out of the cap.
        p = p.clip(lambda P: .5 * (.0835 - np.abs(P[:, 0])) + 1.0 * (np.linalg.norm((P[:, 1:] - (c[1] - .012, .0)) , axis=1) > .036)) if ears else p
        p.relax(3)
        p.inflate(off + thick)
        # Smoothing pulls the cap in, so lift it where the scalp would show through.
        o = np.array([0, 1.50, self.cz])
        for i, q in enumerate(p.pos):
            d, need = np.linalg.norm(q - o), self.skull.outer(o, q - o, .4) + (off + thick) * .8
            if d < need < d + .02:
                p.pos[i] = o + (q - o) / d * need
        p.mat = mat
        p.paint(rgb(col) * .85)
        p.uv = np.stack([np.arctan2(p.pos[:, 0], p.pos[:, 2]) * .6, p.pos[:, 1] / .16], 1)
        return self.add(p)

    def hair(self, style, col=HAIR):
        r = RNG(style * 7 + 3 + (100 if self.female else 0))
        bw, c, cy = bone("Head"), np.array([0, 1.50, self.cz]), self.brow[1]
        col = rgb(col)
        if style == 4:
            q = self.skin.pos
            az = np.abs(np.arctan2(q[:, 0], q[:, 2] - self.cz))
            edge = np.interp(az, [0, .6, 1.0, 1.35, 1.75, 2.2, 3.15], np.array([.070, .060, .030, .012, .020, -.030, -.070]) + self.brow[1])
            ear = np.linalg.norm(q[:, 1:] - (self.brow[1] - .012, self.cz - .01), axis=1) * 1.0
            self.skin.paint(rgb(SKIN) * (.66, .65, .67), smooth(0, .016, q[:, 1] - edge) * np.maximum(smooth(.030, .042, ear), np.abs(q[:, 0]) < .070) * .75)
            return
        cap = self.scalp(.007, HAIR, line=.004)
        guide = Cast([self.head, cap])
        crown = np.array([.010, 1.64, self.cz - .035])

        def roots(n, lo=0, hi=np.pi, amin=0, edge=.004):
            """n even points over the whole scalp, down to the hairline. lo and hi: angle from the crown."""
            def spread(total):
                k = np.arange(total)
                u, th = 1 - 2 * (k + .5) / total, k * np.pi * (3 - 5 ** .5)
                D = np.stack([np.sin(th) * np.sqrt(1 - u * u), u, np.cos(th) * np.sqrt(1 - u * u)], 1)
                el, az = np.arccos(u), np.abs(np.arctan2(D[:, 0], D[:, 2]))
                D = D[(el >= lo) & (el < hi) & (az >= amin)]
                P = surf(D)
                ear = np.linalg.norm(P[:, 1:] - (self.brow[1] - .012, 0), axis=1) < .042
                return D[(self.hairline(P, .004) > edge) & ~(ear & (np.abs(P[:, 0]) > .06))]
            out = spread(int(1000 * n / len(spread(1000))))
            r.shuffle(out)
            return out
        surf = lambda D: np.array([c + d * (guide.outer(c, d, .4) - .004) for d in D])
        comb = lambda P, D, v: np.array([unit(v(p, d) - d * ((v(p, d)) @ d) + d * .18) for p, d in zip(P, D)])
        fem = self.female
        if style == 0:      # short; women get a bob
            if fem:
                D = roots(170); P = surf(D)
                d = comb(P, D, lambda p, q: unit(p - crown) * (1, .3, 1) + (0, -.9, 0))
                self.curtain(col, 1.375, 1.75, seed=1)
                L = np.interp(P[:, 1], [1.42, 1.61], [.065, .185])
                L = np.where((np.abs(np.arctan2(P[:, 0], P[:, 2])) < .75), np.interp(self.hairline(P), [.01, .06], [.030, .070]), L)
                ls = locks(P, d, L, .0145, bw, col, 7, 4, .42, .5, guide, 1, .003, hug=True)
            else:
                D = roots(240); P = surf(D)
                d = comb(P, D, lambda p, q: unit(p - crown) * (1, .5, 1) + np.array([.25, -.1, .25 * (p[2] > .02)]) + r.normal(size=3) * .18)
                ls = locks(P, d, np.interp(P[:, 1], [1.44, 1.6], [.028, .062]), .0135, bw, col, 4, 4, .5, .25, guide, 2, .002)
        elif style == 1:    # swept back, women pin it into a bun
            D = roots(210); P = surf(D)
            d = comb(P, D, lambda p, q: np.array([p[0] * 1.2, .10 if p[2] > .03 else -.35, -1]))
            ls = locks(P, d, np.interp(P[:, 2], [-.08, .10], [.05, .13]), .0155, bw, col, 6, 4, .45, .30, guide, 3, .003, hug=True)
            if fem:
                b = np.array([0, 1.535, self.cz - .135])
                self.add(*[self._uv(ball(b, (.044, .041, .038), bw, "hair", col * .9, 14, 9))])
                for k in range(16):
                    t = np.linspace(0, 1, 7)
                    a0 = k / 16 * 6.28
                    pth = [b + rot((0, 0, 1), a0 + x * 1.9) @ np.array([.046 * np.sin(np.pi * (.12 + .8 * x)), 0, 0]) + (0, 0, .040 * -np.cos(np.pi * (.12 + .8 * x)) * -1) for x in t]
                    self.add(self._uv(tube(pth, [.006, .011, .013, .013, .012, .010, .005], bw, "hair", col * r.uniform(.88, 1.15), 5, .5, (0, 0, 1))))
                self.add(tube([b + (.024 * np.cos(x), .022 * np.sin(x), .034) for x in np.linspace(0, 6.28, 12)], .006, bw, "base", rgb("8c3b32"), 5))
        elif style == 2:    # curls
            D = roots(270 if fem else 290, edge=.010); P = surf(D)
            ls = []
            for k, (p, q) in enumerate(zip(P, D)):
                R0 = r.uniform(.010, .0145) * (1.25 if fem else 1)
                turn = r.uniform(0, 6.28); R0 *= 1.15
                t1 = unit(np.cross(q, r.normal(size=3))); t2 = np.cross(q, t1)
                x = np.linspace(0, 1, 6)
                pth = [p + q * (.004 + .016 * s * (1.5 if fem else 1)) + R0 * (np.cos(turn + 6.0 * s) * t1 + np.sin(turn + 6.0 * s) * t2) * (1 - .35 * s) + (0, -.012 * s, 0) for s in x]
                ls.append(self._uv(tube(pth, np.array([.5, .9, 1, 1, .8, .3]) * .0105, bw, "hair", col * r.uniform(.84, 1.2), 4, .8, q)))
            if fem:
                D = roots(70, 1.0, 1.9, .9); P = surf(D)
                d = comb(P, D, lambda p, q: q * (1, 0, 1) + (0, -1, 0))
                ls += locks(P, d, .12, .015, bw, col, 7, 4, .8, .5, guide, 8, .012, hug=True)
        else:               # long
            D = roots(170); P = surf(D)
            part = np.sign(P[:, 0] + .02)
            az = np.abs(np.arctan2(P[:, 0], P[:, 2]))
            d = comb(P, D, lambda p, q: np.array([1.1 * np.sign(p[0] + .02), -.30, -.70]) if p[2] > -.03 else np.array([p[0] * 2, -1.2, -.6]))
            self.curtain(col, 1.350, 1.72, .12, seed=2)      # ends above the shoulders, which would cut through it
            L = np.interp(P[:, 1], [1.42, 1.61], [.14, .30]) * (1.15 if fem else .92)
            ls = locks(P, d, L, .0150, bw, col, 9, 4, .42, .5, guide, 4, .004, hug=True)
        if ls:
            h = merge(ls)
            # Long strands lie on the back and follow the chest a little.
            q = h.pos
            low = smooth(1.40, 1.28, q[:, 1])
            if low.max() > 0:
                q[:, 2] -= low * .022 * (q[:, 2] < .0)
                self.over_back(q, .012)
                # The ends behind the shoulders stop with the curtain.
                q[:, 1] = np.where((q[:, 2] < 0) & (q[:, 1] < 1.36), 1.36 - (1.36 - q[:, 1]) * .12, q[:, 1])
                h.w = bone("Head", len(q)) * (1 - .55 * low)[:, None] + bone("Chest", len(q)) * (.55 * low)[:, None]
            self.add(h)

    def below(self, y=1.335):
        """Everything worn under the chin, so capes never catch on the head."""
        out = []
        for p in self.parts:
            if p.pos[:, 1].min() < y and p.mat not in ("hair", "eye"):
                out.append(p.clip(lambda P: y - P[:, 1]) if p.pos[:, 1].max() > y else p)
        return Cast(out)

    def over_back(self, q, off):
        """Long hair lies on the shoulders and the back, also when the hero takes the clothes off."""
        k = q[:, 1] < 1.36
        q[k] = push_out(q[k], self.nude, off, .09)

    def curtain(self, col, low, spread, taper=.0, seed=0):
        """Solid mass of long hair behind the face, under the loose strands."""
        n, rows = 41, 12
        body = Cast([p for p in self.parts if p.mat not in ("hair", "eye")])
        a = np.linspace(-1, 1, n)
        P = np.zeros((rows, n, 3))
        for i in range(rows):
            t = i / (rows - 1)
            y = 1.565 + (low - 1.565) * t
            for k, u in enumerate(a):
                th = np.pi + u * spread * (1 - taper * t)
                rad = self.head_radius(max(y, 1.44), th) if y > 1.40 else 0
                back = body.outer((0, y, self.cz - .02), (np.sin(th), 0, np.cos(th)), .3, .05) if y < 1.40 else 0
                rad = max(min(rad, .118), min(back, .17), .098 - .010 * t) + .012
                rad -= .016 * (1 - smooth(0, .25, t))      # the upper edge stays under the strands
                rad += .0045 * np.sin(u * 23 + seed) + .003 * np.sin(u * 51 + 2 * seed)
                yy = y + (.010 * np.sin(u * 17 + seed) + .012 * np.sin(u * 31)) * t ** 3
                P[i, k] = (np.sin(th) * rad, yy, np.cos(th) * rad + self.cz)
        for _ in range(3):
            P[1:-1] = P[1:-1] * .5 + (P[:-2] + P[2:]) * .25
        q = P.reshape(-1, 3)
        lo = smooth(1.40, 1.28, q[:, 1])[:, None]
        p = grid(P, bone("Head", len(q)) * (1 - .55 * lo) + bone("Chest", len(q)) * .55 * lo, "hair", col)
        if (p.normals() * (q - (0, 1.45, self.cz))).sum() < 0:
            p.f = p.f[:, ::-1]
        p.paint(col * .82)
        p.col *= (1 + .16 * np.sin(np.tile(a, rows) * 23 + seed))[:, None]
        p.uv = np.stack([np.tile(a, rows) * 1.6, np.repeat(np.linspace(0, 1.6, rows), n)], 1)
        # The far side of the sheet is seen from the front, past the jaw.
        inner = p.copy()
        inner.f = inner.f[:, ::-1]
        self.add(p.rim(.012), inner)

    def _uv(self, p):
        p.uv = np.stack([np.arctan2(p.pos[:, 0], p.pos[:, 2]) * .6, p.pos[:, 1] / .16], 1)
        return p

    def beard(self, length=.05, col=HAIR, full=True, seed=1, moustache=True, braid=False):
        r = RNG(seed)
        self.bearded = True
        m, bw = self.mouth, bone("Head")
        p = self.skin.copy()
        q = p.pos
        jaw = self.nude
        az = np.abs(np.arctan2(q[:, 0], q[:, 2] - .0))
        top = np.interp(az, [0, .28, .5, 1.0, 1.35], [m[1] - .014, m[1] - .010, m[1] + .010, m[1] + .030, m[1] + .055])
        d = np.minimum(top - q[:, 1], (1.22 - az) * .06)
        d = np.minimum(d, q[:, 1] - (m[1] - .075))
        d = np.minimum(d, .076 - np.abs(q[:, 0]))       # not on the ears
        base = p.clip(d)
        base.inflate(.005).paint(rgb(col) * .8)
        base.mat = "hair"
        base = self._uv(base)
        self.add(base)
        pts, dirs, L = [], [], []
        n = base.normals()
        ids = np.arange(len(base.pos)); r.shuffle(ids)
        chosen = []
        for i in ids:
            if len(chosen) > 62:
                break
            if all(np.linalg.norm(base.pos[i] - base.pos[j]) > .0105 for j in chosen):
                chosen.append(i)
        for i in chosen:
            a = abs(np.arctan2(base.pos[i][0], base.pos[i][2]))
            pts.append(base.pos[i] - n[i] * .003)
            dirs.append(n[i] * .55 + np.array([-base.pos[i][0] * 4 * (length > .05), -1, .1]))
            L.append(length * np.interp(a, [0, .5, 1.2], [1, .75, .25]) * r.uniform(.8, 1.15))
        self.add(merge(locks(pts, dirs, np.array(L), .0118, bw, rgb(col), 4, 4, .55, .25, None, seed, .002)))
        if moustache:
            for sx in (-1, 1):
                for k in range(3):
                    y = m[1] + .0095 - k * .002
                    path = []
                    for t in np.linspace(0, 1, 6):
                        x = sx * .036 * t
                        yy = y - .022 * t ** 2 - k * .001
                        z = self.skull.outer((x * .4, yy, 0), (x * .6, 0, .12), .4, .1)
                        path.append(np.array([x * .4, yy, 0]) + unit((x * .6, 0, .12)) * (z + .003 + .001 * k))
                    self.add(self._uv(tube(path, np.array([.6, 1, 1, .85, .6, .2]) * .0058, bw, "hair", rgb(col) * (.9 + .1 * k), 5, .7, (0, 0, 1))))
        if braid:
            y0 = m[1] - .035 - length * .6
            for k in range(4):
                self.add(self._uv(ball((0, y0 - k * .017, .092 - .003 * k), (.013 - .0015 * k, .012, .012), bw, "hair", rgb(col) * (1.05 - .05 * k), 8, 6)))
            self.add(tube([(0, y0 - .062, .083), (0, y0 - .072, .083)], .009, bw, "metal", rgb(BRASS), 8))

    def dome(self, y0, top, pad, col, mat="metal", point=0.0, n=28, rows=9, tilt=0.0, wave=0.0, z=0.0):
        """Cap or helmet that follows the skull."""
        a = np.arange(n) / n * 2 * np.pi
        z = z + self.cz + .004
        c = np.array([0, y0, -.004 + z])
        r = np.array([self.head_radius(y0 + .012, k) for k in a])
        r = np.minimum(soften(r, 3), .135) + pad
        P = []
        for i in range(rows):
            t = i / (rows - 1) * .985
            s = np.cos(t * np.pi / 2) ** (.82 - .18 * point) * (1 - point * t * .35)
            h = np.sin(t * np.pi / 2) ** (1 + point * .5)
            ring = np.stack([np.sin(a) * r * s, np.full(n, y0 + (top - y0) * h), np.cos(a) * r * s - .004 + z - .010 * h], 1)
            ring[:, 1] += tilt * ring[:, 2]
            P.append(ring)
        P = np.array(P)
        if wave:
            P[:, :, 1] += wave * np.sin(np.arange(n) / n * 6.28 * 3 + 1) * np.linspace(0, 1, rows)[:, None]
        p = grid(P, bone("Head"), mat, rgb(col), True)
        k = len(p.pos)
        p.f = np.r_[p.f, [[(rows - 1) * n, (rows - 1) * n + i, (rows - 1) * n + i + 1] for i in range(1, n - 1)]]
        if (p.normals() * (p.pos - c)).sum() < 0:
            p.f = p.f[:, ::-1]
        self.dome_ring = P[0]
        keep = []
        for h in self.parts:
            if h.mat == "hair" and len(h.f) > 90:
                h = h.clip(lambda Q: y0 + tilt * Q[:, 2] + .012 - Q[:, 1])
            if len(h.f):
                keep.append(h)
        self.parts = keep
        return self.add(p.rim(.008))

    def head_radius(self, y, a):
        return self.skull.outer((0, y, self.cz), (np.sin(a), 0, np.cos(a)), .3, .08)

    def band(self, P, r, col, mat="metal", flat=.55, w=None):
        """Closed strip along a ring of points."""
        P = np.asarray(P); n = len(P)
        c = P.mean(0)
        t = unit(np.roll(P, -1, 0) - np.roll(P, 1, 0))
        o = unit((P - c) * (1, 0, 1)); u = np.cross(t, o)
        k = np.arange(8) / 8 * 2 * np.pi
        rows = np.array([P + (np.cos(x) * r * flat) * o + (np.sin(x) * r) * u for x in k] )
        rows = np.concatenate([rows, rows[:1]])
        p = grid(rows, bone("Head") if w is None else w, mat, rgb(col), True)
        if (p.normals() * (p.pos - np.tile(P, (len(rows), 1)))).sum() < 0:
            p.f = p.f[:, ::-1]
        return self.add(p)

    def helmet(self, col=STEEL, trim=BRASS, nasal=True, aventail=True, crest=None, point=.55, cheeks=False):
        y0 = self.brow[1] + .032
        self.dome(y0, 1.668, .013, col, "metal", point)
        ring = self.dome_ring.copy()
        self.band(ring + (0, .006, 0), .0115, trim, "metal", .35)
        for k in range(4):      # ribs
            a = k * np.pi / 2 + np.pi / 4 * 0
            path = []
            for t in np.linspace(.05, .97, 8):
                s = np.cos(t * np.pi / 2) ** (.82 - .18 * point) * (1 - point * t * .35)
                h = np.sin(t * np.pi / 2) ** (1 + point * .5)
                i = int(round(a / 6.2832 * len(ring))) % len(ring)
                path.append(np.array([ring[i][0] * s, y0 + (1.668 - y0) * h, (ring[i][2] - self.cz) * s + self.cz - .010 * h]) + unit((np.sin(a), .3, np.cos(a))) * .001)
            self.add(tube(path, .0075, bone("Head"), "metal", rgb(trim), 6, .45, (np.sin(a), 0.01, np.cos(a))))
        self.add(ball((0, 1.668, self.cz - .010), (.010, .013, .010), bone("Head"), "metal", rgb(trim), 10, 6))
        if nasal:
            z = ring[0][2]
            tip = self.skull.outer((0, y0 - .062, 0), (0, 0, 1), .3, .1)
            self.add(tube([(0, y0 + .008, z + .001), (0, y0 - .030, max(z, self.brow[2] + .030) + .002), (0, y0 - .060, tip + .008)], [.012, .0095, .012], bone("Head"), "metal", rgb(col) * .95, 6, .32, (0, 0, 1)))
        if aventail:
            self.aventail(y0 + .004, 1.255 if aventail is True else aventail)
        if crest:
            pts = [(0, 1.675, -.012), (0, 1.705, -.020), (0, 1.735, -.045), (0, 1.735, -.085), (0, 1.705, -.125), (0, 1.655, -.150)]
            for k, o in enumerate((-.012, 0, .012)):
                q = np.array(pts) + (o, -.004 * abs(k - 1), 0)
                self.add(self._uv(tube(q, [.006, .015, .020, .020, .015, .004], bone("Head"), "base", rgb(crest) * (.88 + .12 * k), 6, .8, (1, 0, 0))))

    def aventail(self, y0, hem=1.255, col="7d868b", mat="mail", open_=.62):
        """Mail curtain from the helmet to the shoulders with an opening for the face."""
        cast = Cast(self.parts)
        n, rows = 57, 14
        a = np.linspace(-np.pi, np.pi, n)
        P = np.zeros((rows, n, 3))
        for i in range(rows):
            t = i / (rows - 1)
            for k, x in enumerate(a):
                th = np.pi + x * 1.0
                h = 1.0
                y = y0 + (hem - y0) * t
                d = np.array([np.sin(th), 0, np.cos(th)])
                r = self.skull.outer((0, max(y, 1.40), self.cz), d, .3, .09) if y > 1.36 else 0
                r2 = cast.outer((0, y, self.cz), d, .22, .06) if y < 1.36 else 0
                r = np.clip(max(r, r2, .088), 0, .165 if y < 1.33 else .135) + .010
                P[i, k] = d * r + (0, y, self.cz * smooth(1.27, 1.42, y))
        for _ in range(5):
            P[1:-1] = P[1:-1] * .5 + (P[:-2] + P[2:]) * .25
            P[:, 1:-1] = P[:, 1:-1] * .5 + (P[:, :-2] + P[:, 2:]) * .25
        # The mail goes around a shaven chin and turns with it. A beard hangs over the mail.
        q = P.reshape(-1, 3)
        shaven = not getattr(self, "bearded", False)
        for i in np.nonzero((q[:, 2] > .03) & (q[:, 1] > 1.31) & (q[:, 1] < 1.44) & shaven)[0]:
            o = np.array([0, q[i, 1], self.cz])
            d, need = np.linalg.norm(q[i] - o), self.skull.outer(o, q[i] - o, .3) + .013
            if d < need:
                q[i] = o + (q[i] - o) / d * need
        low = smooth(1.40, 1.30, q[:, 1] + .5 * shaven * np.maximum(q[:, 2], 0))[:, None]
        w = bone("Head", len(q)) * (1 - low) + bone("Chest", len(q)) * low
        p = grid(P, w, mat, rgb(col))
        if (p.normals() * (q * (1, 0, 1))).sum() < 0:
            p.f = p.f[:, ::-1]
        # Face opening
        m = (self.mouth[1] + self.brow[1]) / 2 + .006
        d = lambda Q: np.where(Q[:, 2] > 0, np.sqrt((Q[:, 0] / .062) ** 2 + ((Q[:, 1] - m) / .066) ** 2) - 1, 1)
        p = p.clip(d)
        return self.add(p.rim(.006))

    def hood(self, col, trim=None, tail=True, mat="base", down=0.0, mask=None):
        """Raised hood with a peak and an oval face opening."""
        n, rows = 36, 14
        c = np.array([0, 1.500, self.cz - .010])
        ax = unit(np.array([0, -.16, 1.]))           # opening direction
        x = np.array([1., 0, 0]); u = np.cross(ax, x)
        a = np.arange(n) / n * 2 * np.pi
        P = np.zeros((rows, n, 3))
        for i in range(rows):
            t = i / (rows - 1)
            el = .96 + (np.pi - .96) * t             # from the opening to the back
            for k, th in enumerate(a):
                d = ax * np.cos(el) + (x * np.sin(th) + u * np.cos(th)) * np.sin(el)
                low = max(0, -d[1])
                r = max(self.skull.outer(c, d, .3, .09), .085)
                r = min(r, .125 + .06 * low) + .017 + .012 * max(0, d[1]) + .016 * max(0, -d[2]) * max(0, d[1] + .5)
                P[i, k] = c + d * r
        for _ in range(5):
            Q = P.copy()
            Q[1:-1] = P[1:-1] * .5 + (P[:-2] + P[2:]) * .25
            P = Q * .5 + (np.roll(Q, 1, 1) + np.roll(Q, -1, 1)) * .25
        P[-1] = P[-1].mean(0)
        P[0] += ax * .012                            # brim
        q = P.reshape(-1, 3)
        fold = folds(q, .0032, self.seed + 21, 40)
        q += unit(q - c) * (fold * np.repeat(np.linspace(0, 1, rows), n))[:, None]
        if tail:
            back = np.exp(-(np.linalg.norm((q - (0, 1.60, self.cz - .125)) * (1, 1, 1), axis=1) / .045) ** 2)
            q += back[:, None] * np.array([0, .010, -.045])
        lo = smooth(1.42, 1.34, q[:, 1])[:, None]
        p = grid(q.reshape(P.shape), bone("Head", len(q)) * (1 - lo * .6) + bone("Chest", len(q)) * lo * .6, mat, rgb(col), True)
        if (p.normals() * (q - c)).sum() < 0:
            p.f = p.f[:, ::-1]
        if trim:
            p = self.stripe(p, .8 - np.repeat(np.arange(rows), n), trim)
        # Dark inside so the depth reads from far away.
        p = p.rim(.014, None)
        self.add(p)
        if mask:
            f = self.skin.copy()
            m = self.mouth
            top = m[1] + .030
            f = f.clip(lambda Q: np.minimum(top + .010 * np.exp(-(Q[:, 0] / .012) ** 2) - Q[:, 1], np.minimum(Q[:, 2] + .03, Q[:, 1] - 1.33)))
            f.relax(6).inflate(.008).inflate(folds(f.pos, .0022, 4, 90))
            f.mat = "cloth" if mat == "cloth" else "base"
            f.paint(rgb(mask))
            self.add(f.rim(.006))

    def brim(self, y, inner, outer, col, mat="base", droop=.012, n=36, wave=.006):
        a = np.arange(n) / n * 2 * np.pi
        P = []
        for t in np.linspace(0, 1, 5):
            r = inner + (outer - inner) * t
            P.append(np.stack([np.sin(a) * r, y - droop * t ** 1.5 + wave * np.sin(a * 3 + .7) * t, np.cos(a) * r * 1.10 + self.cz], 1))
        p = grid(np.array(P), bone("Head"), mat, rgb(col), True)
        if p.normals()[0][1] < 0:
            p.f = p.f[:, ::-1]
        q = p.copy(); q.pos = q.pos - (0, .006, 0); q.f = q.f[:, ::-1]; q.paint(rgb(col) * .6)
        self.add(p, q)
        e = np.array(P[-1])
        self.band(e - (0, .003, 0), .0042, col, mat, 1)

    def strap(self, a, b, width, col, side, mat="base", layers=None, n=14):
        """Baldric over a shoulder. a, b are angles around the trunk, front only and mirrored behind."""
        cast = Cast(self.parts if layers is None else layers)
        path = []
        s = side
        for t in np.linspace(0, 1, n * 2):
            ang = t * 2 * np.pi
            # Tilted ellipse from one shoulder to the opposite hip.
            u = np.array([s * .62, .78, 0]) * np.cos(ang) + np.array([0, 0, 1]) * np.sin(ang)
            o = np.array([-s * .018, 1.045, -.005])
            r = cast.outer(o, u, .5, .15)
            path.append(o + unit(u) * (min(r, .27) + .004))
        P = np.array(path[:-1])
        for _ in range(2):
            P = P * .5 + (np.roll(P, 1, 0) + np.roll(P, -1, 0)) * .25
        t = unit(np.roll(P, -1, 0) - np.roll(P, 1, 0))
        o = unit(P - P.mean(0)); v = np.cross(t, o)
        rows = np.array([P + v * width * k + o * h for k, h in ((-.5, -.002), (-.45, .005), (.45, .005), (.5, -.002))])
        q = rows.reshape(-1, 3)
        p = grid(rows, trunk_weights(q), mat, rgb(col), True)
        if (p.normals() * np.tile(o, (4, 1))).sum() < 0:
            p.f = p.f[:, ::-1]
        return self.add(p)

    def quiver(self, col=LEATHER, arrows=7):
        a, b = np.array([-.085, .93, -.185]), np.array([.075, 1.30, -.175])
        w = bone("Chest")
        d = unit(b - a)
        self.add(tube([a, a + d * .02, (a + b) / 2, b - d * .01, b], [.030, .037, .040, .045, .045], w, "base", rgb(col), 12, .8))
        for t in (.08, .55, .93):
            c = a + (b - a) * t
            self.add(tube([c - d * .010, c + d * .010], .0475, w, "base", rgb(STRAP), 12, .8))
        r = RNG(2)
        s1 = unit(np.cross(d, (0, 0, 1))); s2 = np.cross(d, s1)
        for k in range(arrows):
            o = b + s1 * r.uniform(-.026, .026) + s2 * r.uniform(-.018, .018)
            tip = o + d * r.uniform(.11, .15) + s1 * r.uniform(-.01, .01)
            self.add(tube([o - d * .05, tip], .0028, w, "base", rgb("b89766"), 5))
            for v in (s1, unit(s1 * -.5 + s2 * .86), unit(s1 * -.5 - s2 * .86)):
                q = [tip - d * .042, tip - d * .032 + v * .011, tip - d * .004 + v * .010, tip - d * .001]
                f = Part(q + [x + np.cross(v, d) * .0012 for x in q], [[0, 1, 2, 3], [7, 6, 5, 4]], w, "base", rgb("e8e0cc" if k % 3 else "a5483a"))
                self.add(f)


def simplify(p, target):
    """Quadric decimation that keeps weights and paint from the nearest source vertex."""
    import bpy
    if len(p.f) <= target:
        return p
    me = bpy.data.meshes.new("m")
    me.from_pydata(p.pos.tolist(), [], p.f.tolist())
    o = bpy.data.objects.new("o", me)
    bpy.context.scene.collection.objects.link(o)
    m = o.modifiers.new("d", "DECIMATE"); m.ratio = target / len(p.f); m.use_symmetry = False
    e = o.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    pos = np.array([v.co[:] for v in e.vertices])
    e.calc_loop_triangles()
    f = np.array([t.vertices[:] for t in e.loop_triangles])
    bpy.data.objects.remove(o)
    _, i = cKDTree(p.pos).query(pos, k=1)
    q = Part(pos, f, p.w[i], p.mat, p.col[i], None, p.tile)
    q.flat, q.ao = p.flat, p.ao
    return q
