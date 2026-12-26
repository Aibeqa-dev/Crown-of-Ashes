"""Every building of the settlement, assembled from masonry.py.

python3 village.py            all of them
python3 village.py house gate only these
"""
import os, sys
from multiprocessing import Pool
import numpy as np
import buildings as B
import glb
from masonry import *

TEAL, RUST, MADDER, SAGE, WOAD = (.055, .120, .115), (.27, .085, .035), (.25, .045, .035), (.090, .125, .060), (.045, .075, .145)
HAY = (.42, .31, .13)


def house():
    """Thatched cottage: gable to the street, upper floor leaning out."""
    k = Kit("house")
    k.stone_base(.375, .385, .10)
    k.walls(.355, .365, .10, .56, OCHRE)
    k.walls(.395, .415, .56, .80, LIME)
    f, b, r, l = (Side(x, .355, .365) for x in "fbrl")
    F, K, R, L = (Side(x, .395, .415) for x in "fbrl")
    for s in (f, b, r, l):
        k.frame(s, .10, .56, (-s.half, 0 if s is not f else -.02, s.half), rail=.33 if s in (b, l) else None,
                braces=[((-s.half + .02, .14), (-.05, .52))] if s in (b, l) else ())
        k.joists(s, .565, .05, 5)
    for s in (F, K, R, L):
        k.frame(s, .58, .82, np.linspace(-s.half, s.half, 5), rail=None)
    k.door(f, -.19, .10, .19, .36, stone=True)
    k.window(f, .17, .36, .15, .17, shutters=TEAL, flowers=True)
    k.window(r, .14, .36, .14, .17, shutters=TEAL)
    k.window(R, -.10, .70, .12, .13)
    k.window(L, 0, .70, .12, .13)
    k.roof(.49, .50, .72, 1.74, "thatch", wall=.075, flare=.16, sag=.045, body=.40)
    k.chimney(.20, -.20, .95, 1.62)
    k.ivy(r, -.25, 0, .85, .10, 170)
    k.lamp(f, -.03, .54)
    k.barrel(.40, .43, .17, .055, open_=True)
    k.logs(.43, -.12, 3, .024, .26)
    return k


def workshop():
    """Builder: shake roof, boarded gable, timber and ladders by the wall."""
    k = Kit("workshop")
    k.stone_base(.36, .33, .09, cz=-.06)
    k.walls(.34, .31, .09, .78, OCHRE, cz=-.06)
    f, b, r, l = (Side(x, .34, .31, 0, -.06) for x in "fbrl")
    for s in (f, b, r, l):
        k.frame(s, .09, .80, (-s.half, .02, s.half), rail=.46, braces=[((-s.half + .02, .13), (-.02, .44))] if s is not f else ())
    k.door(f, -.17, .09, .19, .36, paint=GREY)
    k.window(f, .17, .33, .15, .15, shutters=RUST)
    k.window(f, .17, .63, .12, .12)
    k.window(r, 0, .62, .13, .14, shutters=RUST)
    k.canopy(-.36, .36, .10, .22, f, "shake", y=.60, posts=True)
    k.roof(.49, .47, .74, 1.74, "shake", axis="x", at=(0, -.03), wall=.12, flare=.22, sag=.04, gable=OAK, gable_mat="timber", body=.315, mid=.03)
    k.chimney(-.22, -.18, 1.0, 1.70, .11, .11)
    for i in range(5):
        k.beam((.44 + i * .010, 0, .10 - i * .055), (.395, .82 - i * .05, .07 - i * .055), .034, .014, PINE, up=(1, 0, 0))
    for u in (-.44, -.34):
        k.beam((-.45, 0, u + .30), (-.38, .92, u + .30), .016, .018, GREY)
    for i in range(7):
        q = (i + .7) / 7.6
        k.beam((-.45 + .07 * q, .92 * q, -.15), (-.45 + .07 * q, .92 * q, -.03), .012, .014, GREY)
    k.table(.24, .43, .26, .09, .17)
    k.box("metal", (.20, .19, .43), (.10, .02, .03), IRON), k.box("timber", (.29, .195, .43), (.07, .03, .05), PINE)
    k.logs(-.30, .42, 2, .030, .26, "x")
    return k


def hut():
    """Wash-house 1 by 2: boiler chimney, tubs, linen on a line."""
    k = Kit("hut")
    k.stone_base(.39, .72, .30, cz=-.14)
    k.walls(.375, .705, .30, .80, LIME, cz=-.14)
    f, b, r, l = (Side(x, .375, .705, 0, -.14) for x in "fbrl")
    for s in (f, b):
        k.frame(s, .30, .82, (-s.half, 0, s.half))
    for s in (r, l):
        k.frame(s, .30, .82, np.linspace(-s.half, s.half, 5), rail=.56, braces=[((-.66, .34), (-.37, .54)), ((.66, .34), (.37, .54))])
        k.window(s, -.18, .66, .14, .15), k.window(s, .18, .66, .14, .15)
    k.door(f, -.13, .02, .20, .42, stone=True, paint=TEAL)
    k.window(f, .19, .50, .14, .16, shutters=TEAL)
    k.roof(.84, .49, .74, 1.70, "clay", at=(0, -.12), wall=.12, flare=.22, sag=.055, body=.38)
    k.dormer(1, .15, .28, .24, .20, "z", (0, -.12), k.P)
    k.chimney(-.16, -.55, .9, 1.72, .16, .16)
    k.lathe("timber", (.24, 0, .82), [(.105, 0), (.130, .13), (.115, .13), (.105, .10), (.001, .10)], PINE, 14)
    k.lathe("stone", (.24, .108, .82), [(.108, 0), (.001, .003)], (.16, .20, .21), 14)
    k.lathe("metal", (.24, .06, .82), [(.121, -.01), (.126, 0), (.123, .01)], IRON, 14)
    k.bucket(.05, .88), k.bucket(-.38, .80)
    for x in (-.45, .45):
        k.pole((x, 0, .68), (x * .98, .52, .70), .016, .013, GREY)
    k.beam((-.45, .50, .70), (.45, .50, .70), .006, .006, LINEN)
    for u, w, h, c in ((-.33, .13, .15, LINEN), (.12, .14, .19, (.50, .47, .40)), (.31, .12, .14, WOAD)):
        cloth(k, V(u, .50, .70), (w, h), c)
    k.ivy(l, .45, .05, .95, .13, 170)
    return k


def cloth(k, at, size, col, sway=.012):
    n = np.linspace(-1, 0, 6)
    k.grid("cloth", np.array([[at + V(x * size[0], y * size[1], sway * np.sin(x * 9 + y * 4) * -y) for x in (-.5, -.2, .1, .5)] for y in n]), col, both=True)


def infirmary():
    k = Kit("infirmary")
    k.stone_base(.37, .33, .34, cz=-.05)
    k.walls(.355, .315, .34, .76, LIME, cz=-.05)
    f, b, r, l = (Side(x, .355, .315, 0, -.05) for x in "fbrl")
    for s in (f, b, r, l):
        k.frame(s, .34, .78, (-s.half, 0, s.half), braces=[((-s.half + .02, .38), (-.02, .72))] if s in (b, l) else ())
    k.door(f, -.16, .06, .19, .40, stone=True, paint=SAGE)
    k.window(f, .17, .55, .16, .18, shutters=SAGE, flowers=True)
    k.window(r, 0, .56, .15, .18, shutters=SAGE, flowers=True)
    k.roof(.46, .49, .70, 1.73, "green", at=(0, -.02), wall=.10, flare=.24, sag=.04, moss=.5, body=.36)
    k.dormer(1, -.05, .30, .24, .20, "z", (0, -.02), k.P, "green", .28)
    k.chimney(-.18, -.22, .9, 1.62, .12, .12)
    k.canopy(-.03, .37, .09, .19, f, stripes=[SAGE, LINEN], y=.76, posts=False)
    k.table(.22, .40, .30, .10, .15)
    for i in range(6):
        k.rock((.11 + i * .045, .185, .40 + .02 * (-1) ** i), (.036, .055, .036), [(.08, .16, .04), (.16, .20, .06), (.30, .14, .26)][i % 3], "plaster", 7)
    for i in range(5):
        p = f(-.03 + i * .09, .70, .10)
        k.beam(p + V(0, .03, 0), p, .008, .008, HAY)
        k.rock(p - V(0, .035, 0), (.036, .080, .036), [(.10, .16, .05), (.20, .20, .08), (.26, .16, .24)][i % 3], "plaster", 8)
    for x, z in ((-.40, .40), (-.30, .44), (.42, .22)):
        k.lathe("stone", (x, 0, z), [(.030, 0), (.044, .06), (.036, .06), (.001, .055)], RUST, 10)
        k.rock((x, .085, z), (.07, .07, .07), (.07, .14, .035), "plaster", 9)
    k.ivy(r, -.22, 0, .95, .09, 200)
    return k


def weavery():
    """Tailor: dyed cloth hung out to dry."""
    k = Kit("weavery")
    k.stone_base(.36, .36, .10, cz=-.05)
    k.walls(.34, .34, .10, .56, LIME, cz=-.05)
    k.walls(.385, .385, .56, .82, OCHRE, cz=-.05)
    f, b, r, l = (Side(x, .34, .34, 0, -.05) for x in "fbrl")
    F, K, R, L = (Side(x, .385, .385, 0, -.05) for x in "fbrl")
    for s in (f, b, r, l):
        k.frame(s, .10, .56, (-s.half, .01, s.half), rail=.34 if s is not f else None)
        k.joists(s, .565, .055, 5)
    for s in (F, K, R, L):
        k.frame(s, .58, .84, np.linspace(-s.half, s.half, 5))
        k.window(s, 0 if s in (F, R) else .19, .71, .14, .14)
    k.door(f, -.17, .10, .18, .36, paint=WOAD)
    k.window(f, .16, .36, .17, .18, shutters=WOAD)
    k.canopy(.0, .36, .10, .16, f, stripes=[WOAD, LINEN], y=.55, posts=False)
    k.roof(.49, .48, .78, 1.74, "shake", axis="x", at=(0, -.03), wall=.10, flare=.22, sag=.04, body=.39, mid=.02)
    k.dormer(-1, .1, .26, .26, .20, "x", (0, -.03), k.P, "shake")
    k.chimney(.22, -.22, 1.0, 1.70, .11, .11)
    for z, x in ((.46, -.02), (.46, .46)):
        k.pole((x, 0, z), (x, .34, z), .013, .011, GREY)
    k.beam((-.03, .335, .46), (.47, .335, .46), .012, .012, GREY)
    for i, c in enumerate(((.20, .050, .040), (.34, .235, .080), (.055, .080, .125))):
        cloth(k, V(.07 + i * .15, .335, .465), (.125, .24 + .02 * (i % 2)), c)
    for i, c in enumerate((WOAD, MADDER, (.45, .29, .06), SAGE)):
        k.pole((.40, .028, -.12 + i * .06), (.47, .028, -.12 + i * .06), .026, .026, c, "cloth")
    k.lamp(f, -.02, .52, .08)
    return k


def market():
    """Trader's stall: striped awning, crates and a painted sign."""
    k = Kit("market")
    k.stone_base(.42, .20, .07, cz=-.24, big=False)
    k.walls(.40, .18, .07, .86, OCHRE, cz=-.24)
    f, b, r, l = (Side(x, .40, .18, 0, -.24) for x in "fbrl")
    for s in (f, b, r, l):
        k.frame(s, .07, .88, (-s.half, 0, s.half), rail=.48, braces=[((-s.half + .02, .52), (-.02, .84))] if s is b else ())
    k.door(f, -.27, .07, .17, .36)
    k.window(f, .11, .33, .30, .20, wood=OAK)
    k.window(f, .11, .72, .13, .14, shutters=MADDER)
    k.canopy(-.46, .46, .17, .46, f, stripes=[MADDER, LINEN], y=.66, posts=True)
    k.roof(.48, .32, .80, 1.60, "clay", axis="x", at=(0, -.18), wall=.08, flare=.20, sag=.035, body=.185, mid=.06)
    k.box("timber", (.10, .15, .15), (.62, .025, .16), PINE)
    for x in (-.18, .10, .38):
        k.box("timber", (x, .07, .15), (.03, .14, .13), OAK)
    for i, (x, c) in enumerate(((-.13, (.42, .06, .04)), (.02, (.45, .30, .06)), (.17, (.14, .22, .06)), (.32, (.40, .18, .05)))):
        k.crate(x, .15, .11, .16, k.rng.uniform(-.1, .1), c)
    k.crate(-.38, .36, .14, 0, .2, (.42, .32, .12)), k.crate(.38, .40, .12, 0, -.3)
    k.sack(.22, .42, .10), k.sack(-.20, .42, .085), k.barrel(-.42, .10, .16, .052)
    k.lantern((-.40, .42, .24)), k.lantern((.40, .42, .24))
    return k


def sawmill():
    """Carpenter 2 by 1: open shed on posts, boards and a frame saw."""
    k = Kit("sawmill")
    k.stone_base(.40, .36, .09, cx=-.52, cz=-.04)
    k.walls(.385, .345, .09, .76, OCHRE, cx=-.52, cz=-.04)
    f, b, r, l = (Side(x, .385, .345, -.52, -.04) for x in "fbrl")
    for s in (f, b, r, l):
        k.frame(s, .09, .78, (-s.half, 0, s.half), rail=.44, braces=[((-s.half + .02, .13), (-.02, .42))] if s in (b, l) else ())
    k.door(f, -.18, .09, .19, .36, paint=GREY)
    k.window(f, .18, .32, .16, .15, shutters=RUST), k.window(f, .0, .62, .13, .13), k.window(l, 0, .60, .14, .14, shutters=RUST)
    for x in (.02, .45, .90):
        for z in (-.36, .34):
            k.rock((x, .02, z), (.10, .07, .10), PALE)
            k.beam((x, .03, z), (x, .76, z), .050, .050, OAK)
            for d in (-1, 1):
                if -.1 < x + d * .14 < .95:
                    k.beam((x, .58, z), (x + d * .14, .73, z), .028, .032, OAK)
    for z in (-.36, .34):
        k.beam((-.12, .77, z), (.93, .77, z), .045, .05, OAK)
    for i in range(9):
        k.box("timber", (.07 + i * .10, .36 + k.rng.uniform(-.01, .01), -.37), (.094, .66, .018), GREY, amount=.25)
    k.roof(.97, .49, .72, 1.52, "shake", axis="x", wall=.07, flare=.20, sag=.05, gable=OAK, gable_mat="timber", body=.35, mid=.04)
    k.dormer(-1, -.52, .26, .26, .19, "x", (0, 0), k.P, "shake")
    k.chimney(-.70, -.20, .9, 1.50, .13, .13)
    # Sawing bench with a log and a frame saw
    for x in (.28, .66):
        for d in (-1, 1):
            k.beam((x, 0, .10 + d * .09), (x, .20, .10 - d * .05), .022, .026, OAK)
    k.pole((.16, .23, .10), (.80, .23, .10), .052, .046, (.17, .11, .065), n=9)
    k.beam((.49, .48, -.04), (.49, .48, .24), .022, .022, PINE)
    k.beam((.49, .16, .10), (.49, .48, .10), .004, .034, (.22, .22, .23), "metal", up=(0, 0, 1))
    for i in range(5):
        k.box("timber", (.52 + k.rng.uniform(-.02, .02), .015 + i * .026, .41), (.62, .020, .09 + .02 * (i % 2)), (.30, .195, .105), k.rng.uniform(-.03, .03), amount=.18)
    k.logs(.80, -.13, 3, .042, .34, "x")
    k.logs(-.15, .42, 3, .026, .15, "z")
    for i in range(26):
        k.rock((k.rng.uniform(.28, .70), .004, k.rng.uniform(-.02, .28)), (.035, .012, .03), (.42, .29, .15), "timber", 5)
    k.lantern((.45, .62, .30))
    return k


def forge_hall(name, stone_col):
    """Shared body of the smithy and the crematorium: stone hall with an open furnace bay."""
    k = Kit(name)
    k.stone_base(.41, .36, .74, cx=-.52, cz=-.05, col=stone_col, big=False)
    f, b, r, l = (Side(x, .41, .36, -.52, -.05) for x in "fbrl")
    k.stone_base(.93, .37, .08, cz=-.04, col=stone_col)
    k.box("masonry", (.42, .40, -.37), (1.00, .76, .06), stone_col, vary=False)
    for x in (-.05, .92):
        k.beam((x, .06, .33), (x, .76, .33), .055, .055, OAK)
        k.beam((x, .58, .33), (x + (.14 if x < 0 else -.14), .74, .33), .03, .034, OAK)
    k.beam((.92, .06, -.34), (.92, .76, -.34), .055, .055, OAK)
    k.beam((-.10, .77, .33), (.95, .77, .33), .05, .05, OAK)
    k.door(f, -.16, .08, .20, .40, stone=True, paint=OAK)
    k.window(f, .19, .42, .14, .17), k.window(l, 0, .44, .14, .18)
    return k, f, l


def smithy():
    k, f, l = forge_hall("smithy", (.33, .31, .28))
    k.roof(.97, .49, .73, 1.55, "slate", axis="x", wall=.05, flare=.20, sag=.045, gable=OCHRE, body=.36, mid=.05)
    # Hearth with a hood that climbs into the great chimney
    k.stone_base(.17, .15, .26, cx=.40, cz=-.20, col=(.30, .27, .24), big=False)
    k.box("light", (.40, .272, -.18), (.24, .03, .20), GLOW)
    for i in range(14):
        k.rock((.40 + k.rng.uniform(-.13, .13), .285, -.18 + k.rng.uniform(-.10, .10)), (.045, .035, .045), (.03, .025, .022))
    k.solid("masonry", [(.40 + i * w, y, -.22 + j * d) for y, w, d in ((.52, .20, .16), (.80, .10, .10)) for i in (-1, 1) for j in (-1, 1)], (.30, .27, .24), vary=False)
    k.chimney(.40, -.22, .78, 1.76, .24, .22, (.33, .30, .27))
    k.box("light", (.40, .15, -.048), (.13, .11, .012), GLOW)
    # Anvil, trough, tools
    k.pole((.62, .06, .16), (.62, .19, .16), .060, .055, OAK, n=9)
    k.box("metal", (.62, .215, .16), (.07, .05, .06), (.09, .09, .10)), k.box("metal", (.62, .250, .16), (.17, .030, .06), (.13, .13, .14))
    k.solid("metal", [(.70, .262, .135), (.70, .262, .185), (.70, .238, .14), (.70, .238, .18), (.76, .258, .16)], (.13, .13, .14))
    k.box("timber", (.13, .12, .22), (.22, .12, .11), OAK), k.box("stone", (.13, .178, .22), (.19, .01, .08), (.05, .075, .085))
    for i in range(5):
        k.beam((.66 + i * .05, .50, -.335), (.66 + i * .05, .50 - .16 - .04 * (i % 2), -.330), .010, .010, OAK)
        k.box("metal", (.66 + i * .05, .50 - .18 - .04 * (i % 2), -.325), (.036, .05, .018), (.10, .10, .11))
    k.wheel((-.10, .17, .40), .13, (0, .25, 1))
    k.barrel(.86, .40, .17, .055, open_=True), k.crate(-.86, .40, .13, 0, .2, (.03, .028, .03)), k.logs(-.70, .42, 2, .028, .12)
    k.lamp(f, .03, .62)
    return k


def smelter():
    """Crematorium: dark stone, a heavy furnace and a tall stack."""
    dark = (.215, .21, .205)
    k, f, l = forge_hall("smelter", dark)
    k.roof(.97, .49, .73, 1.42, "slate", axis="x", wall=.05, flare=.20, sag=.040, gable=(.30, .28, .25), moss=.4, body=.36, mid=.05)
    k.lathe("masonry", (.42, .05, -.12), [(.30, 0), (.30, .16), (.27, .32), (.19, .44), (.12, .52), (.12, .72)], dark, 16)
    s = Side("f", .3, .175, .42, 0)
    k.box_on(s, "stone", (0, .22, .0), (.26, .28, .06), (.24, .23, .22))
    k.box_on(s, "light", (0, .20, .034), (.14, .17, .01), GLOW)
    for i in range(4):
        k.box_on(s, "metal", (-.054 + i * .036, .20, .044), (.010, .18, .010), IRON)
    for g in np.linspace(0, np.pi, 6):
        k.rock(s(np.cos(g) * .105, .28 + np.sin(g) * .06, .02), (.055, .055, .07), (.27, .26, .245))
    k.solid("masonry", [(.42 + i * w, y, -.12 + j * w) for y, w in ((.70, .15), (1.70, .105)) for i in (-1, 1) for j in (-1, 1)], dark, vary=False)
    for y in (1.18, 1.66):
        k.box("stone", (.42, y, -.12), (.285 - .06 * (y > 1.5), .035, .285 - .06 * (y > 1.5)), (.25, .24, .23))
    for i in (-1, 1):
        for j in (-1, 1):
            k.box("stone", (.42 + i * .085, 1.72, -.12 + j * .085), (.05, .09, .05), (.25, .24, .23))
    k.box("stone", (.42, 1.69, -.12), (.15, .02, .15), (.01, .009, .009))
    k.logs(.80, .10, 4, .032, .30, "z"), k.logs(.06, .30, 3, .028, .22, "x")
    for x in (-.88, -.16):
        k.box("stone", (x, .10, .42), (.09, .20, .09), (.27, .26, .245)), k.lantern((x, .24, .42), .038)
    k.ivy(l, .15, .05, .85, .12, 160)
    return k


def bakery():
    """Kitchen 2 by 1: domed bread oven, bread on the counter."""
    k = Kit("bakery")
    k.stone_base(.60, .35, .10, cx=-.30, cz=-.07)
    k.walls(.58, .335, .10, .78, LIME, cx=-.30, cz=-.07)
    f, b, r, l = (Side(x, .58, .335, -.30, -.07) for x in "fbrl")
    for s in (f, b):
        k.frame(s, .10, .80, np.linspace(-s.half, s.half, 5), rail=.54, braces=[((-.55, .14), (-.31, .52)), ((.55, .14), (.31, .52))] if s is b else ())
    for s in (r, l):
        k.frame(s, .10, .80, (-s.half, 0, s.half), rail=.54, braces=[((-s.half + .02, .14), (-.02, .52))])
    k.door(f, -.42, .10, .20, .38, stone=True)
    k.window(f, .0, .34, .20, .19), k.window(f, .40, .34, .15, .18, shutters=MADDER), k.window(f, -.13, .67, .12, .12), k.window(f, .15, .67, .12, .12)
    k.window(l, .02, .40, .15, .17, shutters=MADDER, flowers=True)
    k.canopy(-.21, .20, .10, .20, f, stripes=[MADDER, LINEN], y=.56, posts=False)
    k.roof(.66, .49, .74, 1.60, "clay", axis="x", at=(-.31, 0), wall=.08, flare=.22, sag=.045, body=.34, mid=.07)
    k.dormer(-1, .10, .28, .26, .20, "x", (-.31, 0), k.P)
    # The oven in its own low bay
    k.stone_base(.27, .32, .22, cx=.62, cz=-.06, col=PALE)
    k.lathe("plaster", (.62, .20, -.06), [(.275, 0), (.275, .08), (.24, .20), (.16, .29), (.06, .33), (.001, .335)], CLAY, 18)
    s = Side("f", .2, .19, .62, 0)
    k.box_on(s, "light", (0, .305, .034), (.13, .10, .01), GLOW)
    for g in np.linspace(0, np.pi, 7):
        k.rock(s(np.cos(g) * .092, .29 + np.sin(g) * .088, .03), (.046, .046, .08), (.30, .20, .15))
    k.box_on(s, "stone", (0, .235, .07), (.28, .035, .10), (.30, .28, .24))
    k.chimney(.62, -.24, .40, 1.72, .20, .18)
    k.canopy(-.30, .30, .16, .42, Side("f", .3, -.10, .62, 0), "clay", y=.84, posts=True)
    k.table(-.30, .36, .34, .11, .16)
    for i in range(7):
        k.rock((-.43 + i * .043, .185, .36 + .02 * (-1) ** i), (.052, .034, .040), (.40, .22, .08), "plaster", 9)
    k.logs(.90, .28, 3, .026, .22, "z"), k.sack(.06, .40, .10), k.sack(.17, .42, .085), k.barrel(-.90, .38, .17, .055)
    k.ivy(l, -.22, 0, .8, .08, 130)
    return k


def stone_house():
    """The hero's house 2 by 2: stone ground floor, timbered upper floor, cross gable over the door."""
    k = Kit("stone_house")
    k.stone_base(.80, .72, .46, cz=-.10, big=False)
    k.stone_base(.82, .74, .09, cz=-.10)
    k.walls(.84, .76, .46, .80, LIME, cz=-.10)
    f, b, r, l = (Side(x, .80, .72, 0, -.10) for x in "fbrl")
    F, K, R, L = (Side(x, .84, .76, 0, -.10) for x in "fbrl")
    for s in (F, K, R, L):
        k.frame(s, .48, .82, np.linspace(-s.half, s.half, 7), braces=[((-s.half + .02, .51), (-s.half + .26, .78)), ((s.half - .02, .51), (s.half - .26, .78))], w=.040)
        for u in np.linspace(-s.half + .03, s.half - .03, 9):
            k.box_on(s, "timber", (u, .455, -.005), (.040, .040, .05), OAK)
    for u in (-.55, .56):
        k.window(f, u, .27, .16, .18, shutters=MADDER, flowers=True)
        k.window(F, u, .65, .17, .16)
    for s, S in ((r, R), (l, L)):
        for u in (-.40, .0, .40):
            k.window(S, u, .65, .15, .16)
        k.window(s, -.25, .27, .14, .17, shutters=MADDER), k.window(s, .28, .27, .14, .17, shutters=MADDER)
    k.roof(.97, .93, .74, 1.66, "clay", axis="x", at=(0, -.06), wall=.10, flare=.22, sag=.060, body=.765, mid=.04)
    P = k.P
    k.dormer(-1, .58, .24, .28, .21, "x", (0, -.06), P), k.dormer(-1, -.58, .24, .28, .21, "x", (0, -.06), P)
    # Projecting porch wing with its own gable
    k.stone_base(.27, .16, .50, cz=.72, big=False)
    k.walls(.29, .18, .50, .92, OCHRE, cz=.71)
    w = Side("f", .27, .16, 0, .72)
    W = Side("f", .29, .18, 0, .71)
    k.frame(W, .52, .94, (-.29, 0, .29), braces=[((-.27, .56), (-.03, .72)), ((.27, .56), (.03, .72))])
    k.window(W, .0, .77, .20, .18), k.joists(w, .505, .03, 5)
    k.door(w, 0, .06, .24, .36, stone=True)
    k.lamp(w, -.20, .44, .08), k.lamp(w, .20, .44, .08)
    k.roof(.42, .37, .86, 1.44, "clay", at=(0, .56), wall=.09, flare=.18, sag=.02, ends=(1, 0), window=False, body=.29)
    k.chimney(-.62, -.32, .9, 1.78, .19, .17), k.chimney(.66, -.40, .9, 1.70, .15, .15)
    k.ivy(f, .75, 0, .80, .10, 220), k.ivy(l, -.50, 0, .90, .16, 240)
    k.barrel(-.86, .80, .19, .062), k.barrel(-.74, .87, .15, .052, open_=True), k.crate(.84, .84, .15, 0, .3), k.logs(-.90, .10, 4, .030, .34)
    k.box("timber", (.52, .12, .80), (.32, .022, .09), PINE), k.box("timber", (.40, .055, .80), (.03, .11, .08), OAK), k.box("timber", (.64, .055, .80), (.03, .11, .08), OAK)
    return k


def town_hall():
    """Settlement centre 2 by 2: tall slate roof, corner turret, clan banners."""
    k = Kit("town_hall")
    k.stone_base(.84, .78, .50, cz=-.10, big=False)
    k.stone_base(.86, .80, .10, cz=-.10)
    k.walls(.88, .82, .50, .84, LIME, cz=-.10)
    f, b, r, l = (Side(x, .84, .78, 0, -.10) for x in "fbrl")
    F, K, R, L = (Side(x, .88, .82, 0, -.10) for x in "fbrl")
    for s in (F, K, R, L):
        k.frame(s, .52, .86, np.linspace(-s.half, s.half, 9), rail=.60, w=.036)
        for u in np.linspace(-s.half + .03, s.half - .03, 11):
            k.box_on(s, "timber", (u, .495, -.005), (.040, .044, .06), OAK)
    for s, S in ((f, F), (r, R), (l, L)):
        for u in (-.55, .55) if s is f else (-.45, 0, .45):
            k.window(s, u, .29, .13, .23, wood=OAK), k.window(S, u, .73, .16, .17)
    # Great door under a gabled porch
    k.door(f, 0, .10, .30, .38, stone=True, paint=OAK)
    k.window(F, 0, .73, .22, .17)
    for x in (-.24, .24):
        k.rock((x, .03, .90), (.13, .09, .13), PALE), k.beam((x, .05, .90), (x, .60, .90), .060, .060, OAK)
        k.beam((x, .44, .90), (x * .45, .60, .90), .034, .034, OAK), k.lantern((x, .47, .955), .036)
    k.roof(.24, .34, .57, .92, "slate", at=(0, .80), wall=.045, flare=.10, sag=.01, ends=(1, 0), window=False, gable=OAK, gable_mat="timber")
    for i in range(3):
        k.box("stone", (0, .018 + i * .034, .93 - i * .06), (.62 - i * .08, .036, .20 - i * .02), (.31, .29, .25))
    k.roof(.97, .95, .78, 1.58, "slate", axis="x", at=(0, -.06), wall=.08, flare=.24, sag=.050, moss=.15, body=.825, mid=.04)
    P = k.P
    for x in (.50, -.50):
        k.dormer(-1, x, .22, .30, .22, "x", (0, -.06), P, "slate")
    # Bell turret on the ridge
    for x in (-.11, .11):
        for z in (-.11, .11):
            k.beam((x, 1.40, -.06 + z), (x, 1.63, -.06 + z), .036, .036, DARK)
    k.box("timber", (0, 1.44, -.06), (.28, .16, .28), OAK), k.box("timber", (0, 1.53, -.06), (.31, .025, .31), PINE)
    k.lathe("metal", (0, 1.545, -.06), [(.050, 0), (.040, .02), (.030, .06), (.001, .075)], (.24, .15, .04), 12)
    spire(k, (0, 1.61, -.06), .20, .20, "slate")
    k.pole((0, 1.78, -.06), (0, 1.90, -.06), .008, .005, (.30, .20, .06), "metal"), k.rock((0, 1.80, -.06), (.035,) * 3, (.42, .28, .07), "metal")
    k.chimney(-.66, -.42, .9, 1.62, .17, .17)
    k.banner(F, -.31, .80, .15, .42, .045), k.banner(F, .31, .80, .15, .42, .045)
    for x in (-.74, .74):
        k.rock((x, .03, .98), (.12, .08, .12), PALE), k.pole((x, 0, .98), (x, 1.36, .98), .018, .013, OAK), k.rock((x, 1.38, .98), (.04, .05, .04), (.42, .28, .07), "metal")
        k.banner(Side("f", .5, .98), x, 1.30, .20, .66, .022)
    k.banner(R, -.22, .80, .13, .34, .045), k.banner(L, .22, .80, .13, .34, .045)
    k.ivy(f, .78, 0, .72, .07, 150), k.ivy(r, .62, 0, .8, .12, 200)
    k.barrel(-.80, .82, .18, .060), k.crate(.74, .84, .14, 0, .25)
    return k


def spire(k, at, half, h, skin, n=5, flare=.35):
    """Square pyramid of overlapping slabs."""
    for i in range(n):
        a, b = i / n, min((i + 1.35) / n, 1)
        w = lambda t: half * (1 - t) ** (1 + flare) + .004
        y = lambda t: at[1] + h * t
        for face in "fblr":
            s = Side(face, 0, 0, at[0], at[2])
            m = max(2, int(round(w(a) * 2 / .07)))
            for j in range(m):
                u0, u1 = -1 + 2 * j / m, -1 + 2 * (j + .96) / m
                k.solid("stone" if skin != "shake" else "timber", [s(u * w(t), y(t) + o, w(t) + e) for t, e in ((a, .014), (b, .0)) for u in (u0, u1) for o in (0, .012)], ROOFS[skin][k.rng.integers(4)], .2)
    k.solid("timber", [(at[0] + x * half * .9, at[1] - .012, at[2] + z * half * .9) for x in (-1, 1) for z in (-1, 1)] + [(at[0], at[1] + h * .8, at[2])], DARK)


def watchtower():
    k = Kit("watchtower")
    k.stone_base(.36, .36, .22)
    for x in (-1, 1):
        for z in (-1, 1):
            k.beam((x * .33, .10, z * .33), (x * .27, 1.02, z * .27), .062, .062, OAK)
            k.beam((x * .36, 1.0, z * .36), (x * .36, 1.44, z * .36), .042, .042, OAK)
    for face in "fblr":
        s = Side(face, .3, .30)
        k.beam(s(-.32, .26, .03), s(.28, .92, -.01), .036, .030, DARK, up=s.out), k.beam(s(.32, .26, .02), s(-.28, .92, -.02), .036, .030, DARK, up=s.out)
        k.beam(s(-.31, .60, .01), s(.31, .60, .01), .040, .034, OAK, up=s.out)
        for u in (-.26, .26):
            k.beam(s(u, .80, -.01), s(u, .98, .13), .034, .036, OAK)
        p = Side(face, .42, .42)
        k.beam(p(-.44, 1.01, 0), p(.44, 1.01, 0), .050, .055, OAK)
        for i in range(8):
            h = .20 + k.rng.uniform(-.012, .012)
            k.box_on(p, "timber", (-.37 + i * .106, 1.03 + h / 2, .004), (.098, h, .022), PINE, amount=.25)
        k.beam(p(-.43, 1.255, .004), p(.43, 1.255, .004), .040, .032, OAK)
    for i in range(8):
        k.box("timber", (-.37 + i * .106, 1.02, 0), (.10, .026, .84), GREY, amount=.2)
    hip(k, .465, .465, 1.40, 1.72, "slate")
    k.pole((0, 1.70, 0), (0, 1.88, 0), .013, .006, (.30, .20, .06), "metal")
    s = Side("f", .42, .42)
    k.banner(s, .20, 1.24, .15, .40, .030), k.banner(Side("r", .42, .42), -.18, 1.24, .15, .40, .030)
    for u in (-.20, -.06):
        k.beam((u, 0, .46), (u, 1.06, .435), .020, .022, GREY)
    for i in range(10):
        k.beam((-.20, .09 + i * .10, .458 - i * .0022), (-.06, .09 + i * .10, .458 - i * .0022), .014, .014, GREY)
    k.lantern((.30, 1.30, .30)), k.barrel(.38, .42, .13, .045), k.sack(-.40, .30, .08)
    return k


def hip(k, a, b, eave, ridge, skin):
    """Tiled pyramid roof made of the same tiles as the gables."""
    keep = k.turn
    for i in range(4):
        q = i * np.pi / 2
        k.turn = V((np.cos(q), 0, np.sin(q)), (0, 1, 0), (-np.sin(q), 0, np.cos(q)))
        half = a if i % 2 == 0 else b
        rise = ridge - eave

        def P(side, x, t, up=0):
            x, t = np.asarray(x, float), np.asarray(t, float)
            c = np.clip(1 - t, 0, 1.03)
            slope = np.arctan2(rise, half)
            return np.stack(np.broadcast_arrays(half * c + np.sin(slope) * up, eave + rise * np.clip(t, 0, 1) ** 1.25 + np.cos(slope) * up, x * half), -1)
        k.tiles(P, 1, half, float(np.hypot(half, rise)), ROOFS[skin], (.066, .055), skin, .15)
        p = k.parts[-1]
        # Tiles beyond the hip lines are cut to them.
        local = p["pos"] @ k.turn
        lim = np.maximum(local[..., 0], .0) + .004
        gone = (np.abs(local[..., 2]) > lim).all(1)
        local[..., 2] = np.clip(local[..., 2], -lim, lim)
        p["pos"] = local @ k.turn.T
        for key in ("pos", "nrm", "uv", "col"):
            p[key] = p[key][~gone]
        t = np.linspace(0, 1, 7)
        k.grid("timber", np.array([[P(1, x * (1 - q_), q_, -.030) for x in (-1, 0, 1)] for q_ in t]), np.array(DARK) * .8)
        k.grid("timber", np.array([[P(1, -x * (1 - q_), q_, -.004) for x in (-1, 0, 1)] for q_ in t]), np.array(DARK) * .8, keep=True)
        for j in range(7):
            e0, e1 = (np.array([half * (1 - t_), eave + rise * t_ ** 1.25 + .012, half * (1 - t_)]) for t_ in (j / 7 - .01, (j + 1.12) / 7))
            k.beam(e0, e1, .040, .026, ROOFS[skin][j % 4], "stone")
        for u in np.linspace(-.8, .8, 6):
            k.beam(P(1, u, .01, -.040), P(1, u * .8, .18, -.040), .024, .026, OAK)
    k.turn = keep


def warehouse():
    """Barn 2 by 2: great doors, hoist beam, half-hipped straw roof."""
    k = Kit("warehouse")
    k.stone_base(.82, .82, .22, cz=-.06)
    k.box("timber", (0, .53, -.06), (1.60, .62, 1.60), OAK, vary=False)
    sides = [Side(x, .80, .80, 0, -.06) for x in "fbrl"]
    for s in sides:
        n = 17
        for i in range(n):
            u = -s.half + (i + .5) * 2 * s.half / n
            if s is sides[0] and abs(u) < .30:
                continue
            k.box_on(s, "timber", (u, .53, .008), (2 * s.half / n * .94, .60 + k.rng.uniform(-.01, .01), .022), GREY if s is not sides[0] else PINE, amount=.28)
        for v in (.25, .56, .81):
            k.beam(s(-s.half - .02, v, .026), s(s.half + .02, v, .026), .040, .026, DARK, up=s.out)
        for u in (-s.half, s.half):
            k.beam(s(u, .20, .02), s(u, .84, .02), .055, .05, DARK, up=s.out)
    f = sides[0]
    for i in range(6):
        k.box_on(f, "timber", (-.24 + i * .096, .36, .020), (.090, .68, .026), MADDER, amount=.18)
    for d in (-1, 1):
        k.beam(f(d * .27, .06, .040), f(d * .02, .34, .040), .032, .018, OAK, up=f.out), k.beam(f(d * .27, .66, .040), f(d * .02, .38, .040), .032, .018, OAK, up=f.out)
        k.beam(f(d * .30, .0, .03), f(d * .30, .76, .03), .050, .06, DARK, up=f.out)
        for v in (.10, .36, .64):
            k.box_on(f, "metal", (d * .20, v, .050), (.15, .022, .010), IRON)
    k.beam(f(-.36, .75, .035), f(.36, .75, .035), .060, .07, DARK, up=f.out)
    k.window(sides[2], -.35, .44, .15, .15), k.window(sides[2], .35, .44, .15, .15), k.window(sides[3], 0, .44, .15, .15)
    k.roof(.96, .97, .74, 1.74, "thatch", at=(0, -.02), wall=.14, flare=.16, sag=.070, gable=OAK, gable_mat="timber", window=False, moss=.35, body=.80)
    # Loft hatch and hoist
    s = Side("f", .5, .80, 0, 0)
    k.box_on(s, "timber", (0, 1.04, .036), (.22, .24, .02), PINE), k.box_on(s, "stone", (0, 1.04, .046), (.17, .19, .006), (.02, .017, .015))
    k.beam((0, 1.24, .74), (0, 1.24, 1.0), .040, .045, OAK), k.pole((0, 1.22, .96), (0, .86, .96), .006, .006, HAY), k.sack(0, .96, .085, .76)
    k.barrel(-.60, .88, .20, .066), k.barrel(-.45, .90, .20, .066), k.barrel(-.525, .885, .18, .06, .20)
    k.crate(.52, .88, .16, 0, .1), k.crate(.70, .87, .15, 0, -.15), k.crate(.60, .875, .13, .15, .3), k.sack(.88, .84, .11), k.sack(.40, .93, .095)
    k.wheel((-.86, .17, .82), .14, (-.3, .25, 1))
    return k


def tavern():
    """Inn 2 by 2: overhanging floors, balcony, sign, tables in front."""
    k = Kit("tavern")
    k.stone_base(.78, .66, .12, cz=-.18)
    k.walls(.76, .64, .12, .52, OCHRE, cz=-.18)
    k.walls(.83, .71, .52, .84, LIME, cz=-.18)
    f, b, r, l = (Side(x, .76, .64, 0, -.18) for x in "fbrl")
    F, K, R, L = (Side(x, .83, .71, 0, -.18) for x in "fbrl")
    for s in (f, b, r, l):
        k.frame(s, .12, .52, np.linspace(-s.half, s.half, 5), rail=.32 if s in (b, l) else None)
        k.joists(s, .515, .08, 9)
    for s in (F, K, R, L):
        k.frame(s, .54, .86, np.linspace(-s.half, s.half, 7), braces=[((-s.half + .02, .57), (-s.half + .24, .82)), ((s.half - .02, .57), (s.half - .24, .82))])
    k.door(f, -.10, .12, .23, .34, stone=True)
    for u in (-.55, .28, .57):
        k.window(f, u, .33, .19, .19, shutters=TEAL if u != .28 else None)
    for u in (-.42, 0, .42):
        k.window(F, u, .70, .17, .17, flowers=True), k.window(R, u, .70, .16, .17), k.window(L, u, .70, .16, .17)
    k.window(r, -.2, .33, .17, .18, shutters=TEAL), k.window(r, .25, .33, .17, .18, shutters=TEAL)
    k.roof(.97, .88, .78, 1.68, "clay", axis="x", at=(0, -.13), wall=.10, flare=.24, sag=.065, body=.715, mid=.05)
    P = k.P
    for x in (.62, 0, -.62):
        k.dormer(-1, x, .22, .29, .22, "x", (0, -.13), P)
    k.chimney(-.55, -.45, .9, 1.80, .21, .18), k.chimney(.70, -.40, .9, 1.70, .15, .15)
    # Sign
    k.beam(f(-.30, .49, .0), f(-.30, .49, .30), .022, .026, DARK)
    k.box("timber", (-.30, .39, .70), (.016, .13, .17), RUST), k.box("plaster", (-.30, .39, .70), (.022, .07, .06), (.55, .36, .08))
    for z in (.64, .76):
        k.beam((-.30, .48, z), (-.30, .45, z), .006, .006, IRON, "metal")
    k.lamp(f, .09, .47, .09), k.lamp(f, -.72, .47, .09), k.lamp(f, .74, .47, .09)
    for x in (-.52, .52):
        k.table(x, .78, .34, .13, .16)
        for z in (.66, .90):
            k.box("timber", (x, .085, z), (.32, .018, .055), OAK)
            for d in (-.12, .12):
                k.box("timber", (x + d, .04, z), (.022, .08, .05), OAK)
        for i in range(3):
            k.lathe("timber", (x - .10 + i * .10, .17, .77 + .03 * (-1) ** i), [(.017, 0), (.019, .042), (.013, .042), (.001, .036)], PINE, 8)
    k.barrel(.86, .52, .20, .066), k.barrel(.88, .38, .20, .066), k.barrel(.87, .45, .18, .06, .20), k.barrel(-.88, .55, .18, .06, open_=True), k.crate(-.88, .74, .14, 0, .2)
    k.ivy(f, -.72, 0, .86, .05, 120), k.ivy(r, .55, 0, .95, .12, 240)
    return k


def temple():
    """Church 2 by 2: buttressed nave with a bell tower beside the door."""
    k = Kit("temple")
    pale = (.43, .38, .29)
    k.stone_base(.70, .84, .80, cx=.16, cz=-.08, col=pale, big=False)
    k.stone_base(.73, .87, .10, cx=.16, cz=-.08)
    f, b, r, l = (Side(x, .70, .84, .16, -.08) for x in "fbrl")
    for s in (r, l):
        for u in (-.72, -.26, .22, .70):
            k.solid("masonry", [s(u + i * .05, y, d) for y, d in ((0, .12), (.44, .10), (.66, .0), (0, 0)) for i in (-1, 1)], pale, vary=False)
            k.box_on(s, "stone", (u, .46, .055), (.125, .035, .11), (.34, .30, .23))
        for u in (-.49, -.02, .46):
            tall_window(k, s, u, .24, .13, .30)
    k.roof(.93, .82, .74, 1.62, "slate", at=(.16, -.06), wall=.05, flare=.18, sag=.040, gable=pale, gable_mat="masonry", window=False, ends=(0, 0), body=.70)
    g = Side("f", .5, .824, .16, 0)
    k.box_on(g, "light", (.10, .98, .012), (.21, .21, .012), GLOW)
    for i in range(12):
        q = i * np.pi / 6
        k.box_on(g, "stone", (.10 + np.cos(q) * .125, .98 + np.sin(q) * .125, .018), (.062, .062, .05), (.34, .30, .23))
        if i < 6:
            k.beam(g(.10 + np.cos(q) * .11, .98 + np.sin(q) * .11, .022), g(.10 - np.cos(q) * .11, .98 - np.sin(q) * .11, .022), .010, .012, DARK, up=g.out)
    k.door(f, .16, .08, .26, .40, stone=True, paint=MADDER)
    for i in range(3):
        k.box("stone", (.32, .015 + i * .028, .90 - i * .045), (.50 - i * .07, .030, .16), (.34, .30, .23))
    tall_window(k, f, .50, .26, .12, .28)
    # Tower
    cx, cz = -.62, .48
    k.solid("masonry", [(cx + i * w, y, cz + j * w) for y, w in ((0, .27), (1.18, .235)) for i in (-1, 1) for j in (-1, 1)], pale, vary=False)
    k.stone_base(.285, .285, .12, cx=cx, cz=cz)
    for y in (.52, .86, 1.17):
        k.box("stone", (cx, y, cz), (.56 - y * .045, .032, .56 - y * .045), (.34, .30, .23))
    for face in "flr":
        s = Side(face, .245, .245, cx, cz)
        tall_window(k, s, 0, .60, .09, .16) if face != "r" else None
        k.box_on(s, "stone", (0, 1.00, .0), (.15, .20, .024), (.015, .013, .012))
        for i in range(4):
            k.box_on(s, "timber", (0, .93 + i * .046, .014), (.15, .012, .026), GREY)
        for i in (-1, 1):
            k.box_on(s, "stone", (i * .095, 1.0, .008), (.040, .22, .036), (.34, .30, .23))
    spire(k, (cx, 1.19, cz), .30, .52, "slate", 8, .10)
    k.beam((cx, 1.70, cz), (cx, 1.88, cz), .018, .018, (.42, .28, .07), "metal"), k.beam((cx - .05, 1.82, cz), (cx + .05, 1.82, cz), .018, .018, (.42, .28, .07), "metal")
    k.ivy(Side("l", .27, .27, cx, cz), .05, 0, .9, .12, 240), k.ivy(r, .60, 0, .8, .12, 200)
    for x in (.02, .62):
        k.box("stone", (x, .09, .90), (.07, .18, .07), (.34, .30, .23)), k.lantern((x, .22, .90), .036)
    return k


def tall_window(k, s, u, y, w, h):
    k.box_on(s, "light", (u, y + h / 2, .004), (w, h, .012), GLOW)
    for x in (-1, 1):
        k.box_on(s, "stone", (u + x * (w / 2 + .016), y + h / 2, .008), (.034, h + .01, .040), (.34, .30, .23))
        k.beam(s(u + x * (w / 2 + .024), y + h, .008), s(u, y + h + w * .55, .008), .034, .040, (.34, .30, .23), "stone", up=s.out)
    k.solid("light", [s(u - w / 2, y + h, d) for d in (0, .008)] + [s(u + w / 2, y + h, d) for d in (0, .008)] + [s(u, y + h + w * .5, d) for d in (0, .008)], GLOW)
    k.box_on(s, "stone", (u, y - .012, .014), (w + .08, .028, .056), (.34, .30, .23))
    k.box_on(s, "timber", (u, y + h / 2 + .01, .014), (.010, h, .012), DARK)
    for i in (1, 2):
        k.box_on(s, "timber", (u, y + h * i / 3, .014), (w, .010, .012), DARK)


def tent():
    """First shelter: a straw lean-to on crossed poles, a hide for a door."""
    k = Kit("tent")
    k.roof(.46, .52, .04, 1.66, "thatch", wall=.10, flare=.10, sag=.05, attic=False, tails=False, moss=.45, wood=OAK)
    k.solid("timber", [(x, y, z) for x, y in ((-.38, 0), (.38, 0), (0, 1.36)) for z in (-.36, -.33)], DARK)
    for z in (-.40, .44):
        for x in (-1, 1):
            k.pole((x * .46, 0, z), (-x * .075, 1.76, z), .026, .018, PINE, n=6)
    k.beam((-.24, .74, .44), (.24, .74, .44), .026, .028, OAK)
    for x in (-1, 1):
        n = np.linspace(0, 1, 7)
        rows = [[(x * (.24 + .13 * (1 - q) + (.05 + .06 * (1 - q)) * c - .13), .02 + .72 * q, .415 + .014 * np.sin(c * 6 + q * 3)) for c in (-1, -.4, .3, 1)] for q in n]
        k.grid("cloth", np.array(rows), (.36, .25, .145), both=True)
    for i in range(30):
        a = V(k.rng.uniform(-.25, .25), .012, k.rng.uniform(-.25, .46))
        g = k.rng.uniform(0, 3)
        k.beam(a, a + V(np.cos(g) * .16, .004, np.sin(g) * .08), .03, .014, HAY, "thatch")
    for x, z in ((.44, .40), (-.45, .36), (.47, .05), (-.47, -.10), (.45, -.30), (-.45, -.34)):
        k.rock((x, .02, z), (.10, .08, .10))
    k.sack(-.16, .20, .08), k.bucket(.33, .47, .07), k.lantern((0, .66, .45), .030)
    return k


def well():
    k = Kit("well")
    for row in range(4):
        for i in range(11):
            g = (i + .5 * (row % 2)) * 2 * np.pi / 11
            c = V(np.sin(g) * .27, .045 + row * .082, np.cos(g) * .27)
            q = np.array([(x, y, z) for x in (-.074, .074) for y in (-.040, .040) for z in (-.045, .045)]) * k.rng.uniform(.90, 1.04, (8, 1))
            k.solid("stone", spin(q, g) + c, PALE if row < 3 else (.42, .39, .33), .25)
    k.lathe("stone", (0, .26, 0), [(.235, 0), (.001, .001)], (.030, .050, .060), 16)
    for x in (-.33, .33):
        k.beam((x, 0, 0), (x, .96, 0), .050, .050, OAK)
        for z in (-1, 1):
            k.beam((x, .72, 0), (x, .90, z * .17), .026, .030, OAK)
        k.beam((x, 0, -.10), (x, .30, 0), .034, .034, OAK), k.beam((x, 0, .10), (x, .30, 0), .034, .034, OAK)
    k.pole((-.38, .66, 0), (.40, .66, 0), .030, .030, PINE, n=8), k.beam((.42, .66, 0), (.42, .54, .06), .018, .018, OAK)
    k.pole((-.02, .65, .03), (-.02, .46, .03), .007, .007, HAY)
    for i in range(6):
        k.pole((-.08 + i * .022, .66, 0), (-.062 + i * .022, .66, 0), .036, .036, HAY)
    k.bucket(-.02, .03, .085, .37)
    k.roof(.47, .36, .88, 1.26, "shake", axis="x", wall=.12, flare=.12, sag=.02, attic=False, moss=.4)
    k.bucket(.26, .33), k.rock((-.36, .02, .30), (.12, .08, .10))
    for i in range(12):
        g = k.rng.uniform(0, 6.3)
        k.rock((np.sin(g) * .36, .005, np.cos(g) * .35), (.07, .022, .06), ROCK, n=6)
    return k


def coop():
    """Pen 2 by 2: rough fence, thatched coop on legs, trough and straw."""
    k = Kit("coop")
    a = .90
    k.fence((-a, 0, -a), (a, 0, -a), .26), k.fence((-a, 0, -a), (-a, 0, a), .26), k.fence((a, 0, -a), (a, 0, a), .26)
    k.fence((-a, 0, a), (-.22, 0, a), .26), k.fence((.22, 0, a), (a, 0, a), .26)
    for i in range(3):
        k.beam((-.20, .07 + i * .08, a), (.20, .07 + i * .08, a), .016, .030, PINE)
    k.beam((-.18, .06, a + .01), (.18, .25, a + .01), .014, .026, PINE)
    cx, cz = .34, -.36
    for x in (-.30, .30):
        for z in (-.24, .24):
            k.rock((cx + x, .02, cz + z), (.09, .06, .09)), k.beam((cx + x, .02, cz + z), (cx + x, .58, cz + z), .045, .045, OAK)
    k.box("timber", (cx, .38, cz), (.58, .38, .46), OAK, vary=False)
    for face, h in zip("fblr", (.30, .30, .24, .24)):
        s = Side(face, .30, .24, cx, cz)
        for i in range(7):
            k.box_on(s, "timber", (-s.half + (i + .5) * s.half * 2 / 7, .385, .004), (s.half * 2 / 7 * .94, .38, .02), GREY, amount=.28)
    s = Side("f", .30, .24, cx, cz)
    k.box_on(s, "stone", (0, .32, .016), (.15, .19, .006), (.012, .010, .009))
    for x in (-1, 1):
        k.box_on(s, "timber", (x * .09, .33, .020), (.026, .24, .03), DARK)
    k.box_on(s, "timber", (0, .435, .020), (.22, .028, .03), DARK)
    k.box("timber", (cx, .11, cz + .40), (.16, .016, .36), PINE, tilt=.60)
    for i in range(5):
        k.box("timber", (cx, .035 + i * .040, cz + .50 - i * .058), (.15, .014, .016), OAK)
    k.roof(.44, .38, .54, 1.02, "thatch", axis="x", at=(cx, cz), wall=.12, flare=.14, sag=.03, window=False, gable=OAK, gable_mat="timber", body=.235)
    k.box("timber", (-.45, .07, -.30), (.42, .09, .15), OAK), k.box("cloth", (-.45, .112, -.30), (.38, .02, .11), HAY)
    k.lathe("thatch", (-.55, 0, .40), [(.24, 0), (.22, .10), (.15, .20), (.05, .26), (.001, .27)], HAY, 14)
    k.bucket(-.20, .52), k.sack(.72, .10, .11)
    for i in range(46):
        x, z, g = k.rng.uniform(-.8, .8), k.rng.uniform(-.75, .8), k.rng.uniform(0, 3)
        d = V(np.cos(g), 0, np.sin(g)) * k.rng.uniform(.03, .08)
        k.beam((x, .006, z), V(x, .008, z) + d, .018, .008, HAY, "thatch")
    return k


def palisade():
    k = Kit("palisade")
    n = 7
    for i in range(n):
        x = -.5 + (i + .5) / n
        r = .073 + k.rng.uniform(-.003, .003)
        h = 1.60 + k.rng.uniform(-.06, .06)
        z = k.rng.uniform(-.010, .010)
        g = np.linspace(0, 2 * np.pi, 11)
        bark = k.tint([(.135, .090, .055), (.160, .115, .075), (.115, .080, .052)][i % 3], .15)
        rows = [(r * 1.03, 0), (r, .4), (r * 1.01, .9), (r * .98, h), (r * .55, h + .13), (.004, h + (.225 if i != 3 else 1.83 - h))]
        P = np.array([[(x + np.sin(a) * q * (1 + .05 * np.sin(a * 3 + i)), y, z + np.cos(a) * q * (1 + .05 * np.cos(a * 2 + i))) for a in g] for q, y in rows])
        C = np.repeat(np.array([bark * .8, bark, bark * 1.05, bark, (.30, .205, .115), (.36, .25, .145)])[:, None], 11, 1)
        k.grid("timber", P, C)
    for y in (.42, 1.22):
        k.beam((-.505, y, -.088), (.505, y + .01, -.088), .045, .070, OAK)
        for i in range(n):
            x = -.5 + (i + .5) / n
            k.beam((x - .030, y - .042, -.112), (x + .030, y + .048, -.112), .012, .010, HAY, "cloth", up=(0, 0, 1))
    k.beam((-.505, 1.05, .080), (.505, 1.04, .080), .030, .055, OAK)
    for i in range(6):
        k.rock((-.42 + i * .17, .02, .092 * (-1) ** i), (.12, .08, .05))
    return k


def stone_wall():
    k = Kit("stone_wall")
    k.box("masonry", (0, .72, 0), (1.0, 1.44, .25), PALE, vary=False)
    k.box("masonry", (0, .09, 0), (1.0, .18, .32), PALE, vary=False)
    k.box("stone", (0, 1.455, 0), (1.0, .055, .34), (.34, .30, .23))
    for i in range(9):
        for d in (-1, 1):
            k.box("stone", (-.445 + i * .111, 1.40, d * .135), (.055, .06, .05), (.31, .29, .25))
    for x in (-.27, .27):
        k.box("masonry", (x, 1.60, .0), (.30, .26, .26), PALE, vary=False)
        k.box("stone", (x, 1.752, 0), (.335, .05, .31), (.35, .33, .285)), k.box("stone", (x, 1.788, 0), (.24, .024, .20), (.35, .33, .285))
    for _ in range(13):
        x, y, d = k.rng.uniform(-.40, .40), k.rng.uniform(.22, 1.30), k.rng.choice((-1, 1))
        k.box("stone", (x, y, d * .122), (k.rng.uniform(.10, .17), k.rng.uniform(.055, .085), .030), (.31, .29, .25), amount=.2)
    for i in range(7):
        k.rock((-.43 + i * .14, .03, .15 * (-1) ** i), (.14, .11, .05), (.28, .26, .225))
    return k


def gatehouse(name, half, depth, post):
    k = Kit(name)
    for x in (-1, 1):
        c = x * (half - post / 2)
        k.box("masonry", (c, .72, 0), (post, 1.44, depth * 2 * .82), PALE, vary=False)
        k.box("masonry", (c, .10, 0), (post, .20, depth * 2), PALE, vary=False)
        k.box("stone", (c, 1.45, 0), (post, .05, depth * 2), (.34, .30, .23))
        for z in (-1, 1):
            y = .20
            while y < 1.38:
                h = k.rng.uniform(.07, .10)
                k.box("stone", (c - x * (post / 2 - .035), y + h / 2, z * (depth * .82 - .02)), (.075, h * .94, .06), (.32, .30, .26), amount=.2)
                y += h
        k.lantern((c, 1.06, depth * .82 + .045), .032), k.box("metal", (c, 1.12, depth * .82 + .02), (.012, .012, .06), IRON)
    k.beam((-half, 1.42, 0), (half, 1.42, 0), depth * 1.15, .085, OAK)
    n = max(4, int(half * 2 / .16))
    for i in range(n):
        k.box("timber", (-half + (i + .5) * 2 * half / n, 1.375, 0), (.035, .035, depth * 1.9), DARK)
    k.roof(half, depth + .16 if half > 1 else depth + .14, 1.47, 1.80, "shake" if half < 1 else "slate", axis="x", wall=.03, flare=.12, sag=.02 if half > 1 else .008, prow=.0, window=False, gable=OAK, gable_mat="timber", ends=(0, 0), tile=(.066, .05))
    return k.finish()


def leaf(name, w, x):
    """Door wing, hinge at the origin. x is the direction it extends."""
    k = Kit(name + str(x))
    h = 1.34
    n = max(3, int(round(w / .115)))
    for i in range(n):
        k.box("timber", (x * (.004 + (i + .5) * w / n), .03 + h / 2, 0), (w / n * .95, h + k.rng.uniform(-.012, 0), .045), PINE, amount=.22)
    for y in (.20, .70, 1.22):
        k.box("timber", (x * w / 2, y, .032), (w * .96, .075, .026), OAK)
        k.box("metal", (x * w * .42, y, .050), (w * .82, .026, .010), IRON)
        for i in range(max(2, int(w / .13))):
            k.box("metal", (x * (.06 + i * .13), y, .057), (.020, .020, .010), (.09, .09, .095))
    k.beam((x * .04, .24, .034), (x * (w - .05), .66, .034), .055, .024, OAK, up=(0, 0, 1)), k.beam((x * .04, .74, .034), (x * (w - .05), 1.18, .034), .055, .024, OAK, up=(0, 0, 1))
    k.box("metal", (x * (w - .06), .78, .060), (.03, .07, .02), (.10, .10, .105))
    return k.finish()


def gates(name):
    """The clip of the previous gate is kept, so timing and hinges do not change."""
    wide = name == "gate_wide"
    hinge = 1.11 if wide else .312
    w = 1.105 if wide else .310
    j, blob = glb.read(os.path.join(B.OUT, name + ".glb"))
    clips = [(a["name"], B.fetch(j, blob, a["samplers"][0]["input"])[:, 0],
              [(c["target"]["node"], c["target"]["path"], B.fetch(j, blob, a["samplers"][c["sampler"]]["output"])) for c in a["channels"]]) for a in j["animations"]]
    body = gatehouse(name, 1.49 if wide else .50, .20 if wide else .17, .33 if wide else .165)
    write(name, [("Body", (0, 0, 0), body), ("LeafL", (-hinge, 0, .075), leaf(name, w, 1)), ("LeafR", (hinge, 0, .075), leaf(name, w, -1))], clips)


def torch():
    """Iron fire basket. The flame and its clip stay from the previous model."""
    k = Kit("torch")
    for i in range(3):
        g = i * 2.094 + .5
        a, b = V(np.sin(g) * .15, 0, np.cos(g) * .15), V(-np.sin(g) * .03, .80, -np.cos(g) * .03)
        k.pole(a, b, .015, .012, OAK, n=6), k.rock(a + V(0, .01, 0), (.06, .04, .06))
    k.pole((0, .50, 0), (0, .545, 0), .035, .035, HAY, "cloth", 8)
    for y, r in ((.79, .055), (.85, .075), (.90, .090)):
        k.lathe("metal", (0, y, 0), [(r * .92, -.006), (r * 1.04, -.004), (r * 1.04, .004), (r * .92, .006)], IRON, 12)
    for i in range(8):
        g = i * np.pi / 4
        k.beam((np.sin(g) * .045, .78, np.cos(g) * .045), (np.sin(g) * .095, .925, np.cos(g) * .095), .009, .009, IRON, "metal")
    for i in range(5):
        g = i * 1.3
        k.pole((np.sin(g) * .05, .81, np.cos(g) * .05), (-np.sin(g) * .04, .90, -np.cos(g) * .04), .016, .014, (.035, .025, .02), n=6)
    return k


def cage():
    k = Kit("captive_cage")
    for x in (-1, 1):
        for z in (-1, 1):
            k.beam((x * .42, 0, z * .42), (x * .42, 1.10, z * .42), .055, .055, OAK)
    for i in range(7):
        k.box("timber", (-.375 + i * .125, .045, 0), (.118, .030, .90), GREY, amount=.25), k.box("timber", (-.375 + i * .125, 1.115, 0), (.118, .030, .92), GREY, amount=.25)
    for face in "fblr":
        s = Side(face, .42, .42)
        for y in (.05, .60, 1.08):
            k.beam(s(-.45, y, 0), s(.45, y, 0), .045, .040, OAK)
        for i in range(5):
            u = -.28 + i * .14
            k.pole(s(u, .05, 0), s(u + k.rng.normal(0, .008), 1.08, 0), .015, .015, IRON if face == "f" else PINE, "metal" if face == "f" else "timber", 6)
        for u in (-.42, .42):
            for y in (.05, .60, 1.08):
                k.box_on(s, "metal", (u, y, .024), (.07, .05, .010), IRON)
    k.box("metal", (.14, .56, .455), (.075, .09, .035), (.16, .12, .06))
    for i in range(14):
        k.beam((k.rng.uniform(-.3, .3), .066, k.rng.uniform(-.3, .3)), (k.rng.uniform(-.3, .3), .07, k.rng.uniform(-.3, .3)), .02, .008, HAY, "thatch")
    return k


def sign():
    k = Kit("warning_sign")
    k.beam((0, 0, 0), (.012, .98, 0), .055, .050, GREY)
    for i, (y, w, r) in enumerate(((.82, .60, .03), (.70, .56, -.02), (.58, .60, .015))):
        k.box("timber", (0, y, .040), (w, .112, .024), PINE, roll=r, amount=.25)
        for x in (-.02, .025):
            k.box("metal", (x, y, .054), (.012, .012, .006), IRON)
    for d in (-1, 1):
        k.beam((-.085, .70 - d * .11, .057), (.085, .70 + d * .11, .057), .034, .006, (.24, .030, .022), up=(0, 0, 1))
    k.rock((.05, .02, .03), (.12, .08, .10)), k.rock((-.05, .02, -.02), (.10, .07, .09))
    k.solid("timber", [(x, y, z) for x, y in ((-.035, .975), (.045, .975), (.012, 1.0)) for z in (-.03, .03)], OAK)
    return k


def chest():
    k = Kit("chest")
    k.box("timber", (0, .165, 0), (.62, .27, .36), PINE, vary=False)
    for d in (-1, 1):
        for i in range(3):
            k.box("timber", (0, .075 + i * .090, d * .181), (.60, .084, .018), PINE, amount=.2)
    k.box("timber", (0, .025, 0), (.67, .05, .40), OAK)
    g = np.linspace(0, np.pi, 8)
    for a, b in zip(g[:-1], g[1:]):
        k.solid("timber", [(x, .305 + np.sin(q) * r * 1.02, np.cos(q) * r) for x in (-.315, .315) for q in (a + .012, b - .012) for r in (.165, .190)], PINE, .2)
    k.solid("timber", [(x, .302 + np.sin(q) * .165, np.cos(q) * .170) for x in (-.300, .300) for q in g], OAK)
    for x in (-.24, .24):
        for a, b in zip(g[:-1], g[1:]):
            k.solid("metal", [(x + i, .305 + np.sin(q) * r * 1.02, np.cos(q) * r) for i in (-.026, .026) for q in (a, b) for r in (.188, .203)], IRON)
        for d in (-1, 1):
            k.box("metal", (x, .17, d * .193), (.052, .27, .014), IRON)
    k.box("metal", (0, .305, .194), (.63, .024, .012), IRON), k.box("metal", (0, .29, .203), (.10, .12, .018), (.26, .17, .05)), k.box("metal", (0, .275, .215), (.018, .036, .010), (.02, .018, .015))
    for x in (-1, 1):
        k.box("metal", (x * .325, .20, 0), (.014, .03, .14), IRON)
    return k


def site():
    """A plot under construction: footings, frame, string and material."""
    k = Kit("site")
    for i in range(18):
        s = Side("fblr"[i % 4], .36, .36)
        k.rock(s(k.rng.uniform(-.36, .36), .035, 0), (.13, .08, .11), PALE)
    for x in (-.36, .36):
        for z in (-.36, .36):
            k.beam((x, 0, z), (x + k.rng.uniform(-.01, .01), .44 + k.rng.uniform(0, .06), z), .045, .045, PINE)
    k.beam((-.38, .30, -.36), (.38, .30, -.36), .036, .040, PINE), k.beam((-.36, .30, -.38), (-.36, .30, .38), .036, .040, PINE)
    k.beam((.34, .05, -.36), (.12, .30, -.36), .028, .030, OAK), k.beam((-.36, .05, .34), (-.36, .30, .12), .028, .030, OAK)
    k.beam((.36, .24, -.36), (.36, .24, .36), .006, .006, LINEN), k.beam((-.36, .20, .36), (.36, .24, .36), .006, .006, LINEN)
    k.logs(.02, .10, 3, .030, .42, "x")
    for i in range(4):
        k.box("timber", (.10, .014 + i * .024, -.14), (.46, .020, .10), (.30, .195, .105), k.rng.uniform(-.05, .05), amount=.2)
    k.bucket(-.20, .30), k.sack(.24, .28, .08), k.rock((-.22, .03, -.12), (.12, .09, .12))
    return k


SOIL = (.105, .066, .036)


def twigs(k, n, reach, y, loose=.03):
    for i in range(n):
        g, s = k.rng.uniform(0, np.pi), k.rng.uniform(-reach, reach) * .8
        d, side = V(np.cos(g), 0, np.sin(g)), V(-np.sin(g), 0, np.cos(g))
        half = np.sqrt(max(.02, reach ** 2 - s ** 2)) * k.rng.uniform(.8, 1)
        up = V(0, y + k.rng.uniform(0, loose), 0)
        k.pole(d * half + side * s + up, -d * half + side * s + up + V(0, k.rng.uniform(-.01, .01), 0), .011, .006, GREY if i % 3 else OAK, n=5)


def leaves(k, n, reach, y):
    for i in range(n):
        g, r, w = k.rng.uniform(0, 2 * np.pi), reach * np.sqrt(k.rng.uniform(0, 1)), k.rng.uniform(.035, .06)
        col = [(.10, .115, .035), (.16, .115, .045), (.075, .09, .03), (.21, .15, .065)][i % 4]
        k.box("cloth", (np.cos(g) * r, y + k.rng.uniform(0, .022), np.sin(g) * r), (w * 1.7, .003, w), col, yaw=k.rng.uniform(0, 6), tilt=k.rng.uniform(-.35, .35), roll=k.rng.uniform(-.3, .3), amount=.3)


def rim(k, n, r0, r1, high):
    """Dug earth heaped around the hole."""
    for i in range(n):
        g = 2 * np.pi * (i + k.rng.uniform(-.3, .3)) / n
        # The hole is square with round corners, like the ground that is lowered for it.
        q = V(np.cos(g), 0, np.sin(g))
        q = q / (abs(q[0]) ** 5 + abs(q[2]) ** 5) ** .2 * k.rng.uniform(r0, r1)
        k.rock((q[0], high * .2, q[2]), (k.rng.uniform(.07, .12), k.rng.uniform(.5, 1) * high, k.rng.uniform(.07, .12)), SOIL, "plaster")


def spike_pit():
    """Branches and leaves lie over the hole. The earth beside it gives it away to those who dug it."""
    k = Kit("spike_pit")
    k.box("plaster", (0, -.004, 0), (.84, .016, .84), (.07, .045, .026))
    twigs(k, 15, .43, .014), leaves(k, 95, .43, .022), rim(k, 15, .43, .46, .045)
    return k


def spike_pit_open():
    """The hole goes below the ground, where world_terrain_3d.gd digs it."""
    k = Kit("spike_pit_open")
    k.floor = -.62
    g = np.linspace(0, 2 * np.pi, 33)
    rows = []
    for half, y in ((.0, -.60), (.28, -.60), (.315, -.50), (.36, -.30), (.41, -.08), (.45, .012), (.48, .004)):
        c, s = np.cos(-g), np.sin(-g)
        r = half / (abs(c) ** 5 + abs(s) ** 5) ** .2
        bump = k.rng.uniform(-.012, .012, 33) * (half > 0)
        bump[-1] = bump[0]
        rows.append(np.stack([c * (r + bump), np.full(33, y), s * (r + bump)], -1))
    k.grid("plaster", np.array(rows)[::-1], k.tint((.15, .095, .052)), keep=True)
    for x in range(3):
        for z in range(3):
            at = V((x - 1) * .17, 0, (z - 1) * .17) + V(*k.rng.uniform(-.025, .025, 3)) * (1, 0, 1)
            lean = V(k.rng.uniform(-.04, .04), 0, k.rng.uniform(-.04, .04))
            top = k.rng.uniform(-.13, -.02)
            k.pole(at + V(0, -.62, 0), at + lean + V(0, top - .10, 0), .028, .025, (.42, .30, .18), n=7)
            k.pole(at + lean + V(0, top - .10, 0), at + lean * 1.2 + V(0, top, 0), .025, .003, (.95, .78, .50), n=7)
    rim(k, 24, .44, .47, .07)
    for i in range(9):
        a = i * .698 + k.rng.uniform(-.2, .2)
        o = V(np.cos(a), 0, np.sin(a))
        k.pole(o * .47 + V(0, .03, 0), o * k.rng.uniform(.22, .33) + V(0, k.rng.uniform(-.24, -.02), 0), .011, .007, GREY, n=5)
    return k


def jaws(name, angle):
    """Two toothed bows on one axis. `angle` is how far they stand up: 0 lies on the ground."""
    k = Kit(name)
    steel, edge = (.085, .075, .068), (.20, .19, .18)
    k.box("metal", (0, .018, 0), (.62, .016, .055), steel), k.box("metal", (0, .016, 0), (.055, .014, .40), steel)
    for x in (-1, 1):
        k.box("metal", (x * .285, .045, 0), (.030, .070, .070), steel)
        # A bent leaf spring on each side.
        k.beam((x * .29, .030, 0), (x * .455, .012, 0), .055, .010, edge, "metal", up=(0, 1, 0))
        k.beam((x * .455, .012, 0), (x * .30, .085 if angle > .5 else .052, 0), .055, .010, edge, "metal", up=(0, 1, 0))
    if angle < .5:
        k.lathe("metal", (0, .030, 0), [(.0, .012), (.075, .012), (.080, .0), (.0, .0)][::-1], edge, 14)
    for z in (-1, 1):
        out = V(0, np.sin(angle), z * np.cos(angle))
        bow = [V(np.cos(a) * .265, .050, 0) + out * np.sin(a) * .27 for a in np.linspace(0, np.pi, 13)]
        inside = V(0, np.cos(angle), -z * np.sin(angle))
        for a, b in zip(bow, bow[1:]):
            k.beam(a, b + (b - a) * .08, .022, .026, steel, "metal", up=inside)
        for i in range(1, 12):
            root = bow[i] + V(.011 * z, 0, 0)
            k.pole(root, root + inside * .062, .013, .001, edge, "metal", 5)
    # The chain ends at a peg, so that the prey does not run away with the trap.
    for i in range(6):
        k.box("metal", (.02 + .022 * (i % 2), .010, .20 + i * .035), (.022, .010, .034), steel, yaw=.5 * (-1) ** i)
    k.pole((.03, 0, .43), (.035, .085, .435), .020, .024, OAK, n=7)
    return k


def tar_patch():
    k = Kit("tar_patch")
    black = (.0075, .0062, .0055)

    def pool(at, size, high):
        g = np.linspace(0, 2 * np.pi, 41)
        wave = 1 + .09 * np.sin(3 * g + size * 9) + .06 * np.sin(5 * g + 1.3) + .035 * np.sin(9 * g + 2)
        rows = [np.stack([np.sin(g) * size * wave * r, np.full(41, y * high), np.cos(g) * size * wave * r], -1) + at for r, y in ((1, 0), (.985, .55), (.94, .85), (.80, 1), (.4, 1), (.0, 1))]
        k.grid("tar", np.array(rows), black, keep=True)

    pool(V(0, 0, 0), .405, .022), pool(V(.40, 0, .36), .065, .012), pool(V(-.41, 0, .30), .05, .012), pool(V(.33, 0, -.41), .055, .012)
    for i in range(7):
        a = i * .9
        o = V(np.cos(a), 0, np.sin(a)) * k.rng.uniform(.08, .30)
        d = V(*k.rng.uniform(-1, 1, 3)) * (.09, 0, .09)
        k.pole(o + d + V(0, .024, 0), o - d + V(0, .020, 0), .009, .006, (.03, .022, .016), n=5)
    for i in range(16):
        a, r = k.rng.uniform(0, 6.28), k.rng.uniform(.1, .38)
        k.beam((np.cos(a) * r, .024, np.sin(a) * r), (np.cos(a + .25) * r, .026, np.sin(a + .25) * r), .007, .004, HAY, "thatch")
    return k


SIMPLE = dict(house=house, workshop=workshop, hut=hut, infirmary=infirmary, weavery=weavery, market=market, sawmill=sawmill, smithy=smithy, smelter=smelter,
              bakery=bakery, stone_house=stone_house, town_hall=town_hall, watchtower=watchtower, warehouse=warehouse, tavern=tavern, temple=temple, tent=tent,
              well=well, coop=coop, palisade=palisade, stone_wall=stone_wall, captive_cage=cage, warning_sign=sign, chest=chest, site=site,
              spike_pit=spike_pit, spike_pit_open=spike_pit_open, jaw_trap=lambda: jaws("jaw_trap", .10), jaw_trap_shut=lambda: jaws("jaw_trap_shut", 1.45), tar_patch=tar_patch)


def old_flame():
    """Node and clip of the torch flame as they were."""
    j, blob = glb.read(os.path.join(B.OUT, "torch.glb"))
    n = next(i for i, x in enumerate(j["nodes"]) if x.get("name") == "Embers")
    node, parts = j["nodes"][n], []
    for p in j["meshes"][node["mesh"]]["primitives"]:
        at = {k: B.fetch(j, blob, i) for k, i in p["attributes"].items() if k != "COLOR_0"}
        c = np.frombuffer(blob, "<u2", j["accessors"][p["attributes"]["COLOR_0"]]["count"] * 4, j["bufferViews"][j["accessors"][p["attributes"]["COLOR_0"]]["bufferView"]]["byteOffset"]).reshape(-1, 4)[:, :3] / 65535
        i = B.fetch(j, blob, p["indices"]).reshape(-1, 3)
        parts.append({"mat": j["materials"][p["material"]]["name"], "pos": at["POSITION"][i].astype(float), "nrm": at["NORMAL"][i].astype(float), "uv": at["TEXCOORD_0"][i].astype(float), "col": c[i]})
    clips = [(a["name"], B.fetch(j, blob, a["samplers"][0]["input"])[:, 0],
              [(1, c["target"]["path"], B.fetch(j, blob, a["samplers"][c["sampler"]]["output"])) for c in a["channels"]]) for a in j["animations"]]
    return node["translation"], parts, clips


def build(name):
    if name in ("gate", "gate_wide"):
        return gates(name)
    if name == "torch":
        at, flame, clips = old_flame()
        return write(name, [("Body", (0, 0, 0), torch().finish()), ("Embers", at, flame)], clips)
    write(name, [("Body", (0, 0, 0), SIMPLE[name]().finish())])


if __name__ == "__main__":
    names = sys.argv[1:] or [*SIMPLE, "gate", "gate_wide", "torch"]
    with Pool(4) as pool:
        pool.map(build, names, 1)
