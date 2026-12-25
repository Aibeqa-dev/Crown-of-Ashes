"""Refines the building GLBs: worn edges, timber/stone/plaster maps, baked soft shadow.

Reads the original models from a folder, writes to art/ash/buildings. Silhouette, bounds,
node names and clips stay the same.
"""
import glob, os, sys, zlib
import bpy, bmesh
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
import glb

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../ash/buildings")
TEX = ("timber", "stone", "plaster", "cloth", "metal")
ROUGH = {"timber": .86, "stone": .90, "plaster": .95, "cloth": .92, "metal": .45}
TILE = {"timber": .42, "stone": .38, "plaster": .75, "cloth": .22, "metal": .3}
NAMES = TEX + ("light",)
SHARP = ("light", "masonry")                        # built walls must meet without a groove
STEP = {"plaster": .11, "timber": .20}
TYPES = {5126: "<f4", 5123: "<u2", 5125: "<u4"}
WIDTHS = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


INSIDE = ((1 / 3, 1 / 3, 1 / 3), (.5, .5, 0), (.5, 0, .5), (0, .5, .5), (.7, .15, .15), (.15, .7, .15), (.15, .15, .7))


def unit(a):
    return a / np.maximum(np.linalg.norm(a, axis=-1, keepdims=True), 1e-12)


def fetch(j, blob, i):
    a = j["accessors"][i]
    v, n = j["bufferViews"][a["bufferView"]], WIDTHS[a["type"]]
    return np.frombuffer(blob, TYPES[a["componentType"]], a["count"] * n, v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, n)


def mute(c, mat, rng):
    """Kinder version of the source colour (linear)."""
    lum = c @ (.2126, .7152, .0722)
    if c[1] > c[0] * .8 or c[1] < c[0] * .3:       # leaves and paint keep their hue
        c = c * .85 + lum * .15
    elif mat == "timber":
        c = c * .35 + lum * np.array([1.42, .95, .60]) * .65
        c = .034 * np.array([1.3, 1, .75]) + c * 1.05
    elif mat in ("stone", "plaster"):
        c = (c * .86 + lum * .14) * (1.18 if mat == "stone" else 1.0)
    elif mat == "cloth":
        c = c * .8 + lum * .2
    return c * (1 + rng.uniform(-.10, .10) * (mat in ("timber", "stone")))


def pieces(P, I, U, C, source):
    """Splits a primitive into its solid parts."""
    q, inv = np.unique(np.round(P, 4), axis=0, return_inverse=True)
    t = inv.ravel()[I]
    n = len(q)
    _, lab = connected_components(coo_matrix((np.ones(len(t) * 2), (np.r_[t[:, 0], t[:, 1]], np.r_[t[:, 1], t[:, 2]])), (n, n)), False)
    lab = lab[t[:, 0]]
    order = np.argsort(lab, kind="stable")
    for ids in np.split(order, np.flatnonzero(np.diff(lab[order])) + 1):
        c = C[I[ids, 0], :3]
        u = U[I[ids]].mean((0, 1))
        if source == "light":
            mat = "light"
        elif source == "metal":
            mat = "metal"
        elif u[1] > .5:
            mat = "cloth"
        elif u[0] > .5:
            mat = "timber"
        else:
            mat = "plaster" if c.mean(0)[0] > .55 else "stone"
        yield mat, q, t[ids], c


def refine(mat, q, tri, col, rng):
    """One solid part: welded, chamfered, cut finely enough to hold the shadow."""
    bm = bmesh.new()
    used, idx = np.unique(tri, return_inverse=True)
    vs = [bm.verts.new(q[i]) for i in used]
    keys, ci = np.unique(np.round(col, 3), axis=0, return_inverse=True)
    for f, k in zip(idx.reshape(-1, 3), ci.ravel()):
        if len(set(f)) == 3:
            try:
                bm.faces.new([vs[i] for i in f]).material_index = int(k)
            except ValueError:
                pass
    bmesh.ops.dissolve_limit(bm, angle_limit=.02, verts=bm.verts[:], edges=bm.edges[:], delimit={"MATERIAL"})
    span = np.ptp(q[used], axis=0)
    length = np.array([e.calc_length() for e in bm.edges])
    axis = Vector(q[used][np.argmax(((q[used] - q[used][0]) ** 2).sum(1))] - q[used][0])
    if len(length):
        e = max(bm.edges, key=lambda e: e.calc_length())
        axis = e.verts[1].co - e.verts[0].co
    axis = np.array(axis.normalized() if axis.length else (0, 1, 0))
    if mat not in SHARP and span.max() > .035:
        bm.verts.ensure_lookup_table()
        thin = min((length[length > 1e-4]).min(initial=1), 1)
        size = min({"timber": .0075, "stone": .0065, "plaster": .004}.get(mat, .003), thin * (.13 if mat == "stone" and thin < .04 else .24))
        edges = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0) > .6]
        if mat == "stone" and thin < .5 * np.median(length):
            # Slabs and bricks stay tight: only their outline is worn, not the short edges.
            edges = [e for e in edges if e.calc_length() > thin * 1.4]
            if len(bm.verts) == 8:
                # Source tiles stand 2 mm apart and the walls glint through. Close the joints.
                mid = sum((v.co for v in bm.verts), Vector()) / 8
                sides = [(e.other_vert(bm.verts[0]).co - bm.verts[0].co) for e in bm.verts[0].link_edges]
                sides = [d.normalized() for d in sides if d.length > thin * 1.4]
                for v in bm.verts:
                    v.co += sum((d * (.0012 if (v.co - mid).dot(d) > 0 else -.0012) for d in sides), Vector())
        if edges and size > .0009:
            bmesh.ops.bevel(bm, geom=edges, offset=size, offset_type="OFFSET", segments=1, profile=.5, affect="EDGES", clamp_overlap=True)
    step = STEP.get(mat, .30)
    if mat != "light":
        for _ in range(4):
            long = [e for e in bm.edges if e.calc_length() > step * 1.5]
            if not long:
                break
            bmesh.ops.subdivide_edges(bm, edges=long, cuts=1, use_grid_fill=True)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bm.verts.index_update()
    pos = np.array([v.co for v in bm.verts])
    f = np.array([[v.index for v in t.verts] for t in bm.faces])
    k = np.array([t.material_index for t in bm.faces])
    bm.free()
    if not len(f):
        return None
    fn = np.cross(pos[f[:, 1]] - pos[f[:, 0]], pos[f[:, 2]] - pos[f[:, 0]])
    keep = np.linalg.norm(fn, axis=1) > 1e-10
    f, k, fn = f[keep], k[keep], fn[keep]
    if not len(f):
        return None
    # Large faces decide the normal, so only the chamfer looks rounded.
    flat = unit(fn)
    nrm = np.zeros((len(f), 3, 3))
    at = [[] for _ in pos]
    for i, t in enumerate(f):
        for v in t:
            at[v].append(i)
    area = np.linalg.norm(fn, axis=1)
    for i, t in enumerate(f):
        for c, v in enumerate(t):
            near = np.array(at[v])
            near = near[flat[near] @ flat[i] > .55]
            nrm[i, c] = (flat[near] * area[near, None] ** 1.5).sum(0)
    nrm = unit(nrm)
    corner = pos[f]
    shift = rng.uniform(0, 1, 2)
    if mat == "light":
        lo, hi = corner.min((0, 1)), corner.max((0, 1))
        size = hi - lo
        a, b = np.argsort(-size)[:2]
        a, b = (a, b) if b == 1 else (b, a)
        uv = np.stack([(corner[..., a] - lo[a]) / max(size[a], 1e-6), 1 - (corner[..., b] - lo[b]) / max(size[b], 1e-6)], -1)
    else:
        side = np.cross(flat, axis)
        end = np.linalg.norm(side, axis=1) < .35
        side[end] = np.cross(flat[end], np.roll(axis, 1))
        side = unit(side)
        along = np.where(end[:, None], np.cross(side, flat), axis)
        uv = np.stack([(corner * side[:, None]).sum(-1), (corner * along[:, None]).sum(-1)], -1) / TILE[mat] + shift
    colour = np.array([mute(c, mat, rng) for c in keys])[k] if mat not in ("light", "metal") else keys[k]
    return {"mat": mat, "pos": corner, "nrm": nrm, "uv": uv, "col": np.repeat(colour[:, None], 3, 1)}


def patches(p):
    """Slow uneven tone across large surfaces."""
    s = np.zeros(p.shape[:-1])
    for k, (a, w) in enumerate(((3.1, .5), (6.7, .35), (13.0, .25))):
        s += w * np.sin(p[..., 0] * a + k * 1.7 + 1.3 * np.sin(p[..., 1] * a * .8)) * np.sin(p[..., 2] * a * 1.1 + k + 1.1 * np.sin(p[..., 0] * a * .7)) + w * .5 * np.sin(p[..., 1] * a * 1.3 + p[..., 0] * a)
    return s


def shade(parts, offsets, cull=True, rays=30, reach=.42):
    pos = np.concatenate([p["pos"] + o for p, o in zip(parts, offsets)])
    tree = BVHTree.FromPolygons([Vector(v) for v in pos.reshape(-1, 3)], np.arange(len(pos) * 3).reshape(-1, 3).tolist())
    d0 = unit(np.random.default_rng(5).normal(size=(rays, 3)))
    for p, o in zip(parts, offsets):
        if p["mat"] == "light":
            continue
        P, N = (p["pos"] + o).reshape(-1, 3), p["nrm"].reshape(-1, 3)
        _, first, inv = np.unique(np.round(np.c_[P, N * .2], 3), axis=0, return_index=True, return_inverse=True)
        occ, blind = np.zeros(len(first)), np.zeros(len(first), bool)
        centre = p["pos"].mean(1)
        for k, i in enumerate(first):
            # Pulled a little to the face centre: corners often sit inside a neighbour.
            at = Vector(P[i] * .94 + (centre[i // 3] + o) * .06 + N[i] * .004)
            s = hits = 0
            for d in unit(d0 + N[i] * 1.02):
                h = tree.ray_cast(at, Vector(d), reach)
                if h[0] is not None:
                    hits += 1
                    s += 1 - (h[3] / reach) ** .7 * .85
                elif d[1] < 0 and at.y / -d[1] < reach:
                    s += .55 * (1 - at.y / -d[1] / reach)
            occ[k], blind[k] = s / rays, hits == rays
        a = 1 - np.clip(occ[inv.ravel()] * (.75 if p["mat"] == "plaster" else .95), 0, .68).reshape(-1, 3)
        P = P.reshape(-1, 3, 3)
        tone = np.stack([a ** .92, a, a ** 1.05], -1)
        dirt = .74 + .26 * np.clip(P[..., 1] / .30, 0, 1) ** .7
        spot = 1 + patches(P) * {"plaster": .10, "timber": .10, "stone": .09}.get(p["mat"], 0)
        p["col"] = p["col"] * tone * (dirt * spot)[..., None]
        if len(p["pos"]):
            calm(p)
        if cull and not p.get("keep"):
            # Backs of tiles and bricks, buried in the wall, are never seen.
            seen = ~blind[inv.ravel()].reshape(-1, 3).all(1)
            for i in np.flatnonzero(~seen):
                q, n = p["pos"][i] + o, p["nrm"][i].mean(0)
                seen[i] = any(any(tree.ray_cast(Vector(np.array(w) @ q + n * .004), Vector(d), reach)[0] is None for d in unit(d0 + n * 1.02)) for w in INSIDE)
            for key in ("pos", "nrm", "uv", "col"):
                p[key] = p[key][seen]


def calm(p, reach=.014):
    """One tone across every sliver: antialiasing stretches a steep gradient into white sparks."""
    pos, inv = np.unique(np.round(p["pos"].reshape(-1, 3), 4), axis=0, return_inverse=True)
    t = inv.reshape(-1, 3)
    e = np.concatenate([t[:, [0, 1]], t[:, [1, 2]], t[:, [2, 0]]])
    e = e[np.linalg.norm(pos[e[:, 0]] - pos[e[:, 1]], axis=1) < reach]
    _, lab = connected_components(coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), (len(pos),) * 2), False)
    lab = lab[inv.ravel()]
    c = p["col"].reshape(-1, 3)
    seen = c.mean(1) ** 3 + 1e-9                    # corners buried in a neighbour count less
    n = np.bincount(lab, seen)
    p["col"] = np.stack([np.bincount(lab, c[:, k] * seen) / n for k in range(3)], 1)[lab].reshape(-1, 3, 3)


def weld(parts, mat):
    rows = [p for p in parts if p["mat"] == mat]
    if not rows:
        return None
    a = np.concatenate([np.concatenate([p[k].reshape(-1, p[k].shape[-1]) for p in rows]) for k in ("pos",)])
    n, u, c = (np.concatenate([p[k].reshape(-1, p[k].shape[-1]) for p in rows]) for k in ("nrm", "uv", "col"))
    _, first, inv = np.unique(np.round(np.c_[a * 1e4, n * 200, u * 1e3, c * 500]).astype(int), axis=0, return_index=True, return_inverse=True)
    return {"pos": a[first], "nrm": n[first], "uv": u[first], "col": c[first], "idx": inv.reshape(-1, 3), "material": NAMES.index(mat)}


def materials(light):
    out = []
    for i, name in enumerate(TEX):
        out.append({"name": name, "pbrMetallicRoughness": {"metallicFactor": .6 if name == "metal" else 0, "roughnessFactor": ROUGH[name],
            "baseColorTexture": {"index": i * 2}}, "normalTexture": {"index": i * 2 + 1, "scale": .8}})
    m = dict(light or {"name": "light", "pbrMetallicRoughness": {}})
    m["pbrMetallicRoughness"] = {**m["pbrMetallicRoughness"], "baseColorTexture": {"index": len(TEX) * 2}}
    if "emissiveFactor" in m:
        m["emissiveTexture"] = {"index": len(TEX) * 2}
    out.append(m)
    return out


def build(path):
    name = os.path.basename(path)[:-4]
    j, blob = glb.read(path)
    rng = np.random.default_rng(zlib.crc32(name.encode()))
    clips = {i: (fetch(j, blob, i), j["accessors"][i]["type"]) for a in j.get("animations", []) for s in a["samplers"] for i in (s["input"], s["output"])}
    light = next((dict(m) for m in j["materials"] if m["name"] == "light"), None)
    groups, before = [], 0
    for node in j["nodes"]:
        if "mesh" not in node:
            continue
        parts, box = [], []
        for p in j["meshes"][node["mesh"]]["primitives"]:
            P, U, C = (fetch(j, blob, p["attributes"][k]) for k in ("POSITION", "TEXCOORD_0", "COLOR_0"))
            I = fetch(j, blob, p["indices"]).reshape(-1, 3).astype(int)
            before += len(I)
            box.append((P.min(0), P.max(0)))
            for piece in pieces(P.astype(float), I, U, C.astype(float), j["materials"][p["material"]]["name"]):
                r = refine(*piece, rng)
                if r:
                    if r["mat"] == "light" and node.get("name") == "Embers" or r["mat"] == "light" and name in ("campfire", "bonfire", "torch"):
                        r["uv"] = .5 + (r["uv"] - .5) * .02 + (.06, 0)
                    parts.append(r)
        # Chamfers must not move the outer bounds.
        lo, hi = np.min([b[0] for b in box], 0), np.max([b[1] for b in box], 0)
        now = np.concatenate([p["pos"].reshape(-1, 3) for p in parts])
        a, b = now.min(0), now.max(0)
        for p in parts:
            p["pos"] = lo + (p["pos"] - a) * (hi - lo) / np.maximum(b - a, 1e-9)
        groups.append((node, parts))
    shade([p for _, g in groups for p in g], [np.array(n.get("translation", (0, 0, 0))) for n, g in groups for _ in g], not clips)
    w = glb.Writer(j)
    ids = {i: w.array(a[:, 0] if kind == "SCALAR" else a, kind, 5126, bounds=kind == "SCALAR") for i, (a, kind) in clips.items()}
    for a in j.get("animations", []):
        for s in a["samplers"]:
            s["input"], s["output"] = ids[s["input"]], ids[s["output"]]
    used = [m for m in NAMES if any(p["mat"] == m for _, g in groups for p in g)]
    mats = materials(light)
    files = [f"../fabric/{t}_{k}.png" for t in TEX for k in ("grain", "normal")] + ["../fabric/window_glow.png"]
    need = [i for i, f in enumerate(files) if any(f"/{m}_" in f for m in used) or ("glow" in f and "light" in used)]
    remap = {old: new for new, old in enumerate(need)}
    final = []
    for m in used:
        d = mats[NAMES.index(m)]
        d["pbrMetallicRoughness"]["baseColorTexture"] = {"index": remap[d["pbrMetallicRoughness"]["baseColorTexture"]["index"]]}
        for k in ("normalTexture", "emissiveTexture"):
            if k in d:
                d[k] = {**d[k], "index": remap[d[k]["index"]]}
        final.append(d)
    j["materials"], j["images"] = final, [{"uri": files[i]} for i in need]
    j["samplers"] = [{"magFilter": 9729, "minFilter": 9987, "wrapS": 10497, "wrapT": 10497}]
    j["textures"] = [{"source": i, "sampler": 0} for i in range(len(need))]
    meshes, after = [], 0
    for node, parts in groups:
        prims = []
        for m in used:
            s = weld(parts, m)
            if s:
                s["material"] = used.index(m)
                after += len(s["idx"])
                prims.append(glb.primitive(w, s, skinned=False))
        old = j["meshes"][node["mesh"]].get("name", name)
        node["mesh"] = len(meshes)
        meshes.append({"name": old, "primitives": prims})
    j["meshes"] = meshes
    j["asset"]["generator"] = "Crown of Ashes | forge"
    w.save(os.path.join(OUT, name + ".glb"))
    print(name, before, "->", after, "triangles", os.path.getsize(os.path.join(OUT, name + ".glb")) // 1024, "KB", used)


if __name__ == "__main__":
    for f in sorted(glob.glob(sys.argv[1] + "/*.glb")):
        if len(sys.argv) < 3 or os.path.basename(f)[:-4] in sys.argv[2:]:
            build(f)
