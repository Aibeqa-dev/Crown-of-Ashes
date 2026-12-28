"""Builds the food that has no scan or older model: art/ash/loot/{raw_chicken,roast_chicken,fried_eggs}.glb.
The grain atlas is taken from raw_meat.glb: flesh in the upper left quarter, wood in the upper right, smooth below.
Usage: python3 loot.py [names], then relief.gd for the inventory thumbnails."""
import json, os, struct, sys
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "../ash/loot")
FLESH, WOOD, SMOOTH = (0, 0), (.5, 0), (0, .5)


def linear(h):
    c = np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)]) / 255
    return np.where(c <= .04045, c / 12.92, ((c + .055) / 1.055) ** 2.4)


def turned(rows, sides=12):
    """Closed solid around Y from (radius, height) rows, bottom to top."""
    a = np.arange(sides) / sides * 2 * np.pi
    P = np.array([[r * np.cos(t), y, r * np.sin(t)] for r, y in rows for t in a])
    n, f = len(rows), []
    for i in range(n - 1):
        for k in range(sides):
            q, w = i * sides + k, i * sides + (k + 1) % sides
            f += [[q, q + sides, w], [w, q + sides, w + sides]]
    for row, flip in ((0, False), (n - 1, True)):
        for k in range(1, sides - 1):
            t = [row * sides, row * sides + k, row * sides + k + 1]
            f.append(t[::-1] if flip else t)
    return P, np.array(f)


def ball(size, sides=10, rings=7, lumps=0.0, seed=1):
    t = np.linspace(-.5, .5, rings) * np.pi * .94
    P, f = turned([(np.cos(a), np.sin(a)) for a in t], sides)
    P = P * (1 + lumps * np.random.default_rng(seed).uniform(-1, 1, len(P))[:, None])
    return P * size, f


def limb(a, b, ra, rb, sides=8):
    """Rounded limb from a to b."""
    a, b = np.array(a, float), np.array(b, float)
    P, f = turned([(ra * .55, -.12), (ra, .1), (ra * .95, .4), (rb, .85), (rb * .6, 1)], sides)
    y = b - a
    d = y / np.linalg.norm(y)
    x = np.cross(d, [.3, 1, .2]); x /= np.linalg.norm(x)
    return a + P[:, :1] * x + P[:, 1:2] * y + P[:, 2:] * np.cross(x, d), f


def tilt(P, x):
    c, s = np.cos(x), np.sin(x)
    return P @ np.array([[1, 0, 0], [0, c, s], [0, -s, c]])


def board():
    return [(*turned([(.225, 0), (.24, .008), (.24, .026), (.225, .034)], 18), "7d4a2c", WOOD, 0)]


def bird(skin, tip, bone, lift):
    """A plucked bird on its back, legs towards +Z."""
    up = np.array([0, lift, 0])
    P, f = ball((.108, .082, .135), 12, 9, .02)
    P[:, 0] *= 1 - .9 * np.clip(-P[:, 2], 0, 1)
    o = [(P + up + [0, .08, 0], f, skin, FLESH, .3)]
    for s in (-1, 1):
        hip, knee, end = np.array([s * .078, .072, .03]), np.array([s * .062, .098, .150]), np.array([s * .05, .118, .200])
        o.append((*limb(hip + up, knee + up, .050, .022), skin, FLESH, .3))
        o.append((*limb(knee + up - [0, 0, .01], end + up, .011, .011, 6), bone, SMOOTH, 0))
        P, f = ball((.018, .016, .014), 7, 5)
        o.append((P + end + up, f, bone, SMOOTH, 0))
        o.append((*limb(np.array([s * .088, .085, -.065]) + up, np.array([s * .128, .055, .015]) + up, .028, .018), skin, FLESH, .3))
        o.append((*limb(np.array([s * .128, .055, .015]) + up, np.array([s * .100, .045, -.055]) + up, .019, .010), tip, FLESH, .3))
    return o


def raw_chicken():
    return bird("eab69a", "d99a80", "efe2c4", 0)


def roast_chicken():
    o = board() + bird("b8662a", "7a3a18", "e6d3a6", .026)
    for i, a in enumerate((2.3, 2.75, 3.5, 4.0)):
        P, f = ball((.034, .010, .018), 7, 5, .1, i)
        o.append((P + [.19 * np.cos(a), .042, .19 * np.sin(a)], f, "4f7a2e", FLESH, 0))
    return o


def fried_eggs():
    P, f = turned([(.17, .0), (.205, .012), (.222, .045), (.208, .045), (.185, .020)], 20)
    o = [(P, f, "34363a", SMOOTH, 0)]
    o.append((*limb((0, .040, .215), (0, .062, .40), .017, .014, 8), "6b4426", WOOD, 0))
    for i, (x, z, r) in enumerate(((-.070, -.035, .098), (.078, .045, .092))):
        P, f = turned([(1, 0), (1.0, .5), (.82, .9), (.4, 1)], 13)
        wave = 1 + .13 * np.sin(np.arctan2(P[:, 2], P[:, 0]) * 3 + i * 2)
        P = np.stack([P[:, 0] * r * wave + x, P[:, 1] * .014 + .019, P[:, 2] * r * wave + z], 1)
        o.append((P, f, "f3ead6", SMOOTH, 0))
        P, f = ball((.038, .026, .038), 11, 7)
        o.append((P + [x + .006, .036, z - .004], f, "e8961e", SMOOTH, 0))
    return o


def write(name, parts):
    pos, nrm, col, uv = [], [], [], []
    for P, f, paint, quarter, shade in parts:
        T = P[f]
        n = np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0])
        size = np.linalg.norm(n, axis=1)
        T, n = T[size > 1e-9], n[size > 1e-9] / size[size > 1e-9][:, None]
        lo, hi = P.min(0), P.max(0)
        # The side that a face looks along picks the plane of its texture.
        axis = np.abs(n).argmax(1)
        plane = np.array([[2, 1], [0, 2], [0, 1]])[axis]
        flat = np.take_along_axis(T, np.repeat(plane[:, None], 3, 1), 2)
        uv.append((np.array(quarter) + .02 + np.clip((flat + .45) / .9, 0, 1) * .46).reshape(-1, 2))
        k = 1 - shade * (1 - (T[..., 1:2] - lo[1]) / (hi[1] - lo[1]))
        col.append((linear(paint) * k).reshape(-1, 3))
        pos.append(T.reshape(-1, 3)); nrm.append(np.repeat(n, 3, 0))
    pos, nrm, col, uv = map(np.concatenate, (pos, nrm, col, uv))
    pos[:, 1] -= pos[:, 1].min()

    raw = open(os.path.join(OUT, "raw_meat.glb"), "rb").read()
    size = struct.unpack("<I", raw[12:16])[0]
    source = json.loads(raw[20:20 + size])
    view = source["bufferViews"][source["images"][0]["bufferView"]]
    grain = raw[28 + size + view["byteOffset"]:][:view["byteLength"]]
    chunks = [a.astype("<f4").tobytes() for a in (pos, nrm, col, uv)] + [np.arange(len(pos), dtype="<u4").tobytes(), grain]
    blob, views = b"", []
    for c in chunks:
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(c)})
        blob += c + b"\0" * (-len(c) % 4)
    kinds = [(pos, "VEC3"), (nrm, "VEC3"), (col, "VEC3"), (uv, "VEC2")]
    j = {"asset": {"version": "2.0", "generator": "Crown of Ashes | forge"}, "scene": 0,
        "scenes": [{"name": name, "nodes": [0]}], "nodes": [{"name": "Body", "mesh": 0}],
        "meshes": [{"name": "Body", "primitives": [{"attributes": {"POSITION": 0, "NORMAL": 1, "COLOR_0": 2, "TEXCOORD_0": 3}, "indices": 4, "material": 0}]}],
        "materials": source["materials"], "textures": source["textures"],
        "images": [{"bufferView": 5, "mimeType": "image/png", "name": name + "_grain"}],
        "bufferViews": views, "buffers": [{"byteLength": len(blob)}],
        "accessors": [{"bufferView": i, "componentType": 5126, "count": len(a), "type": t,
            "min": a.min(0).astype("<f4").tolist(), "max": a.max(0).astype("<f4").tolist()} for i, (a, t) in enumerate(kinds)]
            + [{"bufferView": 4, "componentType": 5125, "count": len(pos), "type": "SCALAR", "min": [0], "max": [len(pos) - 1]}]}
    text = json.dumps(j, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    with open(os.path.join(OUT, name + ".glb"), "wb") as out:
        out.write(struct.pack("<III", 0x46546C67, 2, 28 + len(text) + len(blob)) + struct.pack("<II", len(text), 0x4E4F534A)
            + text + struct.pack("<II", len(blob), 0x004E4942) + blob)
    print(name, len(pos) // 3, "triangles", pos.min(0).round(3), pos.max(0).round(3))


def repaint(name, source, gain):
    """A copy of an older model in another colour."""
    raw = open(os.path.join(OUT, source + ".glb"), "rb").read()
    size = struct.unpack("<I", raw[12:16])[0]
    j, blob = json.loads(raw[20:20 + size]), bytearray(raw[28 + size:])
    a = j["accessors"][j["meshes"][0]["primitives"][0]["attributes"]["COLOR_0"]]
    at = j["bufferViews"][a["bufferView"]]["byteOffset"]
    c = np.frombuffer(bytes(blob[at:at + a["count"] * 12]), "<f4").reshape(-1, 3)
    # Dark straps and bones keep their own colour.
    red = np.clip((c[:, :1] - c[:, 2:]) * 4, 0, 1)
    c = np.clip(c * (1 - red) + c * np.array(gain) * red, 0, 1).astype("<f4")
    blob[at:at + a["count"] * 12] = c.tobytes()
    a["min"], a["max"] = c.min(0).tolist(), c.max(0).tolist()
    j["images"][0]["name"] = name + "_grain"
    j["scenes"][0]["name"] = name
    text = json.dumps(j, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    with open(os.path.join(OUT, name + ".glb"), "wb") as out:
        out.write(struct.pack("<III", 0x46546C67, 2, 28 + len(text) + len(blob)) + struct.pack("<II", len(text), 0x4E4F534A)
            + text + struct.pack("<II", len(blob), 0x004E4942) + blob)
    print(name, "from", source)


COPIES = {"raw_venison": ("raw_meat", (.55, .42, .50)), "roast_venison": ("roast_meat", (.55, .55, .60)),
    "deer_hide": ("pig_hide", (.62, 1.0, 1.1)), "wolf_hide": ("pig_hide", (.44, 1.12, 2.9)), "bear_hide": ("pig_hide", (.36, .46, .52))}
ITEMS = {"raw_chicken": raw_chicken, "roast_chicken": roast_chicken, "fried_eggs": fried_eggs}
for item in sys.argv[1:] or [*ITEMS, *COPIES]:
    if item in COPIES:
        repaint(item, *COPIES[item])
    else:
        write(item, ITEMS[item]())
