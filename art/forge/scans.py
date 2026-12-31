"""Turns Poly Haven scans (CC0) into light game assets: bark, rocks, stump and branch.

Usage: python3 scans.py <folder with the downloaded scans> [courses | windfall | crags]. See README.md for the list. The ground is made by ground.py.
"""
import os, sys
import bpy, bmesh
import numpy as np
from PIL import Image, ImageDraw
from mathutils import Matrix, Vector
from scipy.ndimage import gaussian_filter

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = sys.argv[1]
NATURE = os.path.join(HERE, "../ash/nature")
N = 1024


def load(name, kind, size=N, mode="RGB"):
    folder = os.path.join(SRC, name)
    path = next(os.path.join(folder, f) for f in sorted(os.listdir(folder)) if f.startswith(kind + "."))
    return np.asarray(Image.open(path).convert(mode).resize((size, size), Image.LANCZOS)).astype(float) / 255


def bark():
    rgb = load("bark_brown_02", "Diffuse", 512)
    grey = rgb.mean(-1, keepdims=True)
    broad = gaussian_filter(grey[..., 0], 40, mode="wrap")[..., None]
    rgb = (grey + (rgb - grey) * 0.45) * (0.42 / broad) * [1.08, 0.98, 0.86]
    Image.fromarray((np.clip(rgb, 0, 1) * 255).astype("uint8")).save(f"{NATURE}/bark.jpg", quality=90)
    Image.fromarray((load("bark_brown_02", "nor_gl", 512) * 255).astype("uint8")).save(f"{NATURE}/bark_normal.jpg", quality=92, subsampling=0)
    rng = np.random.default_rng(3)
    img = Image.new("RGB", (512, 512), (214, 208, 194))
    d = ImageDraw.Draw(img)
    for _ in range(420):
        x, y, w = rng.integers(0, 512), rng.integers(0, 512), int(rng.gamma(2.0, 14))
        v = int(rng.uniform(120, 200))
        for o in (0, -512):
            d.rectangle((x + o, y, x + o + w, y + 1 + int(rng.random() * 2)), fill=(v, v - 6, v - 16))
    for _ in range(26):
        x, y, w = rng.integers(0, 512), rng.integers(10, 500), rng.integers(30, 120)
        for o in (0, -512):
            d.polygon([(x + o, y), (x + o + w / 2, y - 9), (x + o + w, y + 1), (x + o + w * 0.6, y + 9)], fill=(44, 40, 38))
    a = gaussian_filter(np.asarray(img).astype(float), (0.8, 0.8, 0), mode="wrap")
    a *= (1 + 0.05 * gaussian_filter(rng.normal(size=(512, 512)), 6, mode="wrap") * 6)[..., None]
    Image.fromarray(np.clip(a, 0, 255).astype("uint8")).save(f"{NATURE}/birch_bark.jpg", quality=90)


def pieces(name):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(SRC, name, name + ".gltf"))
    return sorted((o for o in bpy.data.objects if o.type == "MESH"), key=lambda o: o.name)


def settle(obj, width, budget, at=(0, 0), turn=0.0, sink=0.12, squash=1.0, swell=0.0):
    """A light copy that sits a little inside the ground. Blender keeps Z up."""
    new = obj.copy()
    new.data = obj.data.copy()
    bpy.context.collection.objects.link(new)
    new.data.transform(obj.matrix_world)
    new.matrix_world = Matrix.Identity(4)
    mod = new.modifiers.new("light", "DECIMATE")
    mod.ratio = min(1.0, budget / max(len(new.data.polygons), 1))
    data = bpy.data.meshes.new_from_object(new.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    co = np.array([v.co for v in data.vertices])
    lo, hi = co.min(0), co.max(0)
    scale = width / max(hi[0] - lo[0], hi[1] - lo[1])
    centre = Vector(((lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, lo[2] + (hi[2] - lo[2]) * sink))
    data.transform(Matrix.Translation((*at, 0)) @ Matrix.Rotation(turn, 4, "Z") @ Matrix.Diagonal((scale, scale, scale * squash, 1)) @ Matrix.Translation(-centre))
    if swell:
        # Thin twigs would vanish from the game camera.
        normals = [v.normal.copy() for v in data.vertices]
        for v, n in zip(data.vertices, normals):
            v.co += n * swell
    return data


def export(name, parts, texture, bump_map):
    bm = bmesh.new()
    for p in parts:
        bm.from_mesh(p)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bm.normal_update()
    uv_layer = bm.loops.layers.uv.active
    keys, pos, nrm, uv, idx = {}, [], [], [], []
    for f in bm.faces:
        tri = []
        for l in f.loops:
            key = (l.vert.index, round(l[uv_layer].uv.x, 5), round(l[uv_layer].uv.y, 5))
            if key not in keys:
                keys[key] = len(pos)
                c, n = l.vert.co, l.vert.normal
                pos.append((c.x, c.z, -c.y)), nrm.append((n.x, n.z, -n.y))
                uv.append((l[uv_layer].uv.x, 1 - l[uv_layer].uv.y))
            tri.append(keys[key])
        idx.append(tri)
    pos = np.array(pos)
    shade = np.repeat(np.clip(0.50 + 2.2 * pos[:, 1:2], 0.5, 1.0), 3, 1)
    import glb
    j = {"asset": {"version": "2.0", "generator": "Crown of Ashes | forge"}, "scene": 0,
         "scenes": [{"name": name, "nodes": [0]}], "nodes": [{"name": "Body", "mesh": 0}],
         "materials": [{"name": "base", "pbrMetallicRoughness": {"metallicFactor": 0, "roughnessFactor": 0.9,
             "baseColorTexture": {"index": 0}}, "normalTexture": {"index": 1}}],
         "images": [{"uri": texture}, {"uri": bump_map}], "samplers": [{"magFilter": 9729, "minFilter": 9987}],
         "textures": [{"source": 0, "sampler": 0}, {"source": 1, "sampler": 0}]}
    w = glb.Writer(j)
    s = {"pos": pos, "nrm": np.array(nrm), "uv": np.array(uv), "col": shade, "idx": np.array(idx), "material": 0}
    j["meshes"] = [{"name": "Body", "primitives": [glb.primitive(w, s, False)]}]
    w.save(os.path.join(NATURE, name + ".glb"))
    print(name, len(idx), "triangles", np.round(np.ptp(pos, 0), 2))


def maps(scan, name, size):
    folder = os.path.join(SRC, scan, "textures")
    find = lambda part: os.path.join(folder, next(f for f in sorted(os.listdir(folder)) if part in f))
    Image.open(find("_diff")).convert("RGB").resize((size, size), Image.LANCZOS).save(f"{NATURE}/{name}.jpg", quality=90)
    Image.open(find("_nor")).convert("RGB").resize((size, size), Image.LANCZOS).save(f"{NATURE}/{name}_normal.jpg", quality=92, subsampling=0)
    return f"{name}.jpg", f"{name}_normal.jpg"


def rocks():
    tex = maps("rock_moss_set_01", "boulder", 1024)
    r = pieces("rock_moss_set_01")
    export("rock", [settle(r[3], 0.78, 900, (-0.06, 0.05), 0.4, 0.10, 1.05), settle(r[2], 0.46, 350, (0.30, -0.24), 1.9, 0.12),
                    settle(r[5], 0.34, 250, (-0.33, -0.31), 4.0, 0.15)], *tex)
    export("rock_b", [settle(r[0], 0.86, 900, (0.04, 0.04), 1.2, 0.08, 1.25), settle(r[3], 0.42, 350, (-0.32, -0.26), 2.7, 0.12),
                      settle(r[4], 0.30, 250, (0.33, -0.30), 0.6, 0.15)], *tex)
    export("rock_c", [settle(r[4], 0.84, 900, (0.0, 0.10), 2.2, 0.08, 1.35), settle(r[5], 0.52, 400, (0.24, -0.26), 0.3, 0.10, 1.2)], *tex)
    export("ore_deposit", [settle(r[3], 0.70, 900, (0.05, 0.06), 3.4, 0.10, 0.95), settle(r[5], 0.44, 350, (-0.31, -0.16), 1.1, 0.12),
                           settle(r[2], 0.40, 300, (0.22, -0.34), 5.2, 0.12)], *tex)
    export("stone", [settle(r[2], 0.27, 200, (0, 0), 0.7, 0.10)], *tex)
    export("pebbles", [settle(r[2], 0.13, 60, (0.05, 0.02), 0.7, 0.2), settle(r[5], 0.10, 50, (-0.10, 0.06), 2.0, 0.2),
                       settle(r[4], 0.08, 40, (-0.01, -0.12), 3.0, 0.2)], *tex)


# Scans on the sheet of the crags, by quarter.
CRAGS = ["boulder_01", "namaqualand_boulder_03", "namaqualand_boulder_04", "rock_moss_set_02"]


def crags():
    """Large single boulders and the stones of the river banks. Four scans share one sheet, toned like the rocks above."""
    find = lambda scan, part: next(os.path.join(SRC, scan, "textures", f) for f in sorted(os.listdir(os.path.join(SRC, scan, "textures"))) if part in f)
    like = np.asarray(Image.open(f"{NATURE}/boulder.jpg").convert("RGB")).astype(float).mean((0, 1)) / 255
    color, normal = np.zeros((2 * N, 2 * N, 3)), np.zeros((2 * N, 2 * N, 3))
    bpy.ops.wm.read_factory_settings(use_empty=True)
    found = {}
    for quarter, scan in enumerate(CRAGS):
        at = (slice(quarter // 2 * N, (quarter // 2 + 1) * N), slice(quarter % 2 * N, (quarter % 2 + 1) * N))
        rgb = np.asarray(Image.open(find(scan, "_diff")).convert("RGB").resize((N, N), Image.LANCZOS)).astype(float) / 255
        grey = rgb.mean(-1, keepdims=True)
        # The red desert stones keep only a trace of their color. Wide stains go with it.
        broad = gaussian_filter(grey[..., 0], 60)[..., None]
        light = grey / (0.45 * broad + 0.55 * grey.mean())
        hue = 1 + (rgb / np.maximum(grey, 0.03) / (rgb.mean((0, 1)) / grey.mean()) - 1) * 0.30
        color[at] = np.clip(light, 0.12, 2.4) * hue * like * 1.2
        normal[at] = np.asarray(Image.open(find(scan, "_nor")).convert("RGB").resize((N, N), Image.LANCZOS)).astype(float) / 255
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=os.path.join(SRC, scan, scan + ".gltf"))
        parts = sorted((o for o in bpy.data.objects if o.type == "MESH" and o not in before), key=lambda o: o.name)
        for part in parts:
            # Some scans come with every face apart, and those cannot be made lighter.
            bm = bmesh.new()
            bm.from_mesh(part.data)
            bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
            bm.to_mesh(part.data)
            bm.free()
            uv = np.empty(len(part.data.loops) * 2)
            layer = part.data.uv_layers.active.data
            layer.foreach_get("uv", uv)
            uv = np.clip(uv.reshape(-1, 2), 0.002, 0.998)
            uv = (uv + [quarter % 2, 1 - quarter // 2]) * 0.5
            layer.foreach_set("uv", uv.ravel())
        found[scan] = parts
    Image.fromarray((np.clip(color, 0, 1) * 255).astype("uint8")).save(f"{NATURE}/crag.jpg", quality=90)
    Image.fromarray((normal * 255).astype("uint8")).save(f"{NATURE}/crag_normal.jpg", quality=92, subsampling=0)
    tex = ("crag.jpg", "crag_normal.jpg")
    block, slab, hulk, moss = found["boulder_01"][0], found["namaqualand_boulder_03"][0], found["namaqualand_boulder_04"][0], found["rock_moss_set_02"]
    export("rock_d", [settle(hulk, 1.00, 1100, (0.0, 0.03), 0.6, 0.10, 1.20), settle(moss[1], 0.30, 180, (0.36, -0.36), 0.9, 0.15)], *tex)
    export("rock_e", [settle(slab, 1.10, 1100, (0.0, 0.0), 2.1, 0.12, 1.30), settle(moss[5], 0.28, 160, (-0.40, 0.34), 2.9, 0.15)], *tex)
    export("rock_f", [settle(block, 1.04, 1100, (0.04, 0.02), 1.0, 0.08, 1.40), settle(moss[2], 0.36, 180, (-0.42, -0.34), 0.4, 0.15)], *tex)
    export("rock_g", [settle(moss[4], 0.98, 800, (0.10, 0.08), 0.2, 0.08, 1.35), settle(moss[6], 0.80, 500, (-0.22, -0.26), 1.4, 0.10, 1.05)], *tex)
    export("rock_h", [settle(hulk, 0.90, 800, (-0.06, 0.08), 3.6, 0.10, 1.35), settle(block, 0.54, 400, (0.34, -0.24), 5.0, 0.12)], *tex)
    # Washed stones lie flat and half in the silt.
    export("river_stones", [settle(moss[3], 0.40, 130, (0.02, 0.02), 0.3, 0.34, 0.75), settle(moss[0], 0.24, 80, (0.30, -0.12), 1.7, 0.32, 0.8),
                            settle(moss[5], 0.19, 60, (-0.25, 0.20), 2.6, 0.32, 0.8), settle(moss[1], 0.13, 40, (-0.17, -0.22), 4.0, 0.3),
                            settle(moss[2], 0.10, 40, (0.16, 0.28), 5.1, 0.3), settle(moss[0], 0.09, 30, (0.34, 0.14), 3.3, 0.3)], *tex)


def deadwood():
    tex = maps("tree_stump_01", "stump", 512)
    export("stump", [settle(pieces("tree_stump_01")[0], 0.56, 900, sink=0.02, squash=1.15)], *tex)
    tex = maps("dry_branches_medium_01", "deadwood", 512)
    b = pieces("dry_branches_medium_01")
    export("branch", [settle(b[0], 0.62, 420, (0, 0), 0.5, 0.0, 1.0, 0.027), settle(b[1], 0.50, 260, (0.03, 0.12), 2.0, 0.0, 1.0, 0.024)], *tex)


def windfall():
    """Mossy stumps and fallen trunks. They only decorate the woods."""
    tex = maps("tree_stump_02", "old_stump", 512)
    export("old_stump", [settle(pieces("tree_stump_02")[0], 0.66, 520, sink=0.02, squash=1.45)], *tex)
    for scan, name, budget in (("dead_tree_trunk", "fallen_log", 420), ("dead_tree_trunk_02", "old_log", 640)):
        tex = maps(scan, name, 512)
        export(name, [settle(pieces(scan)[0], 1.75, budget, sink=0.10, swell=0.026)], *tex)


def fabric():
    """Scanned grain for building materials. Grey, because the models carry the paint in vertex colors."""
    out = os.path.join(HERE, "../ash/fabric")
    for scan, name, mean, spread in (("rough_wood", "timber", 0.80, 0.15), ("rock_boulder_dry", "stone", 0.82, 0.13),
                                     ("rough_plaster_broken", "plaster", 0.88, 0.075)):
        grey = load(scan, "Diffuse", 512).mean(-1)
        grey = grey - 0.6 * gaussian_filter(grey, 60, mode="wrap")
        grey = np.clip((grey - grey.mean()) / grey.std(), -3.2, 1.5) * spread + mean
        Image.fromarray((np.clip(grey, 0, 1) * 255).astype("uint8")).convert("RGB").save(f"{out}/{name}_grain.png", optimize=True)
        Image.fromarray((load(scan, "nor_gl", 512) * 255).astype("uint8")).save(f"{out}/{name}_normal.png", optimize=True)


def courses():
    out = os.path.join(HERE, "../ash/fabric")
    # Masonry and straw keep a hint of their own colour. The slow stains are taken out, so the tiling does not show.
    for scan, name, mean, spread in (("castle_wall_slates", "masonry", 0.74, 0.20), ("thatch_roof_angled", "thatch", 0.72, 0.20)):
        c = load(scan, "Diffuse", 512)
        grey = c.mean(-1)
        hue = c.mean((0, 1)) / grey.mean()
        own = np.clip(c / np.maximum(grey, 0.02)[..., None] / hue, 0.75, 1.3) * (1.0, 0.985, 0.95)
        grey = grey - 0.8 * gaussian_filter(grey, 50, mode="wrap")
        grey = np.clip((grey - grey.mean()) / grey.std(), -2.8, 1.4) * spread + mean
        Image.fromarray((np.clip(grey[..., None] * own, 0, 1) * 255).astype("uint8")).save(f"{out}/{name}_grain.png", optimize=True)
        Image.fromarray((load(scan, "nor_gl", 512) * 255).astype("uint8")).save(f"{out}/{name}_normal.png", optimize=True)


if __name__ == "__main__":
    sys.path.insert(0, HERE)
    if sys.argv[2:] == ["courses"]:
        courses()
    elif sys.argv[2:] == ["windfall"]:
        windfall()
    elif sys.argv[2:] == ["crags"]:
        crags()
    else:
        bark(), rocks(), crags(), deadwood(), windfall(), fabric(), courses()
