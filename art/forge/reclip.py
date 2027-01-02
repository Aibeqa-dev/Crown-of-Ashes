"""Writes the clips of clips.npz into finished models, without building their meshes again.
The game plays the clips of art/motion_models/player.glb for everybody; its Idle was adjusted there and differs from clips.npz.
Usage: python3 reclip.py [--check] Chop,Mine,… model.glb…   With --check it only says how far these clips are from clips.npz."""
import json, os, struct, sys
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))


def reclip(path, clips, check):
    raw = bytearray(open(path, "rb").read())
    size = struct.unpack_from("<I", raw, 12)[0]
    doc = json.loads(raw[20:20 + size]); start = 20 + size + 8
    far = {}
    for a in doc.get("animations", []):
        for c in a["channels"]:
            key = "%s/%s" % (a["name"], doc["nodes"][c["target"]["node"]]["name"])
            if c["target"]["path"] == "translation":
                key += ".pos"
            if key not in clips:
                continue
            s = a["samplers"][c["sampler"]]; acc = doc["accessors"][s["output"]]; view = doc["bufferViews"][acc["bufferView"]]
            new = clips[key].astype("<f4")
            at = start + view.get("byteOffset", 0) + acc.get("byteOffset", 0)
            if (acc["count"], view.get("byteStride")) != (len(new), None):
                raise SystemExit("%s: %s has another length, build the model again" % (path, key))
            old = np.frombuffer(raw, "<f4", new.size, at).reshape(new.shape)
            far[a["name"]] = max(far.get(a["name"], 0), float(np.abs(old - new).max()))
            raw[at:at + new.nbytes] = new.tobytes()
    if not check:
        open(path, "wb").write(raw)
    return far


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if a != "--check"]
    names = args[0].split(",")
    clips = {k: v for k, v in np.load(os.path.join(HERE, "clips.npz")).items() if k.split("/")[0] in names}
    for path in args[1:]:
        print(path, {k: round(v, 3) for k, v in reclip(path, clips, "--check" in sys.argv).items() if v > 1e-5} or "same clips")
