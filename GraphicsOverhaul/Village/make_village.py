"""Builds the village of the overhaul: cottages that differ from each other, and the things people keep in their yards.

python3 GraphicsOverhaul/Village/make_village.py [name ...]   (needs the modules of art/forge: bpy, scipy, numpy)
It borrows the kit of art/forge and writes only into GraphicsOverhaul/Village/models.
A cottage fills the same box as art/ash/buildings/house.glb and has its chimney in the same place, because the game
fits it to its plot and lets the smoke rise from there. Yard things are in cells of the map, a hero is 0.9 tall.
"""
import json, os, struct, sys
from multiprocessing import Pool
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
FORGE = os.path.join(HERE, "../../art/forge")
OUT = os.path.join(HERE, "models")
sys.dont_write_bytecode = True
sys.path.insert(0, FORGE)
import buildings as B
import glb
import masonry
from masonry import CLAY, CRIMSON, DARK, GREY, IRON, LIME, LINEN, OAK, OCHRE, PALE, PINE, ROCK, Kit, Side, V, spin
from village import HAY, MADDER, RUST, SAGE, TEAL, WOAD

FABRIC = "../../../art/ash/fabric/"
SOIL = (.062, .040, .024)


# --- cottages -----------------------------------------------------------------
def cottage_long():
    """Eaves to the street: thatch pulled low over a porch, woad shutters."""
    k = Kit("cottage_long")
    k.stone_base(.40, .36, .09, cz=-.03)
    k.walls(.38, .34, .09, .82, LIME, cz=-.03)
    f, b, r, l = (Side(x, .38, .34, 0, -.03) for x in "fbrl")
    for s in (f, b, r, l):
        k.frame(s, .09, .82, np.linspace(-s.half, s.half, 4 if s in (f, b) else 3), rail=.48,
                braces=[((-s.half + .02, .13), (-s.half * .4, .46))] if s is not f else ())
    k.door(f, .15, .09, .19, .38, paint=WOAD)
    k.window(f, -.17, .34, .15, .16, shutters=WOAD, flowers=True)
    k.window(r, .02, .34, .13, .16, shutters=WOAD), k.window(l, 0, .66, .12, .12)
    k.roof(.49, .49, .68, 1.74, "thatch", axis="x", at=(0, -.01), wall=.11, flare=.24, sag=.055, body=.35, mid=-.02)
    for x in (-.40, .40):
        k.beam((x, 0, .42), (x, .60, .42), .038, .038, OAK), k.beam((x, .46, .42), (x * .72, .60, .42), .024, .026, OAK)
    k.beam((-.42, .60, .42), (.42, .60, .42), .036, .036, OAK)
    k.chimney(.20, -.20, .95, 1.62)
    k.table(-.18, .42, .24, .07, .10), k.lamp(f, .29, .54), k.ivy(l, .12, 0, .75, .09, 130)
    return k


def cottage_stone():
    """Rubble walls below, boards above, grey shakes: the oldest house of the street."""
    k = Kit("cottage_stone")
    k.walls(.37, .38, 0, .60, PALE, mat="masonry"), k.stone_base(.385, .395, .10)
    f, b, r, l = (Side(x, .37, .38) for x in "fbrl")
    F, K, R, L = (Side(x, .39, .41) for x in "fbrl")
    k.box("timber", (0, .72, 0), (.76, .24, .80), OAK, vary=False)
    for s in (F, K, R, L):
        n = 9
        for i in range(n):
            k.box_on(s, "timber", (-s.half + (i + .5) * s.half * 2 / n, .72, .004), (s.half * 2 / n * .93, .26, .022), GREY, amount=.25)
        k.box_on(s, "timber", (0, .595, .010), (s.half * 2 + .04, .036, .040), DARK)
    k.door(f, .17, .10, .19, .36, stone=True, paint=RUST)
    k.window(f, -.16, .36, .14, .16), k.window(r, -.05, .36, .13, .15), k.window(l, .10, .36, .13, .15)
    k.window(F, 0, .72, .16, .13, shutters=RUST), k.window(K, 0, .72, .13, .13)
    k.roof(.50, .49, .74, 1.70, "shake", wall=.08, flare=.14, sag=.030, body=.39, gable=OAK, gable_mat="timber", moss=.55)
    k.chimney(.20, -.20, .95, 1.62, .15, .14)
    k.lamp(f, .02, .52), k.logs(-.43, .05, 4, .022, .30), k.barrel(-.42, .40, .16, .052)
    k.ivy(r, .22, 0, .9, .10, 170)
    return k


def cottage_log():
    """Round logs with crossed ends, a boarded gable and turf-green shingles."""
    k = Kit("cottage_log")
    k.stone_base(.37, .37, .08)
    k.walls(.340, .340, .08, .74, OAK, mat="timber")
    for i in range(9):
        y = .115 + i * .074
        for d in (-1, 1):
            j = k.rng.uniform(.41, .45)
            if d < 0:
                k.pole((-j, y, -.355), (j, y, -.355), .039, .037, PINE, amount=.25)
            else:
                # The front has a gap for the door.
                k.pole((-j, y, .355), (.02 if y < .53 else j, y, .355), .039, .037, PINE, amount=.25)
                if y < .53:
                    k.pole((.27, y, .355), (j, y, .355), .037, .039, PINE, amount=.25)
            k.pole((d * .355, y + .037, -j), (d * .355, y + .037, j), .039, .037, PINE, amount=.25)
    f, b, r, l = (Side(x, .372, .372) for x in "fbrl")
    k.box("timber", (.145, .29, .345), (.25, .42, .03), OAK)
    k.door(Side("f", .372, .362), .145, .08, .19, .40, paint=(.16, .075, .035))
    k.window(f, -.17, .38, .13, .14, shutters=MADDER), k.window(r, 0, .38, .13, .14, shutters=MADDER), k.window(l, 0, .38, .13, .14)
    k.roof(.50, .49, .70, 1.72, "green", wall=.12, flare=.18, sag=.035, body=.36, gable=PINE, gable_mat="timber", moss=.7)
    k.chimney(.20, -.20, .90, 1.62, .15, .13, (.30, .27, .22))
    k.table(-.20, .435, .22, .07, .10), k.bucket(.36, .44), k.lamp(f, .31, .50)
    return k


def cottage_lean():
    """Clay walls and a thatched gable, with a shed for firewood along one side."""
    k = Kit("cottage_lean")
    k.stone_base(.29, .385, .10, cx=.09)
    k.walls(.27, .365, .10, .80, CLAY, cx=.09)
    f, b, r, l = (Side(x, .27, .365, .09, 0) for x in "fbrl")
    for s in (f, b, r, l):
        k.frame(s, .10, .82, (-s.half, -.02, s.half) if s in (r, l) else (-s.half, s.half), rail=.50,
                braces=[((-s.half + .02, .14), (-.04, .48)), ((s.half - .02, .54), (.05, .78))] if s in (r, b) else ())
    k.door(f, .08, .10, .19, .36, paint=SAGE), k.window(f, -.13, .38, .11, .14, shutters=None, flowers=True)
    k.window(f, 0, .67, .13, .12, shutters=SAGE), k.window(r, .12, .36, .13, .15, shutters=SAGE)
    k.roof(.49, .40, .74, 1.74, "thatch", at=(.09, 0), wall=.075, flare=.17, sag=.05, body=.28)
    k.canopy(-.36, .36, .20, .27, l, "shake", y=.66)
    for z in (-.20, .02, .24):
        k.logs(-.33, z, 5, .023, .20)
    k.box("timber", (-.33, .015, .02), (.24, .03, .66), OAK)
    k.chimney(.20, -.20, .95, 1.62)
    k.lamp(f, .22, .55), k.barrel(.42, .43, .17, .055, open_=True)
    return k


# --- yards --------------------------------------------------------------------
def woodpile():
    """Split logs between stakes, a chopping block and an axe."""
    k = Kit("yard_woodpile")
    for x in (-.40, .22):
        for z in (-.36, -.16):
            k.pole((x, 0, z), (x + k.rng.normal(0, .008), .46, z), .016, .013, OAK, n=6)
    k.beam((-.42, .012, -.33), (.24, .012, -.33), .03, .024, OAK), k.beam((-.42, .012, -.19), (.24, .012, -.19), .03, .024, OAK)
    for row in range(7):
        n = 10 if row < 5 else 10 - (row - 4) * 3
        for i in range(n):
            x, y, r = -.36 + (i + .5 * (row % 2)) * .057, .05 + row * .050, k.rng.uniform(.023, .029)
            if x > .20:
                continue
            j, bark = k.rng.uniform(-.014, .014), k.rng.random() < .6
            k.pole((x, y, -.36 + j), (x, y, -.16 + j), r, r * .95, OAK if bark else PINE, n=6, amount=.25)
            k.pole((x, y, -.16 + j), (x, y, -.157 + j), r * .82, r * .82, (.36, .25, .14), n=6)
    k.pole((.10, 0, .16), (.10, .15, .16), .085, .078, OAK, n=11), k.pole((.10, .15, .16), (.10, .154, .16), .068, .068, (.36, .25, .14), n=11)
    k.beam((.08, .17, .16), (-.12, .34, .20), .014, .018, PINE), k.box("metal", (.085, .175, .16), (.085, .055, .014), (.16, .16, .17), .2)
    for i in range(7):
        g, d = k.rng.uniform(0, 6.3), k.rng.uniform(.13, .27)
        a = V(.10 + np.cos(g) * d, .018, .16 + np.sin(g) * d * .7)
        g = k.rng.uniform(0, 3)
        k.beam(a, a + V(np.cos(g), 0, np.sin(g)) * .13, .034, .026, (.30, .205, .115), amount=.25)
    return k


def cart():
    """Two-wheeled hand cart resting on its shafts, half full of hay."""
    k = Kit("yard_cart")
    y = .24
    for x in (-.17, .17):
        k.beam((x, y, -.34), (x, .05, .52), .026, .030, OAK)
    slope = lambda z: y - (z + .34) * .19 / .86
    for i in range(7):
        z = -.31 + i * .078
        k.box("timber", (0, slope(z) + .024, z), (.40, .016, .072), PINE, tilt=.217, amount=.22)
    for x in (-.20, .20):
        for h in (.075, .15):
            k.beam((x, slope(-.34) + h, -.34), (x, slope(.18) + h, .18), .014, .058, GREY)
        for z in (-.33, -.08, .17):
            k.beam((x, slope(z), z), (x, slope(z) + .19, z), .022, .022, OAK)
    k.beam((-.20, slope(-.34) + .11, -.35), (.20, slope(-.34) + .11, -.35), .014, .12, GREY)
    k.pole((-.27, .17, -.08), (.27, .17, -.08), .018, .018, OAK)
    for x in (-1, 1):
        k.wheel((x * .255, .17, -.08), .165, (x, 0, 0))
    k.beam((-.17, .07, .46), (.17, .07, .46), .020, .020, OAK)
    k.lathe("thatch", (0, slope(-.1) + .03, -.10), [(.185, 0), (.19, .07), (.14, .16), (.05, .21), (.001, .215)], HAY, 13)
    for i in range(26):
        g, d = k.rng.uniform(0, 6.3), k.rng.uniform(.03, .17)
        a = V(np.cos(g) * d, slope(-.1) + .24 - d * .75, -.10 + np.sin(g) * d)
        k.beam(a, a + V(np.cos(g) * .08, -.02, np.sin(g) * .08), .012, .006, HAY, "thatch")
    return k


def laundry():
    """Two poles with a line. The cloth is a node of its own, because it moves and is taken in when it rains."""
    k = Kit("yard_laundry")
    for x in (-.44, .44):
        k.pole((x, 0, 0), (x * 1.03, .74, 0), .018, .014, OAK, n=7), k.beam((x * 1.02, .70, -.05), (x * 1.02, .70, .05), .014, .014, OAK)
    k.beam((.44, .02, .15), (.45, .46, 0), .012, .012, OAK), k.beam((-.44, .02, -.15), (-.45, .46, 0), .012, .012, OAK)
    n = np.linspace(-.44, .44, 9)
    line = lambda x: .69 - .055 * (1 - (x / .44) ** 2)
    for a, b in zip(n[:-1], n[1:]):
        k.pole((a, line(a), 0), (b, line(b), 0), .004, .004, LINEN, "cloth", n=4)
    k.lathe("timber", (.18, 0, .16), [(.075, 0), (.10, .07), (.092, .07), (.075, .03), (.001, .03)], PINE, 11), k.rock((.18, .055, .16), (.13, .05, .13), LINEN, "plaster")
    c = Kit("yard_laundry_cloth")
    x = -.37
    for w, h, col in ((.25, .36, LINEN), (.11, .22, MADDER), (.20, .30, (.40, .38, .33)), (.10, .19, WOAD)):
        us, vs = np.linspace(0, 1, 6), np.linspace(1, 0, 6)
        p = c.rng.uniform(0, 6)
        c.grid("cloth", np.array([[(x + u * w, line(x + u * w) - v * h * (1 + .03 * np.sin(u * 5 + p)), .014 * np.sin(u * 9 + p) * (.3 + v)) for u in us] for v in vs]), col, both=True, keep=True)
        x += w + .025
    return k, c


def garden():
    """A bed of cabbages and onions inside a low wattle fence."""
    k = Kit("yard_garden")
    r = k.rng
    for i in range(3):
        z = -.26 + i * .26
        k.solid("plaster", [(x, y, z + d) for x, w in ((-.38, .08), (.38, .08)) for y, d in ((0, -.10), (0, .10), (.045, -.05), (.045, .05))], SOIL, .1)
        for j in range(6 if i != 1 else 11):
            x = -.33 + j * (.132 if i != 1 else .066) + r.normal(0, .008)
            if i != 1:
                size = r.uniform(.75, 1.15)
                for leaf in range(7):
                    g = leaf * 2.4 + r.uniform(0, 1)
                    d, up = V(np.cos(g), 0, np.sin(g)), .020 + .004 * leaf
                    c = V(x, .055, z)
                    tip, side = c + d * .058 * size + V(0, up, 0), np.cross(V(0, 1, 0), d) * .030 * size
                    k.solid("plaster", [c, c + d * .035 * size + side + V(0, up, 0), c + d * .035 * size - side + V(0, up, 0), tip, c + d * .035 * size + V(0, up - .012, 0)], (.085, .165, .060), .25)
                k.rock((x, .080, z), (.052 * size,) * 3, (.150, .235, .095), "plaster", 9)
            else:
                for _ in range(4):
                    k.beam((x, .04, z), (x + r.normal(0, .018), .15 + r.uniform(0, .04), z + r.normal(0, .018)), .007, .004, (.070, .150, .035), "plaster")
    wattle(k, (-.47, -.45), (.47, -.45)), wattle(k, (-.47, -.45), (-.47, .43)), wattle(k, (.47, -.45), (.47, .43)), wattle(k, (-.47, .43), (.10, .43))
    k.bucket(.32, .40)
    return k


def wattle(k, a, b, h=.20):
    """Stakes with rods woven between them."""
    a, b = V(a[0], 0, a[1]), V(b[0], 0, b[1])
    n = max(2, int(round(np.linalg.norm(b - a) / .15)))
    way = (b - a) / np.linalg.norm(b - a)
    out = V(way[2], 0, -way[0])
    for i in range(n + 1):
        k.pole(a + (b - a) * i / n, a + (b - a) * i / n + V(0, h * k.rng.uniform(1.05, 1.35), 0), .013, .010, OAK, n=5)
    for row in range(5):
        y = .03 + row * (h - .03) / 5
        p = [a + (b - a) * i / n + out * .014 * (-1) ** (i + row) + V(0, y + k.rng.normal(0, .004), 0) for i in range(n + 1)]
        for q, w in zip(p[:-1], p[1:]):
            k.beam(q, w, .013, .030, GREY, up=out, amount=.3)


def fence():
    """One cell of wattle fence with a pot and a drying cloth on the stakes."""
    k = Kit("yard_fence")
    wattle(k, (-.49, 0), (.49, 0), .30)
    k.lathe("stone", (.165, .34, 0), [(.030, 0), (.045, .03), (.040, .065), (.024, .08), (.030, .092), (.001, .092)], (.26, .125, .065), 10)
    return k


def haystack():
    k = Kit("yard_haystack")
    k.lathe("thatch", (0, 0, 0), [(.33, 0), (.36, .10), (.35, .26), (.26, .46), (.12, .62), (.03, .69), (.001, .70)], HAY, 18)
    k.pole((0, .5, 0), (.01, .82, 0), .014, .010, OAK, n=6)
    for i in range(90):
        g, t = k.rng.uniform(0, 6.3), k.rng.uniform(0, 1)
        d, y = np.interp(t, (0, .4, .7, 1), (.355, .35, .24, .10)), np.interp(t, (0, .4, .7, 1), (.05, .27, .48, .63))
        a = V(np.cos(g) * d, y, np.sin(g) * d)
        k.beam(a, a + V(np.cos(g) * .05, -.07, np.sin(g) * .05), .014, .006, np.array(HAY) * k.rng.uniform(.7, 1.2), "thatch")
    a, b = V(.30, 0, .26), V(.13, .62, .12)
    k.pole(a, b, .010, .009, PINE, n=6)
    for i in (-1, 0, 1):
        k.pole(b + (i * .012, 0, 0), b + (i * .035, .13, -.02), .005, .003, IRON, "metal", n=5)
    return k


def stores():
    """Barrels, a crate of apples and sacks by the wall."""
    k = Kit("yard_stores")
    k.barrel(-.26, -.24, .26, .092), k.barrel(-.06, -.28, .26, .092, open_=True), k.barrel(-.36, -.03, .20, .072)
    k.crate(.18, -.26, .20, yaw=.12, fill=(.30, .055, .030)), k.crate(.36, -.20, .15, yaw=-.3)
    k.sack(.10, -.05, .13), k.sack(.25, -.02, .12, col=(.30, .25, .17)), k.bucket(-.16, -.06, .09)
    return k


def bench():
    """A bench at the wall with a jug, a broom and a grindstone."""
    k = Kit("yard_bench")
    k.box("timber", (-.12, .17, -.32), (.50, .026, .15), PINE)
    for x in (-.31, .07):
        k.box("timber", (x, .08, -.32), (.035, .16, .13), OAK)
    k.lathe("stone", (-.02, .183, -.33), [(.026, 0), (.040, .03), (.036, .06), (.020, .08), (.026, .095), (.001, .095)], (.30, .145, .075), 10)
    k.beam((.20, .02, -.28), (.24, .56, -.42), .014, .014, PINE)
    for i in range(12):
        k.beam((.205, .15, -.31), (.195 + k.rng.normal(0, .022), .0, -.27 + k.rng.normal(0, .018)), .008, .006, HAY, "thatch")
    for x in (.34, .46):
        k.beam((x, 0, -.38), (x, .25, -.26), .024, .024, OAK), k.beam((x, 0, -.14), (x, .25, -.26), .024, .024, OAK)
    k.pole((.37, .24, -.26), (.43, .24, -.26), .115, .115, ROCK, "stone", n=16), k.pole((.32, .24, -.26), (.50, .24, -.26), .010, .010, IRON, "metal", n=6)
    return k


COTTAGES = dict(cottage_long=cottage_long, cottage_stone=cottage_stone, cottage_log=cottage_log, cottage_lean=cottage_lean)
YARD = dict(yard_woodpile=woodpile, yard_cart=cart, yard_laundry=laundry, yard_garden=garden, yard_fence=fence, yard_haystack=haystack, yard_stores=stores, yard_bench=bench)


def box_of_house():
    j, _ = glb.read(os.path.join(HERE, "../../art/ash/buildings/house.glb"))
    at = [j["accessors"][p["attributes"]["POSITION"]] for m in j["meshes"] for p in m["primitives"]]
    return np.min([a["min"] for a in at], 0), np.max([a["max"] for a in at], 0)


def fit(parts):
    """The game measured the box of its own house. The cottage takes the same one."""
    lo, hi = (np.array(f([f(p["pos"].reshape(-1, 3), axis=0) for p in parts if len(p["pos"])], axis=0)) for f in (np.min, np.max))
    a, b = box_of_house()
    scale = (b - a) / (hi - lo)
    print("   fit", np.round(scale, 3))
    for p in parts:
        p["pos"] = (p["pos"] - lo) * scale + a
    return parts


def build(name):
    B.OUT = OUT
    made = {**COTTAGES, **YARD}[name]()
    made = made if isinstance(made, tuple) else (made,)
    groups = [(("Body", "Cloth")[i], (0, 0, 0), k.finish()) for i, k in enumerate(made)]
    if name in COTTAGES:
        fit(groups[0][2])
    masonry.write(name, groups)
    # The forge names the pictures from its own folder.
    path = os.path.join(OUT, name + ".glb")
    b = open(path, "rb").read()
    n = struct.unpack("<I", b[12:16])[0]
    text = b[20:20 + n].decode().rstrip().replace('"../fabric/', '"' + FABRIC).encode()
    text += b" " * (-len(text) % 4)
    rest = b[20 + n:]
    open(path, "wb").write(struct.pack("<III", 0x46546C67, 2, 20 + len(text) + len(rest)) + struct.pack("<II", len(text), 0x4E4F534A) + text + rest)


if __name__ == "__main__":
    names = sys.argv[1:] or [*COTTAGES, *YARD]
    with Pool(4) as pool:
        pool.map(build, names, 1)
