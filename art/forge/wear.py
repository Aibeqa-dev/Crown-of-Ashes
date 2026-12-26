"""Garments, hair and armour built on top of the anatomical base."""
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from human import BONES, BI, J, unit, smooth, rot

RNG = np.random.default_rng


class Part:
    """Triangle mesh with per vertex weights and linear colour in sRGB units."""
    def __init__(self, pos, faces, w, mat="base", col=(1, 1, 1), uv=None, tile=.16):
        self.pos = np.asarray(pos, float)
        f = []
        for q in faces:
            q = list(q)
            f += [[q[0], q[i], q[i + 1]] for i in range(1, len(q) - 1)]
        self.f = np.array(f, int).reshape(-1, 3)
        self.w = np.broadcast_to(np.asarray(w, float), (len(self.pos), len(BONES))).copy()
        self.mat = mat
        c = np.asarray(col, float)
        self.col = np.broadcast_to(c, (len(self.pos), 3)).copy()
        self.uv, self.tile, self.flat, self.ao = uv, tile, False, 1.0

    def compact(self):
        used, inv = np.unique(self.f.ravel(), return_inverse=True)
        self.f = inv.reshape(-1, 3)
        self.pos, self.w, self.col = self.pos[used], self.w[used], self.col[used]
        if self.uv is not None:
            self.uv = self.uv[used]
        return self

    def copy(self):
        p = Part(self.pos.copy(), self.f.copy(), self.w.copy(), self.mat, self.col.copy(), None if self.uv is None else self.uv.copy(), self.tile)
        p.flat, p.ao = self.flat, self.ao
        return p

    def normals(self):
        p = self.pos
        n = np.cross(p[self.f[:, 1]] - p[self.f[:, 0]], p[self.f[:, 2]] - p[self.f[:, 0]])
        out = np.zeros_like(p)
        # Coincident vertices share a normal.
        _, inv = np.unique(np.round(p, 5), axis=0, return_inverse=True)
        inv = inv.ravel()
        acc = np.zeros((inv.max() + 1, 3))
        for k in range(3):
            np.add.at(acc, inv[self.f[:, k]], n)
        return unit(acc[inv])

    def paint(self, c, mask=None):
        c = np.asarray(c, float)
        if mask is None:
            self.col[:] = c
        else:
            m = np.clip(np.asarray(mask, float), 0, 1)[:, None]
            self.col = self.col * (1 - m) + c * m
        return self

    def clip(self, value):
        """Keep the side where value > 0. Cuts triangles along the border."""
        d = value(self.pos) if callable(value) else np.asarray(value, float)
        pos, w, col, uv = list(self.pos), list(self.w), list(self.col), None if self.uv is None else list(self.uv)
        edge, out = {}, []

        def cut(a, b):
            k = (min(a, b), max(a, b))
            if k not in edge:
                a, b = k
                t = d[a] / (d[a] - d[b])
                pos.append(pos[a] + (pos[b] - pos[a]) * t)
                w.append(w[a] + (w[b] - w[a]) * t)
                col.append(col[a] + (col[b] - col[a]) * t)
                if uv is not None:
                    uv.append(uv[a] + (uv[b] - uv[a]) * t)
                edge[k] = len(pos) - 1
            return edge[k]
        for tri in self.f:
            s = [d[i] > 0 for i in tri]
            if all(s):
                out.append(list(tri))
            elif any(s):
                poly = []
                for i in range(3):
                    a, b = tri[i], tri[(i + 1) % 3]
                    if d[a] > 0:
                        poly.append(a)
                    if (d[a] > 0) != (d[b] > 0):
                        poly.append(cut(a, b))
                out += [[poly[0], poly[i], poly[i + 1]] for i in range(1, len(poly) - 1)]
        q = Part(np.array(pos), out, np.array(w), self.mat, np.array(col), None if uv is None else np.array(uv), self.tile)
        q.flat, q.ao = self.flat, self.ao
        return q.compact()

    def border(self):
        """Directed open edges."""
        e = np.concatenate([self.f[:, [0, 1]], self.f[:, [1, 2]], self.f[:, [2, 0]]])
        s = set(map(tuple, e.tolist()))
        return [(a, b) for a, b in s if (b, a) not in s]

    def rim(self, depth, color=None, inward=True):
        """Fold open borders inwards, so cloth and plates look thick."""
        n = self.normals()
        edges = self.border()
        ids = sorted({i for e in edges for i in e})
        m = {i: len(self.pos) + k for k, i in enumerate(ids)}
        pos = np.r_[self.pos, self.pos[ids] - n[ids] * depth]
        w, col = np.r_[self.w, self.w[ids]], np.r_[self.col, self.col[ids] * .55]
        f = self.f.tolist()
        for a, b in edges:
            f += [[b, a, m[a]], [b, m[a], m[b]]]
        uv = None if self.uv is None else np.r_[self.uv, self.uv[ids]]
        q = Part(pos, f, w, self.mat, col, uv, self.tile)
        q.flat, q.ao = self.flat, self.ao
        if color is not None:
            q.col[ids] = color
        return q

    def relax(self, times=4, k=.5, mask=None):
        e = np.concatenate([self.f[:, [0, 1]], self.f[:, [1, 2]], self.f[:, [2, 0]]])
        e = np.unique(np.sort(e, 1), axis=0)
        deg = np.bincount(e.ravel(), minlength=len(self.pos))[:, None]
        for _ in range(times):
            s = np.zeros_like(self.pos)
            np.add.at(s, e[:, 0], self.pos[e[:, 1]])
            np.add.at(s, e[:, 1], self.pos[e[:, 0]])
            m = k if mask is None else k * mask[:, None]
            self.pos = self.pos + (s / np.maximum(deg, 1) - self.pos) * m
        return self

    def inflate(self, d):
        self.pos = self.pos + self.normals() * (np.asarray(d)[:, None] if np.ndim(d) else d)
        return self

    def split(self):
        """One round of midpoint subdivision."""
        e, pos, w, col = {}, list(self.pos), list(self.w), list(self.col)
        uv = None if self.uv is None else list(self.uv)

        def mid(a, b):
            k = (min(a, b), max(a, b))
            if k not in e:
                pos.append((pos[a] + pos[b]) / 2); w.append((w[a] + w[b]) / 2); col.append((col[a] + col[b]) / 2)
                if uv is not None:
                    uv.append((uv[a] + uv[b]) / 2)
                e[k] = len(pos) - 1
            return e[k]
        out = []
        for a, b, c in self.f:
            x, y, z = mid(a, b), mid(b, c), mid(c, a)
            out += [[a, x, z], [x, b, y], [z, y, c], [x, y, z]]
        q = Part(np.array(pos), out, np.array(w), self.mat, np.array(col), None if uv is None else np.array(uv), self.tile)
        q.flat, q.ao = self.flat, self.ao
        return q

    def bvh(self):
        return BVHTree.FromPolygons(self.pos.tolist(), self.f.tolist())


def bone(name, n=1):
    w = np.zeros((n, len(BONES)))
    w[:, BI[name]] = 1
    return w


def grid(P, w, mat, col, closed=False, uv=None, tile=.16):
    """P: rows x columns x 3."""
    r, c = P.shape[:2]
    f = []
    for i in range(r - 1):
        for j in range(c if closed else c - 1):
            k = (j + 1) % c
            f.append([i * c + j, i * c + k, (i + 1) * c + k, (i + 1) * c + j])
    return Part(P.reshape(-1, 3), f, w, mat, col, uv, tile)


def tube(path, radii, w, mat, col, sides=6, flat=1.0, up=(0, 0, 1), cap=True):
    path = np.asarray(path, float)
    radii = np.broadcast_to(radii, len(path))
    t = unit(np.gradient(path, axis=0))
    a = np.arange(sides) / sides * 2 * np.pi
    u = np.asarray(up, float)
    rows = []
    for i in range(len(path)):
        s = unit(np.cross(t[i], u))
        n = np.cross(s, t[i])
        rows.append(path[i] + radii[i] * (np.cos(a)[:, None] * s + np.sin(a)[:, None] * n * flat))
    p = grid(np.array(rows), w if np.ndim(w) == 2 and len(w) == len(path) * sides else np.atleast_2d(w)[:1], mat, col, True)
    if cap:
        n = len(path)
        p.f = np.r_[p.f, [[0, i + 1, i] for i in range(1, sides - 1)] , [[(n - 1) * sides, (n - 1) * sides + i, (n - 1) * sides + i + 1] for i in range(1, sides - 1)]]
    # Make the winding face outwards.
    c = path.mean(0)
    q = p.pos[p.f]
    nn = np.cross(q[:, 1] - q[:, 0], q[:, 2] - q[:, 0])
    near = path[np.argmin(((q.mean(1)[:, None] - path) ** 2).sum(-1), 1)]
    if ((q.mean(1) - near) * nn).sum() < 0:
        p.f = p.f[:, ::-1]
    return p


def box(center, size, w, mat, col, R=np.eye(3), bevel=.18):
    """Bevelled box."""
    c, s = np.asarray(center, float), np.asarray(size, float) / 2
    b = bevel * s.min() * 2
    import itertools
    pts, idx = [], {}
    for sg in itertools.product((-1, 1), repeat=3):
        for ax in range(3):
            v = np.array(sg) * (s - b); v[ax] = sg[ax] * s[ax]
            idx[(sg, ax)] = len(pts); pts.append(v)
    from scipy.spatial import ConvexHull
    pts = np.array(pts)
    h = ConvexHull(pts)
    f = []
    for tri, eq in zip(h.simplices, h.equations):
        a, bb, cc = pts[tri]
        f.append(tri if np.dot(np.cross(bb - a, cc - a), eq[:3]) > 0 else tri[::-1])
    p = Part(pts @ np.asarray(R).T + c, f, w, mat, col)
    p.flat = True
    return p


def ball(center, radii, w, mat, col, seg=12, rings=7, lo=0.0, hi=np.pi, R=np.eye(3)):
    th = np.linspace(lo, hi, rings)
    ph = np.arange(seg) / seg * 2 * np.pi
    P = np.stack([np.sin(th)[:, None] * np.cos(ph), np.repeat(np.cos(th)[:, None], seg, 1), -np.sin(th)[:, None] * np.sin(ph)], -1)
    P = (P * radii) @ np.asarray(R).T + center
    p = grid(P[::-1], w, mat, col, True)
    good = np.linalg.norm(np.cross(p.pos[p.f[:, 1]] - p.pos[p.f[:, 0]], p.pos[p.f[:, 2]] - p.pos[p.f[:, 0]]), axis=1) > 1e-10
    p.f = p.f[good]
    return p


class Cast:
    """Radial measurements of a surface."""
    def __init__(self, parts):
        off, P, F = 0, [], []
        for p in parts:
            P.append(p.pos); F.append(p.f + off); off += len(p.pos)
        self.t = BVHTree.FromPolygons(np.concatenate(P).tolist(), np.concatenate(F).tolist())

    def outer(self, origin, d, far=1.0, default=0.0):
        """Distance from origin to the outermost hit along d."""
        o, d = Vector(origin), Vector(d).normalized()
        hit = self.t.ray_cast(o + d * far, -d, far)
        return default if hit[0] is None else (hit[0] - o).length

    def ring(self, y, n, center=(0, 0), start=0.0, default=.1):
        out = np.zeros(n)
        for i in range(n):
            a = start + i / n * 2 * np.pi
            out[i] = self.outer((center[0], y, center[1]), (np.sin(a), 0, np.cos(a)), .6, default)
        return out


def soften(r, times=3):
    for _ in range(times):
        r = (np.roll(r, 1, -1) + 2 * r + np.roll(r, -1, -1)) / 4
    return r


def leg_weights(P, top=.80, knee=.46, follow=.8):
    """Weights for skirts: pelvis at the belt, thighs lower, a little shin below the knee."""
    y, x = P[:, 1], P[:, 0]
    k = smooth(0, 1, (top - y) / (top - .52)) * follow
    side = smooth(-.10, .10, x)
    sh = smooth(knee + .02, .2, y) * .45 if False else np.clip((knee - y) / .25, 0, 1) * .35
    w = np.zeros((len(P), len(BONES)))
    w[:, BI["Pelvis"]] = 1 - k
    for s, m in (("+", side), ("-", 1 - side)):
        w[:, BI["Thigh" + s]] = k * m * (1 - sh)
        w[:, BI["Shin" + s]] = k * m * sh
    return w


def trunk_weights(P):
    low = 1 - smooth(.83, .95, P[:, 1])
    w = np.zeros((len(P), len(BONES)))
    w[:, BI["Pelvis"]] = low
    w[:, BI["Chest"]] = 1 - low
    return w


def folds(P, amp, seed=0, freq=60):
    """Cheap wrinkle field: warped sines."""
    r = RNG(seed)
    out = 0
    for i in range(4):
        d = unit(r.normal(size=3) * (1, .55, 1)) * freq * (1 + .45 * i)
        q = P + .015 * np.sin(P[:, [1, 2, 0]] * freq * .5 + r.uniform(0, 6, 3))
        out = out + np.sin(q @ d + r.uniform(0, 6)) / (1 + i)
    return amp * out / 1.6


def locks(roots, dirs, length, width, w, col, steps=6, sides=5, flat=.45, gravity=.35, guide=None, seed=0, curl=0.0, tip=.12, pad=.004, vary=.16, hug=False):
    """Sculpted strands. guide: Cast around the head that keeps strands outside."""
    r = RNG(seed)
    parts = []
    c = np.array([0, 1.50, .02])
    for i, (p, d) in enumerate(zip(roots, dirs)):
        L = length[i] if np.ndim(length) else length
        path = [np.array(p)]
        d = unit(d)
        ph = r.uniform(0, 6.28)
        for s in range(1, steps):
            t = s / (steps - 1)
            d = unit(d + np.array([0, -gravity, 0]) * (t + .3))
            if hug and path[-1][1] < 1.50:
                o = (path[-1] - c) * (1, 0, 1)
                d = unit(d * (.5, 1, .5) + (0, -.6, 0) - unit(o) * np.clip((np.linalg.norm(o) - .092) * 16, -.2, .9))
            side = unit(np.cross(d, path[-1] - c))
            q = path[-1] + d * L / (steps - 1) + side * np.sin(ph + s * 2.2) * curl
            if guide is not None and q[1] > 1.36:
                v = q - c
                need = guide.outer(c, v, .5) + pad + .5 * width * (1 - t)
                if np.linalg.norm(v) < need < np.linalg.norm(v) + .03:      # further out are the shoulders
                    q = c + unit(v) * need
                elif hug and need + .010 < np.linalg.norm(v):
                    q = c + unit(v) * (need + .010)
            elif hug:
                o = q * (1, 0, 1) - (0, 0, .0)
                k = np.linalg.norm(o)
                if k > .125:
                    q = q - o * (1 - .125 / k)
            path.append(q)
        path = np.array(path)
        prof = np.interp(np.linspace(0, 1, steps), [0, .3, .7, 1], [.75, 1, .8, tip]) * width * r.uniform(.8, 1.2)
        shade = 1 + r.uniform(-vary, vary)
        k = tube(path, prof, w, "hair", np.asarray(col) * shade, sides, flat, unit(path[0] - c))
        n = len(path)
        g = np.repeat(np.linspace(.78, 1.12, n), sides)[:len(k.pos)]
        k.col *= g[:, None]
        k.uv = np.stack([np.tile(np.arange(sides) / sides, n) * .5 + r.uniform(), np.repeat(np.linspace(0, L / .16, n), sides)], 1)
        parts.append(k)
    return parts


def merge(parts):
    """Join parts that share a material."""
    off, P, F, W, C = 0, [], [], [], []
    for p in parts:
        P.append(p.pos); F.append(p.f + off); W.append(p.w); C.append(p.col); off += len(p.pos)
    q = Part(np.concatenate(P), np.concatenate(F), np.concatenate(W), parts[0].mat, np.concatenate(C), None if parts[0].uv is None else np.concatenate([p.uv for p in parts]), parts[0].tile)
    q.flat, q.ao = parts[0].flat, parts[0].ao
    return q
