"""Replaces the skinned mesh of a character GLB. Skeleton and clips stay untouched."""
import json, struct
import numpy as np


def read(path):
    b = open(path, "rb").read()
    n = struct.unpack("<I", b[12:16])[0]
    return json.loads(b[20:20 + n]), b[20 + n + 8:]


class Writer:
    def __init__(self, j):
        self.j, self.blob = j, bytearray()
        j["bufferViews"], j["accessors"] = [], []

    def raw(self, data, target=None):
        while len(self.blob) % 4:
            self.blob.append(0)
        view = {"buffer": 0, "byteOffset": len(self.blob), "byteLength": len(data)}
        if target:
            view["target"] = target
        self.j["bufferViews"].append(view)
        self.blob += data
        return len(self.j["bufferViews"]) - 1

    def array(self, a, kind, comp, target=None, bounds=False, normalized=False):
        a = np.ascontiguousarray(a)
        acc = {"bufferView": self.raw(a.tobytes(), target), "componentType": comp, "count": len(a), "type": kind}
        if bounds:
            acc["min"], acc["max"] = [float(x) for x in np.atleast_1d(a.min(0))], [float(x) for x in np.atleast_1d(a.max(0))]
        if normalized:
            acc["normalized"] = True
        self.j["accessors"].append(acc)
        return len(self.j["accessors"]) - 1

    def save(self, path):
        while len(self.blob) % 4:
            self.blob.append(0)
        self.j["buffers"] = [{"byteLength": len(self.blob)}]
        t = json.dumps(self.j, separators=(",", ":"), ensure_ascii=False).encode()
        t += b" " * (-len(t) % 4)
        open(path, "wb").write(struct.pack("<III", 0x46546C67, 2, 28 + len(t) + len(self.blob))
            + struct.pack("<II", len(t), 0x4E4F534A) + t + struct.pack("<II", len(self.blob), 0x004E4942) + bytes(self.blob))


def primitive(w, s, skinned=True):
    at = {"POSITION": w.array(s["pos"].astype("<f4"), "VEC3", 5126, 34962, True),
          "NORMAL": w.array(s["nrm"].astype("<f4"), "VEC3", 5126, 34962),
          "TEXCOORD_0": w.array(s["uv"].astype("<f4"), "VEC2", 5126, 34962),
          "COLOR_0": w.array(np.c_[np.clip(s["col"], 0, 1) * 65535, np.full(len(s["pos"]), 65535)].astype("<u2"), "VEC4", 5123, 34962, normalized=True)}
    if skinned:
        at["JOINTS_0"] = w.array(s["joints"].astype("<u2"), "VEC4", 5123, 34962)
        at["WEIGHTS_0"] = w.array(s["weights"].astype("<f4"), "VEC4", 5126, 34962)
    return {"attributes": at, "indices": w.array(s["idx"].astype("<u4").ravel(), "SCALAR", 5125, 34963), "material": s["material"]}


def replace_mesh(rig_path, out_path, surfaces, materials, textures, name):
    j, blob = read(rig_path)
    acc, views = j["accessors"], j["bufferViews"]
    keep = [s for a in j["animations"] for s in a["samplers"]]
    old = {}
    ids = {s[k] for s in keep for k in ("input", "output")} | {k["inverseBindMatrices"] for k in j["skins"]}
    size = {"SCALAR": 1, "VEC3": 3, "VEC4": 4, "MAT4": 16}
    for i in sorted(ids):
        a = acc[i]
        assert a["componentType"] == 5126
        o = views[a["bufferView"]].get("byteOffset", 0) + a.get("byteOffset", 0)
        n = size[a["type"]]
        old[i] = np.frombuffer(blob, "<f4", a["count"] * n, o).reshape(a["count"], n)
        kind = a["type"]
        old[i] = (old[i][:, 0] if n == 1 else old[i], kind)
    w = Writer(j)
    new = {i: w.array(a, kind, 5126, bounds=kind == "SCALAR") for i, (a, kind) in old.items()}
    for s in keep:
        s["input"], s["output"] = new[s["input"]], new[s["output"]]
    for k in j["skins"]:
        k["inverseBindMatrices"] = new[k["inverseBindMatrices"]]
    j["images"] = [{"uri": t} for t in textures]
    j["samplers"] = [{"magFilter": 9729, "minFilter": 9987, "wrapS": 10497, "wrapT": 10497}]
    j["textures"] = [{"source": i, "sampler": 0} for i in range(len(textures))]
    j["materials"] = materials
    j["meshes"] = [{"name": name, "primitives": [primitive(w, s) for s in surfaces]}]
    j["asset"]["generator"] = "Crown of Ashes | forge"
    w.save(out_path)
