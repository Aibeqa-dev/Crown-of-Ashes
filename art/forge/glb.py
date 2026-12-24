"""Writes GLB files: skinned figures with skeleton and clips, and plain models."""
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


def figure(out_path, surfaces, materials, textures, name, order, parent, rest, clips):
    """order: joint names with parents first. clips: arrays of moves.pack."""
    j = {"asset": {"version": "2.0", "generator": "Crown of Ashes | forge"}, "scene": 0}
    w = Writer(j)
    ids = {b: i + 1 for i, b in enumerate(order)}
    nodes = [{"name": name, "mesh": 0, "skin": 0}]
    for b in order:
        at = rest[b] - rest[parent[b]] if b in parent else rest[b]
        n = {"name": b, "translation": [float(x) for x in at]}
        kids = [ids[c] for c in order if parent.get(c) == b]
        if kids:
            n["children"] = kids
        nodes.append(n)
    j["nodes"], j["scenes"] = nodes, [{"nodes": [0, 1]}]
    bind = np.tile(np.eye(4, dtype="<f4"), (len(order), 1, 1))
    for i, b in enumerate(order):
        bind[i, 3, :3] = -rest[b]                   # column major
    j["skins"] = [{"joints": [ids[b] for b in order], "skeleton": 1, "inverseBindMatrices": w.array(bind.reshape(-1, 16), "MAT4", 5126)}]
    j["animations"] = []
    for clip in dict.fromkeys(k.split("/")[0] for k in clips):
        t = w.array(clips[clip + "/time"].astype("<f4"), "SCALAR", 5126, bounds=True)
        a = {"name": clip, "samplers": [], "channels": []}
        for k in clips:
            head, bone = k.split("/")
            if head != clip or bone == "time":
                continue
            move = bone.endswith(".pos")
            a["channels"].append({"sampler": len(a["samplers"]), "target": {"node": ids[bone.removesuffix(".pos")], "path": "translation" if move else "rotation"}})
            a["samplers"].append({"input": t, "output": w.array(clips[k].astype("<f4"), "VEC3" if move else "VEC4", 5126), "interpolation": "LINEAR"})
        j["animations"].append(a)
    j["images"] = [{"uri": t} for t in textures]
    j["samplers"] = [{"magFilter": 9729, "minFilter": 9987, "wrapS": 10497, "wrapT": 10497}]
    j["textures"] = [{"source": i, "sampler": 0} for i in range(len(textures))]
    j["materials"] = materials
    j["meshes"] = [{"name": name, "primitives": [primitive(w, s) for s in surfaces]}]
    w.save(out_path)
