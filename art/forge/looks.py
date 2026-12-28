"""Beards, extra haircuts and face paint of the heroes, cut from the people that are already in the game.

python looks.py    writes art/ash/looks/*.glb, *_paint_*.webp and *_iris.webp

A beard of a villager is moved to the head of the hero card by card: the roots stay as deep in the new skin as they
were in the old one. Paint is drawn on the head in space and lands on the skin sheet through the triangles.
"""
import os
import sys

import numpy as np
from PIL import Image, ImageFilter
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from scipy.spatial import cKDTree

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import glb

PEOPLE = os.path.join(HERE, "../ash/people")
OUT = os.path.join(HERE, "../ash/looks")
TYPES = {5126: "<f4", 5125: "<u4", 5123: "<u2", 5121: "u1"}
WIDTH = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}
rng = np.random.default_rng(11)


class Person:
    def __init__(self, name):
        self.j, self.b = glb.read(os.path.join(PEOPLE, name + ".glb"))
        self.parts = {self.j["materials"][p["material"]]["name"]: p for m in self.j["meshes"] for p in m["primitives"]}
        self.joints = [self.j["nodes"][i]["name"] for i in self.j["skins"][0]["joints"]]
        skin = self.surface("skin" if "skin" in self.parts else "hide")
        self.skin = skin
        head = skin["pos"][skin["idx"]]
        self.faces = skin["idx"][head[..., 1].min(1) > 1.30]
        self.points, self.normals = dense(skin["pos"], skin["nrm"], self.faces)
        self.tree = cKDTree(self.points)

    def array(self, index):
        a = self.j["accessors"][index]
        v = self.j["bufferViews"][a["bufferView"]]
        n = WIDTH[a["type"]]
        at = v.get("byteOffset", 0) + a.get("byteOffset", 0)
        x = np.frombuffer(self.b, TYPES[a["componentType"]], a["count"] * n, at).reshape(-1, n)
        return x.astype(float) / np.iinfo(x.dtype).max if a.get("normalized") else x

    def surface(self, material):
        p = self.parts[material]
        names = {"pos": "POSITION", "nrm": "NORMAL", "uv": "TEXCOORD_0", "col": "COLOR_0", "joints": "JOINTS_0", "weights": "WEIGHTS_0"}
        s = {k: self.array(p["attributes"][n]).copy() for k, n in names.items()}
        s["col"] = s["col"][:, :3]
        s["idx"] = self.array(p["indices"]).reshape(-1, 3).astype(int)
        return s

    def landmarks(self):
        p = self.points
        front = p[p[:, 1] > 1.42]
        nose = front[front[:, 2].argmax()]
        cheek = p[(np.abs(p[:, 1] - nose[1]) < 0.02) & (p[:, 2] > 0.02)]
        return dict(crown=p[:, 1].max(), nose=nose, wide=np.abs(cheek[:, 0]).max())


def dense(pos, nrm, faces, n=60000):
    t = pos[faces]
    area = np.linalg.norm(np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]), axis=1)
    pick = rng.choice(len(faces), n, p=area / area.sum())
    u = rng.random((n, 2))
    u[u.sum(1) > 1] = 1 - u[u.sum(1) > 1]
    w = np.c_[1 - u.sum(1), u][..., None]
    q = (nrm[faces[pick]] * w).sum(1)
    return (t[pick] * w).sum(1), q / np.maximum(np.linalg.norm(q, axis=1, keepdims=True), 1e-9)


def cards(s):
    """The number of the lock for each vertex, and the root of each lock."""
    n = len(s["pos"])
    _, same = np.unique(np.round(s["pos"] * 2e5).astype(int), axis=0, return_inverse=True)
    same = same.ravel()
    e = np.concatenate([same[s["idx"][:, :2]], same[s["idx"][:, 1:]]])
    label = connected_components(coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), (n, n)), directed=False)[1][same]
    _, label = np.unique(label, return_inverse=True)
    label = label.ravel()
    count = label.max() + 1
    low = np.full(count, 9.0)
    np.minimum.at(low, label, s["uv"][:, 1])
    first = s["uv"][:, 1] < low[label] + 1e-3
    root = np.zeros((count, 3))
    np.add.at(root, label[first], s["pos"][first])
    return label, root / np.bincount(label[first], minlength=count)[:, None]


def only(s, keep):
    """The surface without the vertices that are not kept."""
    new = np.cumsum(keep) - 1
    idx = s["idx"][keep[s["idx"]].all(1)]
    r = {k: v[keep] for k, v in s.items() if k != "idx"}
    r["idx"] = new[idx]
    return r


def join(parts):
    base = np.cumsum([0] + [len(p["pos"]) for p in parts])
    r = {k: np.concatenate([p[k] for p in parts]) for k in parts[0] if k not in ("idx", "material")}
    r["idx"] = np.concatenate([p["idx"] + b for p, b in zip(parts, base)])
    return r


def move(s, source, hero):
    """From the head of one person to the head of another."""
    a, b = source.landmarks(), hero.landmarks()
    tall = (b["crown"] - b["nose"][1]) / (a["crown"] - a["nose"][1])
    scale = np.array([b["wide"] / a["wide"], tall, 1.0])
    carry = lambda p: (p - a["nose"] * (0, 1, 1)) * scale + b["nose"] * (0, 1, 1)
    label, root = cards(s)
    def lift(p):
        d, i = source.tree.query(p)
        q = carry(source.points[i])
        return d, hero.points[hero.tree.query(q)[1]] - q
    _, base = lift(root)
    d, own = lift(s["pos"])
    near = np.exp(-d / 0.02)[:, None]
    s["pos"] = carry(s["pos"]) + own * near + base[label] * (1 - near)
    return s


def above_skin(s, hero, gap=0.0022):
    """No lock may hide under the skin."""
    d, i = hero.tree.query(s["pos"], k=6)
    n = hero.normals[i].mean(1)
    n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-9
    depth = ((s["pos"] - hero.points[i].mean(1)) * n).sum(1)
    push = np.clip(gap - depth, 0, 0.02) * (d[:, 0] < 0.03) * (s["uv"][:, 1] > 0.08)
    s["pos"] = s["pos"] + n * push[:, None]
    return s


def dress(s, hero):
    """The colour of the locks of the hero, so that one dye suits all hair."""
    own = hero.surface("hair")["col"]
    tone = own.mean(0) / own.mean()
    s["col"] = np.clip(s["col"].mean(1, keepdims=True) * own.mean() / s["col"].mean() * tone, 0, 1)
    return s


def write(name, s, hero):
    print(name, len(s["idx"]), "triangles", s["pos"].min(0).round(3), s["pos"].max(0).round(3))
    j = {"asset": {"version": "2.0", "generator": "Crown of Ashes | forge"}, "scene": 0}
    w = glb.Writer(j)
    j["nodes"] = [{"name": name, "mesh": 0, "skin": 0}]
    skin = hero.j["skins"][0]
    base = 1 - min(skin["joints"])
    for i in skin["joints"]:
        n = {k: v for k, v in hero.j["nodes"][i].items() if k in ("name", "translation", "rotation", "scale")}
        kids = hero.j["nodes"][i].get("children")
        if kids:
            n["children"] = [c + base for c in kids]
        j["nodes"].append(n)
    j["scenes"] = [{"nodes": [0, 1]}]
    j["skins"] = [{"joints": [i + base for i in skin["joints"]], "skeleton": 1,
        "inverseBindMatrices": w.array(hero.array(skin["inverseBindMatrices"]).astype("<f4"), "MAT4", 5126)}]
    s["material"] = 0
    j["materials"] = [{"name": "hair", "doubleSided": True, "alphaMode": "MASK", "alphaCutoff": 0.42,
        "pbrMetallicRoughness": {"metallicFactor": 0, "roughnessFactor": 0.8, "baseColorTexture": {"index": 0}}}]
    j["textures"], j["images"] = [{"source": 0}], [{"uri": "../people/hair_cards.png"}]
    j["meshes"] = [{"name": name, "primitives": [glb.primitive(w, s)]}]
    w.save(os.path.join(OUT, name + ".glb"))


def beards(hero):
    def face(role, long=9.0):
        p = Person(role)
        assert p.joints == hero.joints, role
        s = p.surface("hair")
        label, root = cards(s)
        nose = p.landmarks()["nose"]
        # Brows sit above the nose, the hair of the head behind the ears.
        ok = (root[:, 1] < nose[1] + 0.004) & (root[:, 2] > 0.0) & (root[:, 1] > nose[1] - 0.20)
        return dress(move(only(s, ok[label]), p, hero), hero)

    def lip(s):
        label, root = cards(s)
        return (root[:, 1] > hero.landmarks()["nose"][1] - 0.030) & (np.abs(root[:, 0]) < 0.034)

    full = face("cook")
    label, _ = cards(full)
    whiskers = only(full, lip(full)[label])
    write("beard1_m", above_skin(thicken(whiskers), hero), hero)
    write("beard2_m", above_skin(thicken(face("swordsman")), hero), hero)
    write("beard3_m", above_skin(full, hero), hero)
    long = above_skin(face("smith"), hero)
    write("beard4_m", {k: v.copy() for k, v in long.items()}, hero)
    write("beard5_m", join([full, above_skin(plait(full, hero), hero)]), hero)


def thicken(s, times=3):
    """More locks between the ones that are there, or skin shows through a short beard."""
    parts = [s]
    for _ in range(times - 1):
        t = {k: v.copy() for k, v in s.items()}
        label, root = cards(t)
        t["pos"] += (rng.uniform(-1, 1, root.shape) * (0.005, 0.0025, 0.0))[label]
        parts.append(t)
    return join(parts)


def plait(beard, hero):
    """The upper half of a braid of Ragna, hung from the chin and thinner toward its end."""
    s = Person("boss_ragna").surface("locks")
    label, root = cards(s)
    low = np.full(len(root), 9.0)
    np.minimum.at(low, label, s["pos"][:, 1])
    s = only(s, ((root[:, 0] < 0) & (root[:, 2] > -0.03) & (low < 1.2))[label] & (s["uv"][:, 0] < 0.5) & (s["uv"][:, 1] < 0.62))
    along = np.round(s["uv"][:, 1], 2)
    t = along / along.max()
    for row in np.unique(along):
        here = along == row
        s["pos"][here] -= s["pos"][here].mean(0)
    path = np.array([[0, 1.392, 0.098], [0, 1.352, 0.138], [0, 1.290, 0.158], [0, 1.225, 0.152]])
    s["pos"] = s["pos"] * (1.0 - 0.55 * t[:, None]) * 0.9
    s["pos"] += np.stack([np.interp(t, np.linspace(0, 1, 4), path[:, k]) for k in range(3)], 1)
    # It moves with the beard that it grows out of.
    owner = cKDTree(beard["pos"]).query([[0, 1.39, 0.10]])[1][0]
    for k in ("joints", "weights"):
        s[k][:] = beard[k][owner]
    return dress(s, hero)


def hang(s, back=-0.092):
    """Hair that stands off behind the head falls down along the neck."""
    off = np.clip(back - s["pos"][:, 2], 0, None)
    s["pos"][:, 2] += off * 0.62
    s["pos"][:, 1] -= off * 0.45
    return s


def cuts(sex, hero):
    skin_top = hero.landmarks()["crown"]
    swept = Person("hero_%s1" % sex).surface("hair")
    label, root = cards(swept)
    middle = np.abs(root[:, 0])
    # Shaved temples: only what grows on the top of the head stays.
    top = (root[:, 1] > skin_top - 0.050) & (middle < 0.052)
    write("hair5_" + sex, above_skin(hang(only(swept, top[label])), hero), hero)

    # A crest from the forehead to the nape. Every lock is stood up anew.
    strip = []
    source = only(swept, ((middle < 0.024) & (root[:, 1] > np.where(root[:, 2] > 0.04, 1.545, 1.50)))[label])
    for turn in range(4):
        s = {k: v.copy() for k, v in source.items()}
        label, root = cards(s)
        root = root + np.c_[rng.uniform(-0.006, 0.006, len(root)), np.zeros(len(root)), rng.uniform(-0.012, 0.012, len(root))]
        i = hero.tree.query(root)[1]
        base, up = hero.points[i], hero.normals[i].copy()
        up[:, 0] *= 0.25
        up += (0, 0.25, -0.35)
        up /= np.linalg.norm(up, axis=1, keepdims=True)
        t = s["uv"][:, 1]
        tall = (0.062 * rng.uniform(0.8, 1.15, len(root)))[label]
        # The two edges of a lock stand along the crest and across it, turn by turn.
        spin = rng.uniform(-0.9, 0.9, len(root))[label]
        edge = ((s["uv"][:, 0] * 8) % 1 - 0.5) * 0.017 * (1 - 0.35 * t)
        s["pos"] = base[label] + up[label] * (t * tall)[:, None] + np.c_[np.sin(spin) * edge, np.zeros(len(t)), np.cos(spin) * edge]
        s["pos"][:, 2] -= 0.016 * t ** 2
        s["nrm"] = up[label] * 0.6 + np.c_[np.sign(np.cos(spin)) * 0.6, np.full(len(t), 0.3), np.zeros(len(t))]
        s["nrm"] /= np.linalg.norm(s["nrm"], axis=1, keepdims=True)
        strip.append(s)
    write("hair6_" + sex, join(strip), hero)

    # The braids of Ragna without her furs and crown.
    ragna = Person("boss_ragna")
    s = ragna.surface("locks")
    label, root = cards(s)
    fur = np.zeros(label.max() + 1, bool)
    fur[label[s["uv"][:, 0] > 0.5]] = True
    # Brows of the hero stay his own.
    brow = (root[:, 2] > 0.075) & (root[:, 1] < 1.56)
    s = only(s, (~fur & ~brow & (root[:, 1] > 1.40))[label])
    s = hang(dress(move(s, ragna, hero), hero))
    # The two braids in front lie on the chest, not in it.
    s["pos"][:, 2] += 0.040 * np.interp(s["pos"][:, 1], [1.38, 1.48], [1, 0]) * (s["pos"][:, 2] > 0.03)
    write("hair7_" + sex, above_skin(s, hero), hero)


def sheet(hero, size=1024):
    """Where on the head every pixel of the skin sheet lies."""
    s = hero.skin
    place = np.full((size, size, 3), np.nan)
    for f in s["idx"]:
        uv = s["uv"][f] * size - 0.5
        p = s["pos"][f]
        if p[:, 1].max() < 1.36:
            continue
        lo, hi = np.floor(uv.min(0)).astype(int) - 1, np.ceil(uv.max(0)).astype(int) + 1
        lo, hi = lo.clip(0, size - 1), hi.clip(0, size - 1)
        x, y = np.meshgrid(np.arange(lo[0], hi[0] + 1), np.arange(lo[1], hi[1] + 1))
        a, b = uv[1] - uv[0], uv[2] - uv[0]
        det = a[0] * b[1] - a[1] * b[0]
        if abs(det) < 1e-9:
            continue
        dx, dy = x - uv[0, 0], y - uv[0, 1]
        v = (dx * b[1] - dy * b[0]) / det
        w = (a[0] * dy - a[1] * dx) / det
        slack = 1.0 / max(1.0, np.sqrt(abs(det)))
        inside = (v > -slack) & (w > -slack) & (v + w < 1 + slack)
        q = p[0] + v[..., None] * (p[1] - p[0]) + w[..., None] * (p[2] - p[0])
        place[y[inside], x[inside]] = q[inside]
    return place


def paint(sex, hero):
    size = 1024
    place = sheet(hero, size)
    eyes = np.zeros((size, size), bool)
    # The eyes are two small round islands in the lower corners of the sheet.
    skin = np.asarray(Image.open(os.path.join(PEOPLE, "hero_%s_skin_albedo.webp" % sex)).convert("RGB")).astype(float)
    yy, xx = np.mgrid[:size, :size]
    iris = np.zeros((size, size))
    eye_places = []
    for left in (True, False):
        region = (yy > 950) & ((xx < 70) if left else (xx > size - 70))
        on = region & ~np.isnan(place[..., 0])
        cy, cx = yy[on].mean(), xx[on].mean()
        r = np.hypot(xx - cx, yy - cy)
        eyes |= region
        ring = np.clip((r - 2.6) / 1.2, 0, 1) * np.clip((7.6 - r) / 1.4, 0, 1)
        iris = np.maximum(iris, ring)
        eye_places.append(place[on].mean(0))
        print("eye", sex, round(cx, 1), round(cy, 1), eye_places[-1].round(3))
    Image.fromarray(np.dstack([np.full((size, size, 3), 255.0), iris * 235]).round().astype("u1")).save(
        os.path.join(OUT, "hero_%s_iris.webp" % sex), lossless=True)

    x, y, z = [np.nan_to_num(place[..., k], nan=-9.0) for k in range(3)]
    eye_y = np.mean([e[1] for e in eye_places])
    eye_x = np.mean([abs(e[0]) for e in eye_places])
    face = (z > 0.02) & (y > 1.36) & ~eyes
    noise = np.asarray(Image.fromarray((rng.random((128, 128)) * 255).astype("u1")).resize((size, size), Image.BICUBIC)).astype(float) / 255
    fine = rng.random((size, size))
    soft = lambda d, w: np.clip(0.5 - d / w, 0, 1)
    worn = np.clip(1.25 - 0.75 * noise - 0.25 * fine, 0, 1)

    def save(number, layers):
        rgb, a = np.zeros((size, size, 3)), np.zeros((size, size))
        for color, cover in layers:
            cover = cover * face
            a2 = cover + a * (1 - cover)
            rgb = np.where(a2[..., None] > 1e-6, (np.array(color, float) * cover[..., None] + rgb * (a * (1 - cover))[..., None]) / np.maximum(a2, 1e-6)[..., None], rgb)
            a = a2
        im = Image.fromarray(np.dstack([rgb, a * 255]).round().clip(0, 255).astype("u1"))
        im.save(os.path.join(OUT, "hero_%s_paint_%d.webp" % (sex, number)), quality=92, exact=True)

    def line(points, wide):
        d = np.full((size, size), 9.0)
        for (ax, ay), (bx, by) in zip(points, points[1:]):
            t = np.clip(((x - ax) * (bx - ax) + (y - ay) * (by - ay)) / ((bx - ax) ** 2 + (by - ay) ** 2), 0, 1)
            d = np.minimum(d, np.hypot(x - ax - t * (bx - ax), y - ay - t * (by - ay)))
        return d - wide

    e = eye_y
    # 1: an old cut across the brow and the cheek.
    cut = [(eye_x + 0.012, e + 0.040), (eye_x + 0.004, e + 0.012), (eye_x - 0.001, e - 0.018), (eye_x - 0.010, e - 0.052)]
    save(1, [((150, 78, 66), soft(line(cut, 0.0030), 0.0040) * 0.75), ((226, 176, 158), soft(line(cut, 0.0008), 0.0016) * 0.9)])
    # 2: red paint over the eyes, like the raiders fear it.
    save(2, [((118, 22, 18), soft(np.maximum(np.abs(y - e - 0.002) - 0.015 - 0.004 * (noise - 0.5), np.abs(x) - 0.075), 0.004) * worn * 0.92)])
    # 3: blue woad, three strokes on each cheek.
    strokes = np.zeros((size, size))
    for side in (-1, 1):
        for k in range(3):
            a = (side * 0.026, e - 0.026 - 0.0115 * k)
            b = (side * 0.064, e - 0.018 - 0.0130 * k)
            strokes = np.maximum(strokes, soft(line([a, b], 0.0030), 0.0025))
    save(3, [((36, 74, 122), strokes * worn * 0.95)])
    # 4: soot around the eyes, running down.
    dark = np.zeros((size, size))
    for side in (-1, 1):
        dark = np.maximum(dark, soft(np.hypot((x - side * eye_x) / 1.45, y - e) - 0.0155, 0.010))
        for k, off in enumerate((-0.010, 0.001, 0.011)):
            dark = np.maximum(dark, 0.85 * soft(line([(side * eye_x + off, e - 0.010), (side * eye_x + off * 1.1, e - 0.036 - 0.010 * ((k * 2) % 3))], 0.0018), 0.003))
    save(4, [((24, 21, 20), dark * np.clip(worn + 0.1, 0, 1) * 0.92)])


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    man, woman = Person("hero_m4"), Person("hero_f4")
    beards(man)
    for sex, hero in (("m", man), ("f", woman)):
        cuts(sex, hero)
        paint(sex, hero)
