"""Turns Poly Haven scans (CC0) into light game assets: ground layers, bark, rocks, stump and branch.

Usage: python3 scans.py <folder with the downloaded scans> [courses]. See README.md for the list.
"""
import os, sys
import bpy, bmesh
import numpy as np
from PIL import Image, ImageDraw
from mathutils import Matrix, Vector
from scipy.ndimage import gaussian_filter

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = sys.argv[1]
NATURE, GROUND = os.path.join(HERE, "../ash/nature"), os.path.join(HERE, "../nature")
N = 1024


def load(name, kind, size=N, mode="RGB"):
    folder = os.path.join(SRC, name)
    path = next(os.path.join(folder, f) for f in sorted(os.listdir(folder)) if f.startswith(kind + "."))
    return np.asarray(Image.open(path).convert(mode).resize((size, size), Image.LANCZOS)).astype(float) / 255


def meadow():
    """Painted, tileable grass seen from above: short strokes, bright ones on top."""
    rng = np.random.default_rng(6)
    over = 2
    size = N * over
    img = Image.new("RGB", (size, size), (60, 70, 34))
    height = Image.new("L", (size, size), 60)
    d, h = ImageDraw.Draw(img), ImageDraw.Draw(height)
    y, x = np.mgrid[0:64, 0:64] / 64 * 2 * np.pi
    flow = 1.4 * np.sin(x + 1.3 * np.sin(y)) + 1.1 * np.cos(2 * y + np.sin(x))
    patch = gaussian_filter(rng.normal(size=(64, 64)), 3.2, mode="wrap")
    patch /= patch.std()
    total = 26000
    for k in range(total):
        t = k / total
        px, py = rng.random(2)
        cell = int(py * 64), int(px * 64)
        a = flow[cell] + rng.normal(0, 0.75)
        length = rng.uniform(0.018, 0.042) * (1 + 0.18 * patch[cell])
        width = rng.uniform(0.0022, 0.0042)
        dx, dy = np.cos(a), np.sin(a)
        light = 0.62 + 0.50 * t + rng.normal(0, 0.09) + 0.05 * patch[cell]
        dry = rng.random() < 0.10 + 0.04 * patch[cell]
        base = np.array((150, 138, 74) if dry else (92, 116, 48)) * light
        color = tuple(int(min(255, max(0, c))) for c in base + rng.normal(0, 5, 3))
        for ox in (0, -1 if px > 0.5 else 1):
            for oy in (0, -1 if py > 0.5 else 1):
                cx, cy = px + ox, py + oy
                if not (-0.06 < cx < 1.06 and -0.06 < cy < 1.06):
                    continue
                pts = [((cx - dy * width) * size, (cy + dx * width) * size), ((cx + dy * width) * size, (cy - dx * width) * size),
                       ((cx + dx * length) * size, (cy + dy * length) * size)]
                d.polygon(pts, fill=color)
                h.polygon(pts, fill=int(70 + 170 * t))
    small = lambda i: np.asarray(i.resize((N, N), Image.LANCZOS)).astype(float) / 255
    return small(img), small(height)


def bump(height, strength):
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * strength
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * strength
    n = np.dstack([-dx, dy, np.ones_like(dx)])
    return n / np.linalg.norm(n, axis=-1, keepdims=True) * 0.5 + 0.5


def ground():
    """Two 2 x 3 sheets, imported as texture arrays. Colors are divided by their mean, so the shader sets the tone.

    The normal sheet keeps x and y in RG and the height in B.
    """
    grass, grass_height = meadow()
    layers = [(grass, grass_height, bump(gaussian_filter(grass_height, 0.8, mode="wrap"), 2.2), 0.45)]
    for name, keep in (("forest_leaves_02", 0.62), ("forest_ground_04", 0.5), ("ganges_river_pebbles", 0.75),
                       ("rock_boulder_dry", 0.55), ("park_dirt", 0.55)):
        height = load(name, "Displacement", mode="L")
        lo, hi = np.percentile(height, (2, 98))
        layers.append((load(name, "Diffuse"), np.clip((height - lo) / max(hi - lo, 1e-3), 0, 1), load(name, "nor_gl"), keep))
    color, normal = np.zeros((N * 3, N * 2, 3)), np.zeros((N * 3, N * 2, 3))
    for i, (rgb, height, n, keep) in enumerate(layers):
        # Remove broad lighting that would show as a repeating pattern.
        lum = rgb.mean(-1)
        broad = gaussian_filter(lum, 90, mode="wrap")
        rgb = rgb * (lum.mean() / broad)[..., None] ** 0.8
        rgb = rgb / rgb.mean((0, 1))
        grey = rgb.mean(-1, keepdims=True)
        rgb = np.clip((grey + (rgb - grey) * keep) * 0.5, 0, 1)
        at = (slice(i // 2 * N, (i // 2 + 1) * N), slice(i % 2 * N, (i % 2 + 1) * N))
        color[at] = rgb
        normal[at] = np.dstack([n[..., :2], height])
    Image.fromarray((color * 255).astype("uint8")).save(f"{GROUND}/ground_color.jpg", quality=92, subsampling=0)
    Image.fromarray((normal * 255).astype("uint8")).save(f"{GROUND}/ground_normal.jpg", quality=92, subsampling=0)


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
    bpy.ops.import_scene.gltf(filepath=os.path.join(SRC, name, "m.gltf"))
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


def deadwood():
    tex = maps("tree_stump_01", "stump", 512)
    export("stump", [settle(pieces("tree_stump_01")[0], 0.56, 900, sink=0.02, squash=1.15)], *tex)
    tex = maps("dry_branches_medium_01", "deadwood", 512)
    b = pieces("dry_branches_medium_01")
    export("branch", [settle(b[0], 0.62, 420, (0, 0), 0.5, 0.0, 1.0, 0.027), settle(b[1], 0.50, 260, (0.03, 0.12), 2.0, 0.0, 1.0, 0.024)], *tex)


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
    else:
        ground(), bark(), rocks(), deadwood(), fabric(), courses()
