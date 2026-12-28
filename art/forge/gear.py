"""Builds the armour that heroes wear: art/ash/gear/<piece>_<m|f>.glb on the common rig and art/ash/loot/<item>.glb for the bag.
A hero without armour keeps the model from people.py. With armour the game assembles the body from layers:
`under` is always there, and every other layer gives way to the armour of its slot.
Usage: MPFB_DATA=... python3 gear.py [names], then import the project and run relief.gd for the thumbnails."""
import os, sys
from people import *

GEAR = os.path.join(HERE, "../ash/gear")
LOOT = os.path.join(HERE, "../ash/loot")
STEEL_DARK, HIDE, HIDE_DARK, PELT, BEAR = "7f888d", "70482b", "4b3020", "7c7870", "6b472c"


# -- clothes of the hero, split into layers ------------------------------------
def under(f):
    f.trousers("443d36")
    f.tunic("3b5758", hem=.56, trim="c9a15a", ripples=8, flare=.055 if f.female else .045)
    f.belt(metal=BRASS)
    f.pouch(.95); f.pouch(-2.2, .85, "6a4630"); f.knife(-1.45)


def vest(f):
    jerkin(f, "4f7274", hem=.69, trim="6b452d", mat="cloth")
    f.strap(0, 0, .034, STRAP, 1)


def shoes(f):
    f.boots("5b3b28", top=.36)


def wraps(f):
    f.hands("5a3a27")
    f.bracers("6b452d")


def cape(f, clear=0.0):
    f.cloak("4a6272", hem=.42, trim="a88145", lining="7b4a37", seed=3, clear=clear)


def shoulders(f):
    f.pauldrons("base", "7d4f33", 3, trim="b98a4a")


# -- armour ---------------------------------------------------------------------
def rivets(f, points, r=.0055, col=BRASS, name="Chest"):
    f.add(merge([ball(p, (r, r, r), bone(name), "metal", rgb(col), 7, 5) for p in points]))


def front(f, x, y, off=.003, back=False):
    """A place on the outside of everything worn so far."""
    d = (0, 0, -1 if back else 1)
    return np.array([x, y, d[2] * (Cast([p for p in f.parts if p.mat not in ("skin", "eye", "hair")]).outer((x, y, 0), d, .4) + off)])


def leather_armor(f):
    """Boiled leather in overlapping plates over a quilted skirt."""
    f.skirt(HIDE_DARK, .60, .050, "base", "9a6a3c", 8, slit=True, pad=.018, amp=.007)
    jerkin(f, HIDE, hem=None, off=.031, lacing=False, trim=HIDE_DARK)
    base = f.parts[-1]
    # Straps of thicker leather around the trunk.
    a = np.arange(48) / 48 * 2 * np.pi
    for i, y in enumerate((1.085, 1.020, .955, .890)):
        r = Cast([base]).ring(y, 48)
        r = soften(np.minimum(np.where(r < .06, np.median(r), r), .215), 3) + .004
        P = np.array([np.stack([np.sin(a) * (r + o), np.full(48, y + d), np.cos(a) * (r + o)], 1) for d, o in ((-.036, .009), (-.030, .012), (.018, .005), (.026, -.004))])
        q = grid(P, trunk_weights(P.reshape(-1, 3)), "base", rgb(HIDE) * (1.10 - .07 * i), True)
        f.add(q.rim(.007))
        rivets(f, [P[1][k] * (1, 1, 1) + (0, .008, 0) for k in range(0, 48, 6)], .0048)
    # Two buckled straps across the chest.
    for s in (-1, 1):
        path = [front(f, s * x, y, .002) for x, y in ((.086, 1.225), (.080, 1.185), (.073, 1.150), (.066, 1.115))]
        f.add(tube(path, .014, bone("Chest"), "base", rgb(HIDE_DARK), 6, .3, (0, .2, 1)))
        c = path[2]
        f.add(tube([c + (x, y, .006) for x, y in ((-.017, -.011), (.017, -.011), (.017, .011), (-.017, .011), (-.017, -.011))], .0032, bone("Chest"), "metal", rgb(BRASS), 5))


def iron_armor(f):
    """Mail to the thighs and a ridged breastplate."""
    keep = list(f.parts)
    torso = getattr(f, "torso", None)
    f.tunic("7d868b", hem=None, mat="mail", off=.0225, wrinkle=.002, sleeve="short", neck=1.300)
    # The same folds as in the tunic below, only wider, so the cloth never cuts through the rings.
    f.skirt("7d868b", .515, .080, "mail", None, 8, pad=.016)
    f.parts = [p for p in f.parts if any(p is k for k in keep) or p.mat != "skin"]
    f.bare_arms = False
    cuirass(f, STEEL, "a07a45", 4)
    c = [front(f, 0, y, .001) for y in (.955, 1.02, 1.09, 1.16, 1.215)]
    f.add(tube(c, [.003, .006, .007, .006, .003], bone("Chest"), "metal", rgb("a07a45"), 6, .6, (0, 0, 1)))
    rivets(f, [front(f, s * x, y) for s in (-1, 1) for x, y in ((.095, 1.205), (.108, 1.14), (.108, 1.07), (.100, 1.00))], .0060, "a07a45")
    f.belt(h=.030, col="4a3226", metal="a07a45", pad=.030)


def leather_helmet(f):
    """Cap of hardened leather with iron bands and ear flaps."""
    y0 = f.brow[1] + .030
    f.dome(y0, 1.655, .012, HIDE, "base", .10)
    ring = f.dome_ring.copy()
    f.band(ring + (0, .010, 0), .013, HIDE_DARK, "base", .40)
    for a in (0, np.pi / 2):        # two crossed bands over the crown
        path = []
        for t in np.linspace(-.97, .97, 15):
            i = int(round(((a if t >= 0 else a + np.pi) / 6.2832) * len(ring))) % len(ring)
            k = 1 - abs(t)
            s = np.cos(k * np.pi / 2) ** .80 * (1 - .1 * k * .35)
            h = np.sin(k * np.pi / 2) ** 1.05
            path.append(np.array([ring[i][0] * s, y0 + (1.655 - y0) * h, (ring[i][2] - f.cz) * s + f.cz - .010 * h]) + unit((np.sin(a) * np.sign(t), .6 * k + .01, np.cos(a) * np.sign(t))) * .003)
        f.add(tube(path, .0105, bone("Head"), "metal", rgb(IRON), 6, .34, (0, 1, .02) if a else (.02, 1, 0)))
    rivets(f, [ring[k] * (1.03, 1, 1.03) + (0, .010, 0) for k in range(2, len(ring), 4)], .0050, BRASS, "Head")
    f.aventail(y0 + .006, 1.365, HIDE, "base")


def iron_helmet(f):
    f.helmet(STEEL, "a07a45", True, 1.325, None, .35)     # the mail ends above the collar of the cape


def wolf_mantle(f):
    """A whole pelt over the shoulders and down the back, held by a chain."""
    f.cloak(PELT, hem=.62, seed=33, clasp=None, wide=1.55, lining=PELT, clear=.020)
    m = f.mantle(PELT, hem=1.165, mat="base", off=.020, top=1.322)
    tufts(f, m, PELT, np.nonzero((m.normals()[:, 1] > -.2) & (m.pos[:, 1] < 1.300))[0], 230, 2, .050)
    pts = [front(f, x, y, .004) for x, y in ((-.075, 1.215), (-.040, 1.190), (0, 1.180), (.040, 1.190), (.075, 1.215))]
    f.add(tube(pts, .0050, bone("Chest"), "metal", rgb(IRON), 6))
    for p in (pts[0], pts[-1]):
        f.add(ball(p + (0, 0, .003), (.019, .019, .009), bone("Chest"), "metal", rgb(BRASS), 12, 7))


def bear_cloak(f):
    """The heavy pelt of a bear down to the calves, with a thick collar and a wooden toggle."""
    f.cloak(BEAR, hem=.40, seed=47, clasp=None, wide=1.70, lining="4d3320", clear=.024)
    m = f.mantle(BEAR, hem=1.090, mat="base", off=.028, top=1.330)
    up = np.nonzero((m.normals()[:, 1] > -.3) & (m.pos[:, 1] < 1.315))[0]
    tufts(f, m, BEAR, up, 330, 2, .066)
    tufts(f, m, "9c7148", up[m.pos[up, 1] > 1.235], 170, 5, .060)
    pts = [front(f, x, y, .006) for x, y in ((-.060, 1.200), (-.030, 1.186), (0, 1.182), (.030, 1.186), (.060, 1.200))]
    f.add(tube(pts, .0060, bone("Chest"), "base", rgb(HIDE_DARK), 6))
    f.add(tube([pts[2] + (-.034, 0, .010), pts[2] + (.034, 0, .010)], .0105, bone("Chest"), "base", rgb("a98a5c"), 7))


def iron_pauldrons(f):
    f.pauldrons("metal", STEEL, 4, 1.06, trim="a07a45")


def leather_gloves(f):
    f.hands(HIDE)
    f.bracers(HIDE, (.26, .93), off=.010)
    for s in "+-":
        f.cuff("Fore" + s, "Palm" + s, (.24, .32), .014, rgb(HIDE_DARK), rows=3, n=18)


def iron_gloves(f):
    f.hands("5d5a56", "mail")
    f.bracers(STEEL, (.20, .92), "metal", straps=False, off=.010)
    for s in "+-":
        f.cuff("Fore" + s, "Palm" + s, (.84, .95), .013, rgb("a07a45"), "metal", rows=3, n=18)
        f.cuff("Fore" + s, "Palm" + s, (.18, .25), .013, rgb("a07a45"), "metal", rows=3, n=18)
        # Knuckle plates.
        d = unit(J["Palm" + s] - J["Fore" + s])
        c = Cast([p for p in f.parts if p.w[:, BI["Palm" + s]].max() > .5])
        out = unit(np.array([1 if s == "+" else -1, .25, 0]))
        for k, t in enumerate((-.012, .014, .040)):
            o = J["Palm" + s] + d * t
            f.add(ball(o + out * (c.outer(o, out, .15, .03) - .003), (.012, .016, .028), bone("Palm" + s), "metal", rgb(STEEL) * (1.04 - .06 * k), 10, 7))


def greaves(f, col, mat, strap, trim):
    for s in "+-":
        f.cuff("Thigh" + s, "Shin" + s, (.34, .82), .012, rgb(col), mat, rows=6, n=22, bulge=.004)
        f.cuff("Thigh" + s, "Shin" + s, (.42, .48), .006, rgb(strap), "base", rows=2, n=22)
        f.cuff("Thigh" + s, "Shin" + s, (.66, .72), .006, rgb(strap), "base", rows=2, n=22)
        c = J["Shin" + s]
        half = bone("Shin" + s) * .5 + bone("Thigh" + s) * .5
        b = ball(c + (0, .005, .016), (.064, .068, .070), half, mat, rgb(col) * 1.06, 16, 8, 0, 1.25, rot((1, 0, 0), np.pi / 2))
        f.add(b.rim(.006))
        f.add(ball(c + (0, .006, .086), (.011, .011, .006), half, "metal", rgb(trim), 9, 6))
        f.cuff("Shin" + s, "Foot" + s, (.20, .66), .010, rgb(col) * .96, mat, rows=6, n=22, bulge=.007)
        f.cuff("Shin" + s, "Foot" + s, (.36, .43), .006, rgb(strap), "base", rows=2, n=22)


def leather_greaves(f):
    greaves(f, HIDE, "base", HIDE_DARK, BRASS)


def iron_greaves(f):
    greaves(f, STEEL, "metal", "4a3226", "a07a45")


def leather_boots(f):
    f.boots(HIDE, top=.40, off=.015)
    for s in "+-":
        for y in (.13, .235, .30):
            f.cuff("Shin" + s, "Foot" + s, (y - .009, y + .009), .006, rgb(HIDE_DARK), y_mode=True, rows=2)


def iron_boots(f):
    boot = len(f.parts)
    f.boots("4a3226", top=.36, off=.014)
    boot = f.parts[boot]
    # Plates over the instep and the ankle.
    for s, sx in (("+", 1), ("-", -1)):
        q = boot.copy().clip(lambda P: P[:, 0] * sx).inflate(.006)
        for k, (z0, z1) in enumerate(((.105, .24), (.062, .118), (.020, .075), (-.012, .034))):
            lame = q.copy().clip(lambda P: np.minimum(np.minimum(P[:, 2] - z0, z1 - P[:, 2]), np.minimum(P[:, 1] - .036, .165 - P[:, 1])))
            if len(lame.f):
                lame.mat = "metal"
                lame.paint(rgb(STEEL) * (1.04 - .05 * (k % 2))).inflate(.0025 * (k % 2))
                f.add(lame.rim(.004))
        f.cuff("Shin" + s, "Foot" + s, (.13, .33), .010, rgb(STEEL), "metal", y_mode=True, rows=6, n=22, bulge=.004)
        f.cuff("Shin" + s, "Foot" + s, (.322, .350), .013, rgb("a07a45"), "metal", y_mode=True, rows=3, n=22)


def cord(f, y, col=DARK, r=.0042):
    """A cord around the neck down to the chest. Returns the lowest place."""
    pts = [front(f, np.sin(a) * .082, y + .115 * (1 - np.cos(a)) * .78, .005) for a in np.linspace(-1.5, 1.5, 17)]
    f.add(tube(pts, r, bone("Chest"), "base", rgb(col), 5))
    return pts[8]


def fang_amulet(f):
    fangs(f, 1.125, 7, 1.10)
    p = front(f, 0, 1.105, .008)
    f.add(tube([p + (0, .012, 0), p + (0, -.018, .008), p + (0, -.050, .001)], [.0105, .0085, .0008], bone("Chest"), "base", rgb(BONE_WHITE) * 1.05, 8))
    f.add(tube([p + (0, .018, 0), p + (0, .003, .001)], .0125, bone("Chest"), "metal", rgb(BRASS), 9))


def herb_amulet(f):
    p = cord(f, 1.120) + (0, -.022, .003)
    f.add(ball(p, (.026, .028, .008), bone("Chest"), "metal", rgb(BRASS), 16, 8))
    f.add(ball(p + (0, 0, .006), (.015, .017, .007), bone("Chest"), "eye", rgb("3f8a4a"), 14, 8))
    for s in (-1, 1):
        f.add(tube([p + (s * .010, -.022, .004), p + (s * .019, -.038, .006), p + (s * .015, -.056, .004)], [.003, .008, .001], bone("Chest"), "base", rgb("6f9a4c"), 6, .4))


def ring(f, side, stone):
    """A band on the middle finger, over the glove."""
    s = "l" if side == "+" else "r"
    a, b = (f.base.joint(f.pos, f"{s}-finger-3-{k}") for k in (1, 2))
    c, d = a * .45 + b * .55, unit(b - a)
    x = unit(np.cross(d, (0, 1, .1))); y = np.cross(d, x)
    t = np.linspace(0, 2 * np.pi, 15)
    w = bone("Palm" + side)
    f.add(tube([c + (x * np.cos(k) + y * np.sin(k)) * .0185 for k in t], .0042, w, "metal", rgb(BRASS), 7))
    out = unit(c - J["Palm" + side]); out = unit(out - d * (out @ d))
    f.add(ball(c + out * .021, (.0085,) * 3, w, "eye", rgb(stone), 10, 7))


def might_ring(f):
    ring(f, "+", "a5281f")


def swift_ring(f):
    ring(f, "-", "2f7f9c")


LAYERS = [under, vest, shoes, wraps, cape, shoulders]
# What is already on when the piece is fitted.
ARMOUR = {
    leather_armor: (under,), iron_armor: (under,), leather_helmet: (under,), iron_helmet: (under, iron_armor),
    wolf_mantle: (under, iron_armor, leather_armor), bear_cloak: (under, iron_armor, leather_armor), iron_pauldrons: (under, iron_armor), leather_gloves: (under,), iron_gloves: (under,),
    leather_greaves: (under, iron_boots), iron_greaves: (under, iron_boots), leather_boots: (under,), iron_boots: (under,),
    fang_amulet: (under, vest), herb_amulet: (under, vest), might_ring: (under,), swift_ring: (under,),
}
# Jewels lie on plates and on bare skin too.
CLOSE = {"fang_amulet": ((under, iron_armor), ()), "herb_amulet": ((under, iron_armor), ())}
JOBS = {p.__name__: (p, ()) for p in LAYERS}
JOBS.update({p.__name__: (p, on) for p, on in ARMOUR.items()})
for name, (plated, bare_) in CLOSE.items():
    JOBS[name + "_plate"] = (JOBS[name][0], plated)
    JOBS[name + "_bare"] = (JOBS[name][0], bare_)
JOBS["vest"] = (vest, (under,))
JOBS["shoes"] = (shoes, (under,))
JOBS["wraps"] = (wraps, (under,))
JOBS["cape"] = (cape, (under, vest))
JOBS["cape_plate"] = (lambda f: cape(f, .020), (under, iron_armor, leather_armor))
JOBS["shoulders"] = (shoulders, (under, vest, cape))


def fit(name, female):
    piece, worn = JOBS[name]
    f = person(Base(), 4, woman(.35) if female else male(.75), "soft" if female else "strong", female)
    f.face()
    for w in worn:
        w(f)
    if name.endswith("_bare"):      # fitted on the skin
        chest = f.full.copy().clip(lambda P: 1.345 - P[:, 1])
        chest.mat = "legs"
        f.add(chest)
    before = list(f.parts)
    piece(f)
    # A helmet trims hair, so parts are compared by identity.
    return f, [p for p in f.parts if not any(p is q for q in before) and p.mat not in (("eye", "hair") if name == "under" else ("hair",))]


def tone(parts):
    for p in parts:
        if p.mat not in ("skin", "hair", "eye"):
            g = p.col @ (.3, .55, .15)
            p.col = g[:, None] * (1.0, .985, .95) * .24 + p.col * .76
        p.tile = {"mail": .19, "base": .20, "metal": .20}.get(p.mat, .12)


STAND = {}


def stand(female):
    """Offset and scale that people.build gives to a hero with short hair."""
    if female not in STAND:
        f = person(Base(), 4, woman(.35) if female else male(.75), "soft" if female else "strong", female)
        f.face(); shoes(f); f.hair(0)
        y = np.concatenate([rig.lengthen(p.pos)[:, 1] for p in f.parts])
        STAND[female] = (y.min(), 1.618 / (y.max() - y.min()))
    return STAND[female]


def build_gear(job):
    name, female = job
    f, parts = fit(name, female)
    lo, k = stand(female)
    tone(parts)
    plain = [p.copy() for p in parts]
    for p in parts:
        rig.settle(p)
        p.pos = rig.lengthen(p.pos)
        p.pos[:, 1] = .001 + (p.pos[:, 1] - lo) * k
    m = np.array([rig.ORDER.index(b) for b in BONES])
    s = surfaces(parts)
    for x in s:
        x["joints"] = m[x["joints"]] * (x["weights"] > 0)
    tex = [f"../fabric/{t}_{q}.png" for t in TEX for q in ("grain", "normal")]
    os.makedirs(GEAR, exist_ok=True)
    skeleton_plain(f"{GEAR}/{name}_{'f' if female else 'm'}.glb", s, tex, name)
    if not female and name in {p.__name__ for p in ARMOUR}:
        loot_model(name, plain)
    return name, female, sum(len(x["idx"]) for x in s)


def skeleton_plain(path, s, tex, name):
    order = [rig.game(b) for b in rig.ORDER]
    glb.figure(path, s, materials(), tex, name, order, {rig.game(b): rig.game(c) for b, c in rig.PARENT.items()}, {rig.game(b): v for b, v in rig.REST.items()}, {})


# -- things in the bag -------------------------------------------------------------
def loot_model(name, parts):
    """The same piece taken off. A ring is too small for that, so it gets a model of its own."""
    if name.endswith("_ring"):
        parts = big_ring("a5281f" if name == "might_ring" else "2f7f9c")
    if name.endswith(("_gloves", "_pauldrons")):    # a pair lies side by side in the bag
        P = np.concatenate([p.pos for p in parts])
        x = np.abs(P[:, 0])
        for p in parts:
            p.pos = p.pos - np.sign(p.pos[:, :1]) * (x.min() - (.5 if "pauld" in name else .08) * (x.max() - x.min())) * (1, 0, 0)
    P = np.concatenate([p.pos for p in parts])
    lo, hi = P.min(0), P.max(0)
    for p in parts:
        p.pos = p.pos - ((lo[0] + hi[0]) / 2, lo[1], (lo[2] + hi[2]) / 2)
    j = {"asset": {"version": "2.0", "generator": "Crown of Ashes | forge"}, "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"name": name, "mesh": 0}]}
    w = glb.Writer(j)
    s = surfaces(parts, (1, 1, 1), skinned=False, dirt=False)
    used = sorted({x["material"] for x in s})
    every = materials()
    j["materials"] = [dict(every[i], doubleSided=True) for i in used]
    j["images"] = [{"uri": f"../fabric/{t}_{q}.png"} for t in TEX for q in ("grain", "normal")]
    j["samplers"] = [{"magFilter": 9729, "minFilter": 9987, "wrapS": 10497, "wrapT": 10497}]
    j["textures"] = [{"source": i, "sampler": 0} for i in range(len(j["images"]))]
    for x in s:
        x["material"] = used.index(x["material"])
    j["meshes"] = [{"name": name, "primitives": [glb.primitive(w, x, False) for x in s]}]
    w.save(f"{LOOT}/{name}.glb")


def big_ring(stone):
    w = np.zeros((1, len(BONES))); w[0, 0] = 1
    t = np.linspace(0, 2 * np.pi, 41)
    o = [tube([(np.cos(k) * .16, .17 + np.sin(k) * .16, 0) for k in t], .024, w, "metal", rgb(BRASS), 12)]
    o.append(ball((0, .345, 0), (.062, .030, .050), w, "metal", rgb(BRASS) * .9, 16, 8))
    o.append(ball((0, .368, 0), (.046, .036, .038), w, "eye", rgb(stone), 14, 9))
    for k in (-1, 1):
        o.append(tube([(k * .052, .345, 0), (k * .046, .375, 0), (k * .030, .392, 0)], [.011, .010, .006], w, "metal", rgb(BRASS), 7))
    return o


if __name__ == "__main__":
    from multiprocessing import Pool
    names = sys.argv[1:] or list(JOBS)
    with Pool(4) as pool:
        for r in pool.imap_unordered(build_gear, [(n, g) for n in names for g in (False, True)]):
            print(*r, flush=True)
