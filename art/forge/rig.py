"""The game skeleton: proportions, joints and the final weights.

The wardrobe is drafted on a stocky figure with fixed heights. `lengthen` turns the draft into the
proportions of the game: longer legs, a lower ankle and a smaller head.
"""
import numpy as np
from scipy.interpolate import PchipInterpolator
from human import BONES, BI, J, SKIRT, CLOAK, smooth

HEIGHT = 1.619
DRAFT = [-.2, 0, .17, .458, .76, .90, 1.10, 1.25, 1.36, 2.2]
FINAL = [-.147, 0, .120, .474, .832, .975, 1.177, 1.324, 1.412, 2.1]
_y = PchipInterpolator(DRAFT, FINAL)
HEAD = .86          # size of the head against the draft
CHIN = np.array([0, 1.36, -.005])


def lengthen(P):
    P = np.asarray(P, float)
    out = P.copy()
    out[..., 1] = _y(P[..., 1])
    head = np.array([0, _y(CHIN[1]), CHIN[2] + .004]) + (P - CHIN) * HEAD
    k = smooth(1.29, 1.37, P[..., 1])[..., None]
    return out * (1 - k) + head * k


def game(name):
    """Drafting names use + and - for the sides. +X is the left hand of a figure that looks along +Z."""
    return name.replace("+", "L").replace("-", "R")


PARENT = {"Pelvis": "Root", "Spine": "Pelvis", "Chest": "Spine", "Neck": "Chest", "Head": "Neck"}
for s in "+-":
    PARENT.update({"Clav" + s: "Chest", "Arm" + s: "Clav" + s, "Fore" + s: "Arm" + s, "Palm" + s: "Fore" + s,
                   "Thigh" + s: "Pelvis", "Shin" + s: "Thigh" + s, "Foot" + s: "Shin" + s, "Toe" + s: "Foot" + s})
for i in range(SKIRT):
    PARENT.update({f"Skirt{i}a": "Pelvis", f"Skirt{i}b": f"Skirt{i}a", f"Skirt{i}c": f"Skirt{i}b"})
for i in range(CLOAK):
    PARENT.update({f"Cloak{i}a": "Chest", f"Cloak{i}b": f"Cloak{i}a", f"Cloak{i}c": f"Cloak{i}b", f"Cloak{i}d": f"Cloak{i}c"})

SKIRT_Y = [.80, .63, .45, .26]
CLOAK_Y = [1.21, .99, .77, .55, .33]
CLOAK_X = [-.13, 0, .13]
REST = dict(J)
REST.update({"Spine": np.array([0, .885, -.012]), "Chest": np.array([0, 1.045, -.020]), "Neck": np.array([0, 1.295, -.022]), "Head": np.array([0, 1.385, -.004])})
for s, x in (("+", 1), ("-", -1)):
    REST["Clav" + s] = np.array([x * .030, 1.255, -.010])
    REST["Toe" + s] = np.array([x * .122, .035, .100])
for i in range(SKIRT):
    a = i / SKIRT * 2 * np.pi
    for k, y, r in zip("abc", SKIRT_Y, (.125, .165, .185)):
        REST[f"Skirt{i}{k}"] = np.array([np.sin(a) * r, y, np.cos(a) * r])
for i, x in enumerate(CLOAK_X):
    for k, y, z in zip("abcd", CLOAK_Y, (-.135, -.165, -.185, -.205)):
        REST[f"Cloak{i}{k}"] = np.array([x, y, z])
REST = {k: lengthen(v) for k, v in REST.items()}
REST["Root"] = np.zeros(3)
ORDER = ["Root", "Pelvis", "Spine", "Chest", "Neck", "Head"] + [b + s for s in "+-" for b in ("Clav", "Arm", "Fore", "Palm", "Thigh", "Shin", "Foot", "Toe")] \
    + [b for b in BONES if b.startswith(("Skirt", "Cloak"))]


def settle(p):
    """Final weights of a drafted part. Runs before `lengthen`."""
    P, w = p.pos, p.w
    x, y, z = P.T
    kind = getattr(p, "hang", None)
    if kind == "skirt":
        w[:] = 0
        a = (np.arctan2(x, z) / (2 * np.pi) % 1) * SKIRT
        i = np.floor(a).astype(int); f = smooth(0, 1, a - i)
        seg = np.interp(y, SKIRT_Y[::-1], [3, 2, 1, 0])
        row = np.arange(len(P))
        for j, side in ((i % SKIRT, 1 - f), ((i + 1) % SKIRT, f)):
            # Every ring follows the bone above it and starts to follow the next one.
            for k, name in enumerate("abc"):
                share = np.clip(1 - np.abs(seg - .5 - k), 0, 1) if k < 2 else np.clip(seg - .5 - k + 1, 0, 1)
                ids = np.array([BI[f"Skirt{q}{name}"] for q in j])
                w[row, ids] += side * share
        w[:, BI["Pelvis"]] = 1 - w.sum(1)
        return p
    if kind == "cloak":
        keep = w.copy()
        w[:] = 0
        f = np.clip((x - CLOAK_X[0]) / (CLOAK_X[1] - CLOAK_X[0]), 0, 2)
        seg = np.interp(y, CLOAK_Y[::-1], [4, 3, 2, 1, 0])
        for q in range(CLOAK):
            side = np.clip(1 - np.abs(f - q), 0, 1)
            for k, name in enumerate("abcd"):
                share = np.clip(1 - np.abs(seg - .5 - k), 0, 1) if k < 3 else np.clip(seg - .5 - k + 1, 0, 1)
                w[:, BI[f"Cloak{q}{name}"]] = side * share
        rest = 1 - w.sum(1)
        w += keep / np.maximum(keep.sum(1, keepdims=True), 1e-9) * rest[:, None]
        chest_to_shoulders(P, w, .75)
        return p
    # The old waist hinge becomes a spine with two joints.
    chest = w[:, BI["Chest"]].copy()
    low = 1 - smooth(.97, 1.13, y)
    w[:, BI["Spine"]] += chest * low
    w[:, BI["Chest"]] = chest * (1 - low)
    chest_to_shoulders(P, w, .75)
    slim = smooth(.13, .09, np.abs(x)) if p.mat != "metal" else 0 * x
    up = w[:, BI["Chest"]] * smooth(1.27, 1.34, y) * slim
    w[:, BI["Chest"]] -= up
    # The neck ends at the jaw line, which rises from the chin to the ears. The chin and the beard turn with the head,
    # otherwise the bent neck of a standing figure pushes them into the mouth.
    head = w[:, BI["Head"]] * (1 - smooth(1.345, 1.395, y + .6 * z)) * (p.mat not in ("metal", "hair"))
    w[:, BI["Head"]] -= head
    w[:, BI["Neck"]] += up + head
    for s in "+-":
        toe = w[:, BI["Foot" + s]] * smooth(.075, .115, z) * smooth(.11, .08, y)
        w[:, BI["Foot" + s]] -= toe
        w[:, BI["Toe" + s]] += toe
    return p


def chest_to_shoulders(P, w, most):
    x, y = P[:, 0], P[:, 1]
    k = smooth(.06, .17, np.abs(x)) * smooth(1.08, 1.22, y) * most
    for s, m in (("+", x > 0), ("-", x <= 0)):
        part = w[:, BI["Chest"]] * k * m
        w[:, BI["Chest"]] -= part
        w[:, BI["Clav" + s]] += part
