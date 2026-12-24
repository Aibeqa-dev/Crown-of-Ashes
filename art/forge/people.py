"""Builds art/ash/people/*.glb. Usage: MPFB_DATA=... python3 people.py [names]"""
import os, sys
import bpy  # provides mathutils
import numpy as np
from mathutils import Vector
import glb
from human import Base, WIDTH, BONES, BI, unit, smooth
from wear import *
from figure import *
import rig

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "../ash/people")
TEX = ["cloth", "leather", "metal", "mail", "hair"]
#        name      texture  metallic roughness normal strength
MATS = [("cloth", "cloth", 0, .92, .35), ("base", "leather", 0, .76, .35), ("metal", "metal", .35, .38, .4),
        ("skin", None, 0, .62, 0), ("legs", "cloth", 0, .92, .35), ("hair", "hair", 0, .66, .8),
        ("mail", "mail", .30, .48, 1.0), ("eye", None, 0, .18, 0)]


def materials():
    out = []
    for name, tex, metal, rough, strength in MATS:
        m = {"name": name, "pbrMetallicRoughness": {"metallicFactor": metal, "roughnessFactor": rough}}
        if tex:
            i = TEX.index(tex)
            m["pbrMetallicRoughness"]["baseColorTexture"] = {"index": i * 2}
            m["normalTexture"] = {"index": i * 2 + 1, "scale": strength}
        out.append(m)
    return out


def ambient(parts, rays=28, reach=.28, trim=True):
    """Baked soft shadow for every vertex."""
    t = merge([_plain(p) for p in parts]).bvh()
    # Cloth moves, so it can bare whatever it covers in the drafted pose.
    fixed = [p for p in parts if not getattr(p, "hang", None)]
    still = merge([_plain(p) for p in fixed]).bvh() if trim and fixed else None
    d0 = unit(RNG(5).normal(size=(rays, 3)))
    out = []
    for p in parts:
        n = p.normals()
        _, first, inv = np.unique(np.round(p.pos, 4), axis=0, return_index=True, return_inverse=True)
        occ, blind = np.zeros(len(first)), np.zeros(len(first), bool)
        for k, i in enumerate(first):
            nn = n[i]
            o = Vector(p.pos[i] + nn * .0035)
            s = hits = 0
            for d in unit(d0 + nn * 1.02):
                h = t.ray_cast(o, Vector(d), reach)
                if h[0] is not None:
                    hits += 1
                    s += 1 - (h[3] / reach) ** .8 * .8
            occ[k] = s / rays
            if still and hits == rays and p.mat not in ("skin", "eye") and not getattr(p, "hang", None):
                blind[k] = all(still.ray_cast(o, Vector(d), reach)[0] is not None for d in unit(d0 + nn * 1.02))
        occ = occ[inv.ravel()]
        # Faces buried under other layers are never seen.
        if p.mat not in ("skin", "eye"):
            keep = ~(blind[inv.ravel()][p.f].all(1))
            p.f = p.f[keep]
        out.append(1 - np.clip(occ * 1.15, 0, .80))
    return out


def _plain(p):
    q = Part(p.pos, p.f, p.w, p.mat, p.col)
    return q


def linear(c):
    c = np.clip(c, 0, 1)
    return np.where(c <= .04045, c / 12.92, ((c + .055) / 1.055) ** 2.4)


def surfaces(parts, stretch=(1 / WIDTH, 1, 1), skinned=True, dirt=True, height=None, index=None):
    ao = ambient(parts, trim=skinned)
    out = []
    names = index or [m[0] for m in MATS]
    for mi, mat in enumerate(names):
        rows = [(p, a) for p, a in zip(parts, ao) if p.mat == mat]
        if not rows:
            continue
        P, N, U, C, W, I, off = [], [], [], [], [], [], 0
        for p, a in rows:
            col = p.col
            n = p.normals()
            if mat not in ("skin", "eye", "hair"):
                # Light worn edges, dark creases.
                e = np.concatenate([p.f[:, [0, 1]], p.f[:, [1, 2]], p.f[:, [2, 0]]])
                s = np.zeros_like(p.pos)
                np.add.at(s, e[:, 0], p.pos[e[:, 1]]); np.add.at(s, e[:, 1], p.pos[e[:, 0]])
                g = np.bincount(e.ravel(), minlength=len(p.pos))[:, None]
                k = -((s / np.maximum(g, 1) - p.pos) * n).sum(1) * (g[:, 0] < 24)
                col = col * (1 + np.clip(k * 55, -.30, .34) + .10 * n[:, 1])[:, None]
            strength = .55 if mat in ("skin", "eye") else 1.0
            shade = 1 - (1 - a) * strength
            tone = np.stack([shade ** (.86 if mat == "skin" else .96), shade, shade ** 1.03], 1)
            col = linear(col) * tone
            if dirt:
                col = col * (.80 + .20 * smooth(.0, .30, p.pos[:, 1]))[:, None]
            tri = p.f
            fn = np.cross(p.pos[tri[:, 1]] - p.pos[tri[:, 0]], p.pos[tri[:, 2]] - p.pos[tri[:, 0]])
            ok = np.linalg.norm(fn, axis=1) > 1e-12
            tri, fn = tri[ok], unit(fn[ok])
            if p.uv is not None and not p.flat:
                pos, nr, uv, cc, ww, ix = p.pos, n, p.uv, col, p.w, tri
            else:
                axis = np.argmax(np.abs(fn) * (1, .8, 1), 1)
                key = tri.ravel() * 3 + np.repeat(axis, 3)
                if p.flat:
                    key = np.arange(len(key))
                u, first, inv = np.unique(key, return_index=True, return_inverse=True)
                vi, ax = tri.ravel()[first], np.repeat(axis, 3)[first]
                pos, cc, ww = p.pos[vi], col[vi], p.w[vi]
                nr = np.repeat(fn, 3, 0)[first] if p.flat else n[vi]
                q = pos / p.tile
                uv = np.where((ax == 0)[:, None], q[:, [2, 1]], np.where((ax == 1)[:, None], q[:, [0, 2]], q[:, [0, 1]])) * (1, -1)
                ix = inv.reshape(-1, 3)
            P.append(pos); N.append(nr); U.append(uv); C.append(cc); W.append(ww); I.append(ix + off); off += len(pos)
        P, N, U, C, W, I = (np.concatenate(x) for x in (P, N, U, C, W, I))
        s = {"pos": P * stretch, "nrm": unit(N / stretch), "uv": U, "col": C, "idx": I, "material": mi}
        if skinned:
            top = np.argsort(-W, 1)[:, :4]
            ww = np.take_along_axis(W, top, 1)
            ww[ww < .02] = 0
            ww /= ww.sum(1, keepdims=True)
            s["joints"], s["weights"] = np.where(ww > 0, top, 0), ww
        out.append(s)
    return out


# -- cast of characters ---------------------------------------------------
def male(muscle=.5, weight=0.0, old=0.0, **extra):
    t = {}
    for a, k in (("young", 1 - old), ("old", old)):
        if not k:
            continue
        t[f"macrodetails/caucasian-male-{a}"] = k
        ws, w = ("maxweight", weight) if weight >= 0 else ("minweight", -weight)
        for m, km in (("averagemuscle", 1 - muscle), ("maxmuscle", muscle)):
            for wn, kw in (("averageweight", 1 - w), (ws, w)):
                if k * km * kw:
                    t[f"macrodetails/universal-male-{a}-{m}-{wn}"] = k * km * kw
    t.update({kk.replace("__", "/").replace("_", "-"): v for kk, v in extra.items()})
    return t


def woman(muscle=.25, weight=0.0, old=0.0, **extra):
    return {k.replace("-male-", "-female-"): v for k, v in male(muscle, weight, old, **extra).items()}


FACES = {
    "strong": {"chin/chin-width-incr": .5, "chin/chin-prominent-incr": .35, "cheek/*-cheek-bones-incr": .4},
    "round": {"head/head-round": .6, "cheek/*-cheek-volume-incr": .7, "chin/chin-height-decr": .3},
    "lean": {"head/head-oval": .5, "cheek/*-cheek-inner-decr": .6, "cheek/*-cheek-bones-incr": .5},
    "square": {"head/head-square": .7, "chin/chin-width-incr": .6, "eyebrows/eyebrows-trans-down": .4},
    "soft": {"head/head-oval": .4, "cheek/*-cheek-volume-incr": .2, "chin/chin-width-decr": .35, "eyes/*-eye-scale-incr": .8},
}


def person(base, seed, targets, face, female=False, **kw):
    t = dict(targets); t.update(FACES[face])
    kw.setdefault("head", 1.24)
    kw.setdefault("shoulder", .168 if female else .195)
    return Figure(base, t, seed, female, **kw)


def apron(f, col, hem=.50, bib=1.14, trim=None):
    b = f.shell(.027, .81, bib, "base", col, arms=.3, front=lambda P: np.minimum(P[:, 2], .125 - .035 * smooth(.95, 1.14, P[:, 1]) - np.abs(P[:, 0])))
    b.mat, b.tile = "base", .3
    f.add(b.rim(.008))
    f.skirt(col, hem, .047, "base", trim, 9, span=.95, pad=.012, amp=.012)
    for s in (-1, 1):
        c = Cast(f.parts)
        path = [(s * x, y, c.outer((s * x, y, 0), (0, 0, 1), .4) + .005) for x, y in ((.080, bib - .012), (.082, bib + .06), (.080, 1.262))]
        path.append((s * .078, c.outer((s * .078, 1.1, -.005), (0, 1, 0), .4) + 1.106, -.005))
        f.add(tube(path, .013, bone("Chest"), "base", rgb(col) * .8, 6, .3, (0, .3, 1)))


def jerkin(f, col, hem=.70, y1=1.275, off=.027, lacing=True, trim=None, mat="base"):
    neck = lambda P: 1.262 + .9 * np.abs(P[:, 0]) * (P[:, 2] > 0) + .055 * (P[:, 2] <= 0) - P[:, 1]
    p = f.shell(off, .81, 1.34, mat, col, arms=.36, neck=neck)
    f.add(p.rim(.010, rgb(trim) if trim else None))
    if hem:
        f.skirt(col, hem, .045, mat, trim, 8, slit=True, pad=.012, amp=.010)
    if lacing:
        c = Cast([p])
        for i in range(6):
            y = .90 + i * .052
            z = [c.outer((s * .017, y + d, 0), (0, 0, 1), .4) + .003 for s, d in ((-1, 0), (1, .026))]
            f.add(tube([(-.019, y, z[0]), (.019, y + .026, z[1])], .0032, bone("Chest"), "base", rgb("d1b98d"), 4),
                  tube([(.019, y, z[0]), (-.019, y + .026, z[1])], .0032, bone("Chest"), "base", rgb("d1b98d"), 4))
    return p


def cuirass(f, col=STEEL, trim=BRASS, lames=3):
    p = f.shell(.031, .93, 1.255, "metal", col, arms=.30, relax=6)
    x, z = p.pos[:, 0], p.pos[:, 2]
    p.pos[:, 2] += (z > 0) * .016 * np.exp(-(x / .045) ** 2) * smooth(.93, 1.05, p.pos[:, 1])
    f.add(p.rim(.010, rgb(trim)))
    for i in range(lames):
        y = .925 - i * .034
        a = np.arange(48) / 48 * 2 * np.pi
        r = f.ring(y, 48) + .020 + .006 * i
        P = np.array([np.stack([np.sin(a) * (r + o), np.full(48, y + d), np.cos(a) * (r + o)], 1) for d, o in ((-.022, .006), (0, .004), (.020, -.004))])
        q = grid(P, trunk_weights(P.reshape(-1, 3)), "metal", rgb(col) * (.96 - .05 * i), True)
        f.add(q.rim(.008))


def knees(f, col=STEEL):
    for s, sx in (("+", 1), ("-", -1)):
        c = J["Shin" + s]
        b = ball(c + (0, .005, .012), (.062, .066, .068), bone("Shin" + s) * .5 + bone("Thigh" + s) * .5, "metal", rgb(col), 14, 8, 0, 1.25, np.array([[1, 0, 0], [0, 0, 1], [0, 1, 0]]).T @ np.diag([1, 1, -1]) if False else rot((1, 0, 0), np.pi / 2))
        f.add(b.rim(.006))
        f.cuff("Shin" + s, "Foot" + s, (.22, .86), .010, rgb(col) * .95, "metal", rows=5, bulge=.006)


def fur(f, col="7a624c", hem=1.17, n=170, seed=2, length=.040):
    """Tufted collar over the shoulders."""
    m = f.mantle(col, hem=hem, mat="base", off=.020)
    r = RNG(seed)
    n_ = m.normals()
    ids = r.permutation(np.nonzero(n_[:, 1] > -.2)[0])
    pick = []
    for i in ids:
        if all(np.linalg.norm(m.pos[i] - m.pos[j]) > .0145 for j in pick):
            pick.append(i)
        if len(pick) >= n:
            break
    out = []
    for i in pick:
        p, d = m.pos[i], unit(n_[i] * .75 + (m.pos[i] - (0, 1.3, 0)) * (2, 0, 2) + (0, -.7, 0) + r.normal(size=3) * .18)
        L = length * r.uniform(.7, 1.25)
        k = tube([p - n_[i] * .006, p + d * L * .5, p + d * L + (0, -.010, 0)], [.0095, .0078, .001], m.w[i:i + 1], "base", rgb(col) * r.uniform(.82, 1.14), 4, .7, n_[i])
        out.append(k)
    f.add(merge(out))


def scarf(f, col):
    f.mantle(col, hem=1.255, off=.012, top=1.362, seed=2, mat="base")


def hero(b, female, style):
    f = person(b, 4, woman(.35) if female else male(.75), "soft" if female else "strong", female)
    f.face(stubble=0 if female else (.35 if style != 2 else .1), eye="4d6a6a" if female else "5a4632", brows=HAIR)
    f.trousers("443d36")
    f.tunic("3b5758", hem=.56, trim="c9a15a", ripples=8, flare=.055 if female else .045)
    jerkin(f, "4f7274", hem=.69, trim="6b452d", mat="cloth")
    f.boots("5b3b28", top=.36)
    f.belt(metal=BRASS)
    f.pouch(.95); f.pouch(-2.2, .85, "6a4630"); f.knife(-1.45)
    f.hands("5a3a27")
    f.bracers("6b452d")
    f.strap(0, 0, .034, STRAP, 1)
    f.cloak("4a6272", hem=.42, trim="a88145", lining="7b4a37", seed=3)
    f.pauldrons("base", "7d4f33", 3, trim="b98a4a")
    if style == 1 and not female:
        f.beard(.022, moustache=True)
    if style == 2 and not female:
        f.beard(.034)
    if style == 4 and not female:
        f.beard(.060, braid=True)
    f.hair(style)
    return f


def bare(b, female):
    f = person(b, 4, woman(.35) if female else male(.75), "soft" if female else "strong", female)
    p = f.full.copy().clip(lambda P: 1.345 - P[:, 1])
    p.mat = "skin"
    p.paint(rgb(SKIN))
    keep = p.copy()
    # Linen covers hips and, for women, the chest.
    y, arm = keep.pos[:, 1], keep.w[:, [BI["Arm+"], BI["Arm-"], BI["Fore+"], BI["Fore-"], BI["Palm+"], BI["Palm-"]]].sum(1)
    covered = (y > .61) & (y < .87) & (arm < .2)
    if female:
        covered |= (y > 1.035) & (y < 1.17) & (arm < .2)
    keep.f = keep.f[~covered[keep.f].all(1)]
    f.add(simplify(keep.compact(), 5200))
    def linen(y0, y1):
        s = f.suit.copy()
        s = s.relax(6).inflate(.017).inflate(folds(s.pos, .003, 3, 70))
        s = s.clip(np.minimum(np.minimum(s.pos[:, 1] - y0, y1 - s.pos[:, 1]), (.25 - f.arm) * .1))
        s.mat = "legs"
        s.paint(rgb("bda77d"))
        f.torso_cast = Cast([s])
        f.add(s.rim(.007))
    linen(.60, .885)
    if female:
        linen(1.015, 1.185)
    return f


def worker(b):
    f = person(b, 11, male(.45), "round")
    f.face(stubble=.3)
    f.trousers("6e6250"); f.tunic("a98b5b", hem=.60, sleeve="elbow", ripples=7); f.boots("6a4a33", top=.27)
    jerkin(f, "76583b", hem=None, lacing=True); f.belt(metal=IRON); f.pouch(1.0); f.hands()
    f.hair(0); f.dome(f.brow[1] + .045, 1.648, .016, "7d6a4c", "cloth", 0, wave=.006); f.band(f.dome_ring + (0, .004, 0), .010, "5e4d36", "cloth", .5)
    return f


def lumberjack(b):
    f = person(b, 12, male(.95), "square")
    f.face(brows=HAIR)
    f.trousers("5d5140"); f.tunic("5f7d4a", hem=.60, ripples=7, sleeve="elbow"); f.boots("5d3f2a", top=.34)
    jerkin(f, "7b5233", hem=.72); f.belt(h=.036, metal=IRON); f.pouch(1.0); f.knife()
    f.hands("7a5636"); f.bracers("7a5636", (.40, .9))
    fur(f, "8a6b4a"); f.beard(.075, HAIR); f.hair(1, HAIR)
    return f


def builder(b):
    f = person(b, 13, male(.7, .15), "square")
    f.face(brows=HAIR)
    f.trousers("6a6157"); f.tunic("c48746", hem=.60, sleeve="elbow"); f.boots("664631", top=.30)
    apron(f, "8a6038"); f.belt(h=.036, metal=IRON); f.pouch(1.25, 1.1); f.pouch(-1.2, 1.1, "6a4630")
    c, R = f.on_belt(-1.75, .03, .022)
    f.add(tube([c + (0, .05, 0), c + (0, -.10, -.01)], .008, f.hang("-"), "base", rgb("b08a58"), 6), box(c + (0, .055, 0), (.030, .030, .078), f.hang("-"), "metal", rgb(IRON)))
    f.hands(); f.beard(.045, HAIR); f.hair(0, HAIR)
    f.dome(f.brow[1] + .045, 1.645, .016, "b5552f", "cloth", 0, wave=.006); f.band(f.dome_ring + (0, .006, 0), .013, "8f3f24", "cloth", .55)
    return f


def soldier(b, seed, cloth, trim, steel=STEEL, muscle=.8, weight=0, crest=None, cloak=None, face="strong", beard=.02, tabard=True, plate=False, big=1.0, nasal=True, helmet=True, hair=HAIR):
    f = person(b, seed, male(muscle, weight), face, girth=big)
    f.face(stubble=.4, brows=hair)
    f.trousers("4b4740")
    f.tunic("7d868b", hem=.50, mat="mail", off=.018, wrinkle=.002, ripples=11, amp=.007)
    f.boots("4d3729", top=.34)
    if plate:
        f.skirt(cloth, .56, .048, "cloth", trim, 11, slit=True, pad=.017, amp=.008)
        cuirass(f, steel, trim)
        knees(f, steel)
    elif tabard:
        neck = lambda P: 1.262 + .9 * np.abs(P[:, 0]) * (P[:, 2] > 0) + .055 * (P[:, 2] <= 0) - P[:, 1]
        p = f.shell(.028, .81, 1.34, "cloth", cloth, arms=.30, neck=neck)
        # Device on the chest: a pale crown-like chevron.
        x, y, z = p.pos.T
        f.add(p.rim(.009, rgb(trim)))
        c = Cast([p])
        dev = [(-.055, 1.150), (-.045, 1.085), (.045, 1.085), (.055, 1.150), (.026, 1.115), (0, 1.160), (-.026, 1.115), (-.055, 1.150)]
        f.add(tube([(x, y, c.outer((x, y, 0), (0, 0, 1), .4) + .003) for x, y in dev], .0062, bone("Chest"), "base", rgb(trim), 5, .5, (0, 0, 1)))
        f.skirt(cloth, .52, .048, "cloth", trim, 11, slit=True, pad=.017, amp=.008)
        knees(f, steel)
    f.belt(h=.034, metal=trim); f.pouch(2.3, .9); f.knife(-1.45)
    f.hands("4d3729"); f.bracers(steel, (.30, .92), "metal", straps=False)
    if cloak:
        f.cloak(cloak, hem=.44, trim=trim, seed=seed)
    f.pauldrons("metal", steel, 3, 1.0, trim=trim)
    if beard:
        f.beard(beard, hair)
    if helmet:
        f.helmet(steel, trim, nasal, True, crest)
    return f


def guard(b):
    return soldier(b, 21, "355f8f", "d2b062", cloak=None)


def swordsman(b):
    return soldier(b, 22, "3c4d6b", "b9c2c8", plate=True, beard=.0)


def enforcer(b):
    f = soldier(b, 23, "6d2f2a", "8a7a68", "878b8d", 1.0, .25, face="square", plate=True, beard=.06, big=1.06, nasal=False, hair=HAIR)
    return f


def commander(b):
    f = soldier(b, 24, "7f2b26", "cf9f4a", "7f878c", .9, crest="b3322a", cloak="8c2a24", plate=True, beard=.045, hair=HAIR)
    fur(f, "6a564a", hem=1.19)
    return f


def miner(b):
    f = person(b, 14, male(.85, .1), "square", girth=1.03)
    f.face(brows=HAIR)
    f.trousers("56524d"); f.tunic("7a7f86", hem=.62, sleeve="elbow"); f.boots("4f3a2b", top=.33)
    jerkin(f, "5d4a3a", hem=None); f.belt(h=.036, metal=IRON); f.pouch(1.0, 1.1); f.hands("6a5038"); f.bracers("6a5038", (.45, .9))
    f.mantle("8a5a35", hem=1.19, mat="base")
    f.beard(.065, HAIR); f.hair(0, HAIR)
    f.dome(f.brow[1] + .042, 1.655, .017, "8b7355", "metal", .15); f.brim(f.brow[1] + .046, .100, .142, "8b7355", "metal", .014, wave=0)
    c = np.array([0, f.brow[1] + .078, f.dome_ring[0][2] + .010])
    f.add(tube([c - (0, .016, 0), c + (0, .016, 0)], .016, bone("Head"), "base", rgb("e6d9b4"), 9), box(c - (0, .020, .002), (.040, .007, .034), bone("Head"), "metal", rgb(IRON)))
    return f


def hunter(b, tunic="7c8a52", hood="3f5c38", seed=15, quiver=True, leather="6e4a2f"):
    f = person(b, seed, male(.45, -.2), "lean")
    f.face(stubble=.55)
    f.trousers("5c5240"); f.tunic(tunic, hem=.58, ripples=8); f.boots("5d412b", top=.37)
    jerkin(f, leather, hem=.70); f.belt(); f.pouch(.95); f.knife()
    f.hands("5d412b"); f.bracers(leather)
    f.strap(0, 0, .030, STRAP, 1)
    f.mantle(hood, hem=1.15, mat="base", dag=14); f.hood(hood)
    if quiver:
        f.quiver()
    return f


def archer(b):
    f = hunter(b, "8d7a4e", "5a6b3a", 25, True, "55483a")
    f.pauldrons("base", "55483a", 2, .92)
    return f


def farmer(b):
    f = person(b, 16, male(.4, -.1, .35), "lean")
    f.face(stubble=.3, brows=HAIR)
    f.trousers("66705f"); f.tunic("d8c79c", hem=.60, sleeve="elbow", puff=.006); f.boots("77553a", top=.25)
    jerkin(f, "7f6a3f", hem=None, mat="base", lacing=False); f.belt(metal=IRON); f.pouch(1.0); f.hands()
    scarf(f, "b0532f"); f.hair(0, HAIR); f.beard(.018, HAIR, moustache=True)
    f.dome(f.brow[1] + .046, 1.652, .015, "d9b96a", "cloth", 0); f.brim(f.brow[1] + .052, .098, .205, "d9b96a", "cloth", .030, wave=.010)
    f.band(f.dome_ring + (0, .016, 0), .010, "8f3f24", "cloth", .5)
    return f


def smith(b):
    f = person(b, 17, male(1.0, .2), "square", girth=1.05)
    f.face(stubble=.2, brows=HAIR)
    f.trousers("544c45"); f.tunic("8d8577", hem=None, sleeve="short", off=.013); f.skirt("8d8577", .64, .03); f.boots("463529", top=.31)
    apron(f, "5b3c28", hem=.44, bib=1.17); f.belt(h=.040, metal=IRON); f.pouch(-1.5, 1.0); f.hands("6a4a32"); f.bracers("6a4a32", (.35, .95))
    f.beard(.075, HAIR, braid=False); f.hair(4)
    return f


def cook(b):
    f = person(b, 18, male(.2, .75), "round")
    f.face(brows=HAIR)
    f.trousers("6c6358"); f.tunic("c9b48a", hem=.60, sleeve="elbow", puff=.004); f.boots("6a4b36", top=.23)
    apron(f, "ece4d0", hem=.46, trim="b9a884"); f.belt(col="cfc3a6", buckle=False); f.hands()
    scarf(f, "b4473a"); f.beard(.0, HAIR) if False else f.beard(.014, HAIR); f.hair(0, HAIR)
    f.dome(f.brow[1] + .046, 1.690, .020, "f1ead9", "cloth", -.4, wave=.012); f.band(f.dome_ring + (0, .008, 0), .015, "e2d8bf", "cloth", .5)
    return f


def medic(b):
    f = person(b, 19, woman(.2, 0, .15), "soft", True)
    f.face(brows=HAIR, eye="4f6b46")
    f.trousers("6a6a5a"); f.tunic("4f8a78", hem=.26, flare=.050, ripples=9, trim="d9c58c", amp=.014); f.boots("6a4b36", top=.25)
    apron(f, "efe8d6", hem=.40, bib=1.13, trim="4f8a78"); f.belt(metal=BRASS); f.pouch(1.1, 1.15, "8a6038"); f.hands()
    f.strap(0, 0, .024, "8a6038", 1)
    c, R = f.on_belt(-1.35, .06, .040)
    f.add(box(c, (.115, .098, .046), f.hang("-"), "base", rgb("8a6038"), R, .4), box(c + (0, .022, 0) + R @ (0, 0, .004), (.121, .058, .050), f.hang("-"), "base", rgb("6e4a2c"), R, .4))
    for k, (dx, cc) in enumerate(((-.03, "6f9a4c"), (0, "8bb35a"), (.028, "5f8a45"))):
        q = c + R @ np.array([dx, .045, 0])
        f.add(tube([q, q + (0, .035, 0), q + R @ np.array([dx * .5, .062, .008])], [.006, .014, .002], f.hang("-"), "base", rgb(cc), 5, .5))
    f.mantle("efe8d6", hem=1.17, mat="base", trim="4f8a78"); f.hair(1, HAIR)
    f.dome(f.brow[1] + .044, 1.640, .014, "efe8d6", "cloth", 0, tilt=-.10); f.band(f.dome_ring + (0, .005, 0), .009, "4f8a78", "cloth", .5)
    return f


def merchant(b):
    f = person(b, 20, male(.2, .55, .2), "round")
    f.face(brows=HAIR)
    f.trousers("4f4453"); f.tunic("7f2f45", hem=.36, flare=.050, trim="d8ae58", ripples=8, slit=True); f.boots("4a3024", top=.30)
    f.belt(h=.034, col="4a3024"); f.pouch(.8, 1.2, "a8783e"); f.pouch(1.45, .95, "7a4e31"); f.hands()
    fur(f, "a88a64", hem=1.185, length=.036)
    c = Cast(f.parts)
    pts = [(np.sin(a) * .105, 1.135 - .080 * np.cos(a) ** 1 if True else 0) for a in np.linspace(-2.3, 2.3, 15)]
    f.add(tube([(x, y, c.outer((x, y, 0), (0, 0, 1), .4) + .006) for x, y in pts], .0065, bone("Chest"), "metal", rgb("e0b04e"), 6))
    f.add(ball((0, 1.045, c.outer((0, 1.045, 0), (0, 0, 1), .4) + .008), (.020, .020, .008), bone("Chest"), "metal", rgb("e0b04e"), 12, 7))
    f.beard(.040, HAIR); f.hair(3, HAIR)
    f.dome(f.brow[1] + .048, 1.668, .024, "7f2f45", "cloth", -.5, wave=.012); f.band(f.dome_ring + (0, .004, 0), .017, "4a3024", "base", .7)
    p = f.dome_ring[21] + (0, .01, 0)
    f.add(tube([p, p + (-.02, .06, -.02), p + (-.045, .105, -.075), p + (-.05, .10, -.13)], [.004, .013, .015, .002], bone("Head"), "base", rgb("e8dcc0"), 6, .3, (1, 0, .3)))
    return f


def fisher(b):
    f = person(b, 26, male(.4, .05, .7), "lean")
    f.face(brows="b9b4a8", eye="51707f")
    f.trousers("5a5f63"); f.tunic("4e7391", hem=.60, sleeve="elbow", trim="cfd6d2"); f.boots("3f3a35", top=.42)
    jerkin(f, "8b7a55", hem=None); f.belt(col="b39a6a", buckle=False); f.pouch(1.0); f.knife(); f.hands()
    f.mantle("3f5c73", hem=1.18, mat="base"); f.beard(.070, "c4beb2"); f.hair(3, "c4beb2")
    f.dome(f.brow[1] + .040, 1.650, .016, "b0532f", "cloth", 0, wave=.006); f.band(f.dome_ring + (0, .010, 0), .018, "96432a", "cloth", .5)
    return f


def rival(b):
    f = person(b, 27, male(.6), "lean")
    f.face(stubble=.6, brows=HAIR)
    f.trousers("4a423c"); f.tunic("6b4a42", hem=.58, ripples=9); f.boots("46332a", top=.35)
    jerkin(f, "4b382d", hem=.68); f.belt(metal=IRON); f.pouch(1.0); f.knife(); f.hands("3d2d25"); f.bracers("4b382d")
    f.strap(0, 0, .036, "3a2a22", -1)
    f.cloak("6d2622", hem=.52, seed=8, clasp=None, wide=1.6)
    f.mantle("8f2f29", hem=1.14, mat="base", dag=13, seed=2); f.hood("4a2b28", mask="a3352d")
    return f


def sentry(b):
    f = person(b, 28, male(.45, -.1), "lean")
    f.face(stubble=.6, brows=HAIR)
    f.trousers("4d483a"); f.tunic("6a6446", hem=.58, ripples=9); f.boots("4b392b", top=.33)
    jerkin(f, "5a4a35", hem=None); f.belt(metal=IRON); f.pouch(1.0); f.knife(); f.hands(); f.bracers("5a4a35")
    f.strap(0, 0, .030, "3a2a22", 1)
    f.mantle("7a3a2c", hem=1.15, mat="base", dag=11, seed=4); f.hood("55512f", mask="8d3a2c")
    return f


def captive(b):
    f = person(b, 29, male(.15, -.6), "lean")
    f.face(stubble=.7, brows=HAIR)
    f.trousers("7a6d5b"); f.tunic("a59678", hem=.62, sleeve="elbow", wrinkle=.0055, ripples=9, vee=.05, amp=.018)
    foot = f._mesh([q for q in f.base.groups["body"] if f.pos[q][:, 1].max() < .24])
    foot.mat = "skin"; foot.paint(rgb(SKIN) * (.93, .88, .84)); f.add(simplify(foot, 1000))
    f.belt(y=.826, h=.016, col="b89c69", buckle=False, pad=.012); f.hands()
    for s in "+-":
        f.cuff("Fore" + s, "Palm" + s, (.80, .93), .011, "b89c69", "base", rows=4, bulge=.004)
    f.beard(.040, HAIR); f.hair(3, HAIR)
    return f


CAST = {n: globals()[n] for n in ("worker", "lumberjack", "builder", "guard", "miner", "hunter", "farmer", "smith", "cook", "medic", "merchant", "fisher", "commander", "rival", "sentry", "enforcer", "swordsman", "archer", "captive")}
for g in "mf":
    CAST["bare_" + g] = lambda b, g=g: bare(b, g == "f")
    for i in range(5):
        CAST[f"hero_{g}{i}"] = lambda b, g=g, i=i: hero(b, g == "f", i)


def skeleton(path, s, mats, tex, name):
    order = [rig.game(b) for b in rig.ORDER]
    parent = {rig.game(b): rig.game(c) for b, c in rig.PARENT.items()}
    rest = {rig.game(b): v for b, v in rig.REST.items()}
    clips = dict(np.load(os.path.join(HERE, "clips.npz")))
    glb.figure(path, s, mats, tex, name, order, parent, rest, clips)


def bare_rig():
    """The rig that the game animates. Its only triangle is hidden; bodies are added at run time."""
    n = 3
    s = {"pos": np.array([[0, 0, 0], [.001, 0, 0], [0, 0, .001]]), "nrm": np.tile([0., 1, 0], (n, 1)), "uv": np.zeros((n, 2)), "col": np.ones((n, 3)),
         "joints": np.zeros((n, 4), int), "weights": np.tile([1., 0, 0, 0], (n, 1)), "idx": np.array([0, 2, 1]), "material": 0}
    skeleton(f"{HERE}/../motion_models/player.glb", [s], [{"name": "rig"}], [], "player")


def build(name):
    f = CAST[name](Base())
    if name.startswith("bare"):         # the rig stands on soles, bare feet take their place
        lo = min(p.pos[:, 1].min() for p in f.parts)
        for p in f.parts:
            y = p.pos[:, 1]
            p.pos[:, 1] = np.where(y < .17, .008 + (y - lo) * (.17 - .008) / (.17 - lo), y)
    for p in f.parts:
        if p.mat not in ("skin", "hair", "eye"):      # natural dyes are muted
            g = p.col @ (.3, .55, .15)
            p.col = g[:, None] * (1.0, .985, .95) * .24 + p.col * .76
        if p.mat == "mail":
            p.tile = .19
        elif p.mat in ("base", "metal"):
            p.tile = .20
        elif p.mat in ("cloth", "legs"):
            p.tile = .12
    for p in f.parts:
        rig.settle(p)
        p.pos = rig.lengthen(p.pos)
    if name.startswith("hero"):         # the game measures the standing hero
        lo, hi = min(p.pos[:, 1].min() for p in f.parts), max(p.pos[:, 1].max() for p in f.parts)
        for p in f.parts:
            p.pos[:, 1] = .001 + (p.pos[:, 1] - lo) * 1.618 / (hi - lo)
    m = np.array([rig.ORDER.index(b) for b in BONES])
    s = surfaces(f.parts)
    for x in s:
        x["joints"] = m[x["joints"]] * (x["weights"] > 0)
    tex = [f"../fabric/{t}_{k}.png" for t in TEX for k in ("grain", "normal")]
    skeleton(f"{OUT}/{name}.glb", s, materials(), tex, name)
    return name, sum(len(x["idx"]) for x in s), sum(len(x["pos"]) for x in s)


if __name__ == "__main__":
    from multiprocessing import Pool
    names = sys.argv[1:] or list(CAST)
    bare_rig()
    with Pool(4, maxtasksperchild=1) as pool:
        for r in pool.imap_unordered(build, names):
            print(*r, flush=True)
