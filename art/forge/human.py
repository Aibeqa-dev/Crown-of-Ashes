"""Anatomical base for every character.

Source data: MakeHuman / MPFB2 base mesh, targets and weights, CC0 1.0.
They ship inside the PyPI package `anny` (anny/data/mpfb2). See README.md.
The mesh is reshaped by targets and re-posed onto the rest pose of the game rig.
"""
import gzip, json, os
import numpy as np

DATA = os.environ.get("MPFB_DATA", "")
WIDTH = 1.0
# Joints of the drafting pose. rig.py turns them into the proportions and bones of the game.
J = {"Pelvis": (0, .77, 0), "Chest": (0, .884, 0), "Head": (0, 1.33, 0)}
for _s, _x in (("+", 1), ("-", -1)):
    J.update({"Thigh" + _s: (_x * .100, .76, 0), "Shin" + _s: (_x * .108, .458, .012), "Foot" + _s: (_x * .112, .171, -.006),
              "Arm" + _s: (_x * .195, 1.245, -.012), "Fore" + _s: (_x * .325, 1.008, -.020), "Palm" + _s: (_x * .418, .800, .040)})
J = {k: np.array(v, float) for k, v in J.items()}
BONES = ["Pelvis", "Chest", "Head"] + [b + s for s in "+-" for b in ("Thigh", "Shin", "Foot", "Arm", "Fore", "Palm")]
# Bones that only the finished figure uses, see rig.py.
SKIRT, CLOAK = 8, 3
BONES += ["Spine", "Neck", "Clav+", "Clav-", "Toe+", "Toe-"]
BONES += [f"Skirt{i}{k}" for i in range(SKIRT) for k in "abc"] + [f"Cloak{i}{k}" for i in range(CLOAK) for k in "abcd"]
BI = {b: i for i, b in enumerate(BONES)}


def unit(v):
    v = np.asarray(v, float)
    return v / np.maximum(1e-9, np.linalg.norm(v, axis=-1, keepdims=True))


def rot(axis, a):
    x, y, z = unit(axis)
    c, s, t = np.cos(a), np.sin(a), 1 - np.cos(a)
    return np.array([[t*x*x+c, t*x*y-s*z, t*x*z+s*y], [t*x*y+s*z, t*y*y+c, t*y*z-s*x], [t*x*z-s*y, t*y*z+s*x, t*z*z+c]])


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


class Base:
    def __init__(self):
        self.groups, self.verts, faces, self.uv, fuv = {}, [], [], [], []
        g = None
        for line in open(DATA + "/3dobjs/base.obj"):
            p = line.split()
            if not p:
                continue
            if p[0] == "v":
                self.verts.append([float(x) for x in p[1:4]])
            elif p[0] == "g":
                g = p[1]
            elif p[0] == "f":
                self.groups.setdefault(g, []).append([int(q.split("/")[0]) - 1 for q in p[1:]])
        self.verts = np.array(self.verts)
        self.weights = json.load(open(DATA + "/rigs/standard/weights.game_engine.json"))["weights"]
        self.cache = {}

    def target(self, name):
        if name not in self.cache:
            d = np.zeros_like(self.verts)
            for line in gzip.open(DATA + "/targets/" + name + ".target.gz", "rt"):
                p = line.split()
                if len(p) == 4 and p[0].isdigit():
                    d[int(p[0])] = [float(x) for x in p[1:]]
            self.cache[name] = d
        return self.cache[name]

    def joint(self, v, name):
        ids = sorted({i for f in self.groups["joint-" + name] for i in f})
        return v[ids].mean(0)

    def shape(self, targets):
        v = self.verts.copy()
        for name, w in targets.items():
            for n in ([name.replace("*", "l", 1), name.replace("*", "r", 1)] if "*" in name else [name]):
                v += self.target(n) * w
        return v

    def weight(self, *names):
        w = np.zeros(len(self.verts))
        for n in names:
            for i, x in self.weights[n]:
                w[i] += x
        return w


def body(base, targets, shoulder=.225, chest_depth=1.0, head=1.12, neck=1.0, girth=1.0, curl=1.0):
    """Return posed vertices (displayed proportions) and weights per game bone for every base vertex."""
    v = base.shape(targets)
    # Close the hands around a grip before posing.
    for s in "lr":
        sx = 1 if s == "l" else -1
        k = lambda f, n: base.joint(v, f"{s}-finger-{f}-{n}")
        wrist = base.joint(v, f"{s}-hand")
        normal = unit(np.cross(k(2, 1) - wrist, k(5, 1) - wrist)) * sx
        for f, nm in ((2, "index"), (3, "middle"), (4, "ring"), (5, "pinky"), (1, "thumb")):
            joints = [k(f, n) for n in (1, 2, 3)]
            chain = [base.weight(f"{nm}_0{n}_{s}") for n in (1, 2, 3)]
            d = unit(joints[2] - joints[0])
            axis = unit(np.cross(normal, d))
            angles = (.10, .25, .35) if f == 1 else (.95, 1.25, .8)
            if v[0] is not None and np.dot(np.cross(axis, d), normal) > 0:
                axis = -axis
            if f == 1:
                axis = unit(np.cross(d, k(3, 1) - joints[0]))
            for n in (2, 1, 0):  # distal first keeps the pivots valid
                w = np.clip(sum(chain[n:]), 0, 1)[:, None]
                R = rot(axis, angles[n] * curl)
                v = v + w * ((v - joints[n]) @ R.T + joints[n] - v)
    jt = lambda n: base.joint(v, n)
    top = v[sorted({i for f in base.groups["body"] for i in f})][:, 1].max()
    hip, sh, hd = jt("l-upper-leg"), jt("l-shoulder"), jt("neck")
    # Trunk: smooth vertical remap, separate width and depth.
    s0 = 1.619 / (top - v[:, 1][sorted({i for f in base.groups["body"] for i in f})].min())
    hs = s0 * head
    chin_y = jt("head")[1]
    ys = [hip[1] - 4, hip[1], sh[1], chin_y]
    yt = [.76 - 4 * s0, .76, 1.25, 1.612 - (top - chin_y) * hs]
    y = np.interp(v[:, 1], ys, yt)
    y = np.where(v[:, 1] > chin_y, yt[3] + (v[:, 1] - chin_y) * hs, y)
    k = np.array([[-4, .104 / hip[0]], [hip[1], .104 / hip[0]], [(hip[1] + sh[1]) / 2, (.104 / hip[0] + shoulder / sh[0]) / 2 * girth],
                  [sh[1], shoulder / sh[0]], [hd[1], s0 * 1.08 * neck], [chin_y, hs], [99, hs]])
    kx = np.interp(v[:, 1], k[:, 0], k[:, 1])
    dz = np.interp(v[:, 1], [hip[1] - 2, hip[1], sh[1], hd[1], chin_y], [s0 * 1.05, s0 * 1.08 * girth, s0 * 1.05 * chest_depth, s0 * 1.08 * neck, hs])
    zc = np.interp(v[:, 1], [hip[1], (hip[1] + sh[1]) / 2, sh[1], chin_y], [hip[2], hip[2] + .05, sh[2] - .05, jt("head")[2] - .25])
    zt = np.interp(v[:, 1], [hip[1], sh[1], chin_y], [0, -.012, .004])
    trunk = np.stack([v[:, 0] * kx, y, (v[:, 2] - zc) * dz + zt], 1)

    def bone(a, b, ga, gb, wide, ref=None, gref=None):
        d, g = unit(b - a), unit(gb - ga)
        r = np.array([0, 0, 1.]) if ref is None else ref
        q = np.array([0, 0, 1.]) if gref is None else gref
        A = np.stack([d, unit(np.cross(d, r)), np.zeros(3)]); A[2] = np.cross(A[0], A[1])
        B = np.stack([g, unit(np.cross(g, q)), np.zeros(3)]); B[2] = np.cross(B[0], B[1])
        L = np.linalg.norm(gb - ga) / np.linalg.norm(b - a)
        return ((v - a) @ A.T * (L, wide, wide)) @ B + ga

    out = {"trunk": trunk}
    W = {"trunk": base.weight("pelvis", "spine_01", "spine_02", "spine_03", "clavicle_l", "clavicle_r", "neck_01", "head")}
    for s, c in (("l", "+"), ("r", "-")):
        sx = 1 if c == "+" else -1
        H = {n: jt(f"{s}-{n}") for n in ("upper-leg", "knee", "ankle", "shoulder", "elbow", "hand", "foot-1")}
        leg = s0 * 1.04 * girth
        out["Thigh" + c] = bone(H["upper-leg"], H["knee"], J["Thigh" + c], J["Shin" + c], leg)
        out["Shin" + c] = bone(H["knee"], H["ankle"], J["Shin" + c], J["Foot" + c] + (0, -.05, 0), leg)
        a = H["ankle"]
        toe = unit((H["foot-1"] - a) * (1, 0, 1))
        turn = np.arctan2(toe[0], toe[2]) - sx * .16
        R = rot((0, 1, 0), -turn)
        out["Foot" + c] = ((v - a) @ R.T) * s0 * 1.0 + J["Foot" + c] + (0, -.05, 0)
        gs = np.interp(H["shoulder"][1], ys, yt)
        ga = np.array([shoulder * sx, gs, -.012])
        arm = s0 * 1.08 * girth
        out["Arm" + c] = bone(H["shoulder"], H["elbow"], ga, J["Fore" + c], arm)
        kn = lambda f: jt(f"{s}-finger-{f}-1")
        up = unit(kn(2) - kn(5))            # thumb side of the hand
        fd = unit(J["Palm" + c] - J["Fore" + c])
        gup = unit(np.array([-.20 * sx, .10, 1]))
        out["Fore" + c] = bone(H["elbow"], H["hand"], J["Fore" + c], J["Palm" + c] - fd * .035, arm, up, gup)
        hand_len = s0 * 1.12
        b = H["hand"] + (kn(3) - H["hand"])
        gd = unit(fd + (-.10 * sx, 0, .06))
        out["Palm" + c] = bone(H["hand"], b, J["Palm" + c] - fd * .035, J["Palm" + c] - fd * .035 + gd * np.linalg.norm(b - H["hand"]) * hand_len, hand_len, up, gup)
        fingers = [f"{f}_0{n}_{s}" for f in ("index", "middle", "ring", "pinky", "thumb") for n in (1, 2, 3)]
        W["Thigh" + c] = base.weight("thigh_" + s)
        W["Shin" + c] = base.weight("calf_" + s)
        W["Foot" + c] = base.weight("foot_" + s, "ball_" + s)
        W["Arm" + c] = base.weight("upperarm_" + s)
        W["Fore" + c] = base.weight("lowerarm_" + s)
        W["Palm" + c] = base.weight("hand_" + s, *fingers)
    total = sum(W.values())
    total = np.maximum(total, 1e-6)
    pos = sum(out[n] * (W[n] / total)[:, None] for n in out)
    w = np.zeros((len(v), len(BONES)))
    t = W["trunk"] / total
    head_w = np.clip((base.weight("head") + .0 * total) / np.maximum(W["trunk"], 1e-6), 0, 1)
    neck_w = np.clip(base.weight("neck_01") / np.maximum(W["trunk"], 1e-6), 0, 1)
    hd_part = np.clip(head_w + neck_w * smooth(1.31, 1.38, pos[:, 1]), 0, 1)
    hd_part = np.where(hd_part > .9, 1, hd_part)
    low = 1 - smooth(.83, .95, pos[:, 1])
    w[:, BI["Head"]] = t * hd_part
    w[:, BI["Pelvis"]] = t * (1 - hd_part) * low
    w[:, BI["Chest"]] = t * (1 - hd_part) * (1 - low)
    for n in W:
        if n != "trunk":
            w[:, BI[n]] = W[n] / total
    return pos, w
