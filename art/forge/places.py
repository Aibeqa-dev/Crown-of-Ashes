"""Rare places of the wild and the ballista in art/ash/places, assembled from masonry.py.

python3 places.py              all
python3 places.py shrine       only this one

The front looks at +Z. The turret of the ballista is a node of its own that turns around Y,
its bolt is another one. scripts/ballista_3d.gd moves them.
"""
import os, sys
import numpy as np
import buildings as B
from masonry import *
from siege import HIDE, ROPE, lash

B.OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../ash/places")
SOOT, COLD, BRONZE = (.030, .027, .025), (.27, .26, .245), (.30, .19, .065)


def broken_wall(k, a, b, heights, col, t=.13):
    """A wall from a to b whose top has crumbled: one height for every stretch, with loose stones on it."""
    a, b = V(*a), V(*b)
    side = B.unit(np.cross(b - a, (0, 1, 0))) * t / 2
    n = len(heights) - 1
    for i in range(n):
        p, q = a + (b - a) * i / n, a + (b - a) * (i + 1) / n
        k.solid("masonry", [e + side * s + V(0, y, 0) for e, h in ((p, heights[i]), (q, heights[i + 1])) for s in (-1, 1) for y in (0, h)], col, vary=False)
        for _ in range(2):
            f = k.rng.uniform(.1, .9)
            h = heights[i] + (heights[i + 1] - heights[i]) * f
            k.rock(p + (q - p) * f + V(0, h, 0), (k.rng.uniform(.09, .15), .08, t * 1.05), (.28, .265, .235))


def rubble(k, spots, low=.05, high=.16, col=(.27, .25, .215)):
    for x, z in spots:
        s = k.rng.uniform(low, high)
        k.rock((x, s * .3, z), (s * 1.2, s * .8, s), col)


def old_smithy():
    """Burnt smithy without half of its roof. The great hearth and the anvil still stand."""
    k = Kit("old_smithy")
    wall = (.29, .27, .245)
    for i in range(6):
        for j in range(5):
            if k.rng.random() < .86:
                k.box("stone", (-1.05 + i * .42, .018, -.95 + j * .42), (.40, .05, .40), (.22, .21, .19), k.rng.uniform(-.05, .05), k.rng.uniform(-.02, .02))
    broken_wall(k, (-1.25, 0, -1.10), (1.20, 0, -1.10), [1.15, 1.22, 1.20, 1.02, .78, .84, .55], wall)
    broken_wall(k, (-1.25, 0, 1.00), (-1.25, 0, -1.10), [.22, .46, .74, 1.02, 1.18], wall)
    broken_wall(k, (1.20, 0, -1.10), (1.20, 0, .55), [.55, .40, .28, .12], wall)
    # What is left of the roof: charred rafters over the corner.
    k.beam((-1.22, 1.20, -1.05), (-1.22, 1.04, .10), .08, .08, SOOT)
    k.pole((-1.10, 0, .10), (-1.16, 1.06, .08), .050, .044, SOOT)
    k.beam((-1.20, 1.66, -.98), (.05, 1.60, -.98), .065, .065, SOOT)
    for i in range(5):
        x = -1.15 + i * .27
        k.beam((x, 1.64, -.99), (x + .02, 1.05 + .05 * (i % 2), -.20 - .10 * (i % 3)), .045, .05, SOOT if i % 2 else DARK, up=(1, 0, 0))
    for i in range(4):
        for j in range(4):
            if i + j < 5:
                k.box("timber", (-1.08 + i * .26, 1.60 - j * .135, -.92 + j * .17), (.25, .018, .22), (.10, .082, .064), k.rng.uniform(-.06, .06), .66, amount=.3)
    k.beam((.35, .02, .62), (-.30, .74, -1.0), .07, .07, SOOT), k.beam((.92, .03, .20), (.70, .82, -1.06), .055, .06, DARK)
    # Hearth with a tall leaning stack
    k.stone_base(.34, .28, .36, cx=.42, cz=-.72, col=(.25, .23, .21))
    k.box("stone", (.42, .375, -.70), (.62, .05, .52), SOOT)
    for _ in range(18):
        k.rock((.42 + k.rng.uniform(-.24, .24), .40, -.68 + k.rng.uniform(-.16, .18)), (.07, .05, .07), (.025, .022, .020))
    k.solid("masonry", [(.42 + i * w, y, -.86 + j * d) for y, w, d in ((.80, .32, .20), (1.12, .17, .15)) for i in (-1, 1) for j in (-1, 1)], (.25, .23, .21), vary=False)
    for x in (.14, .70):
        k.box("stone", (x, .60, -.62), (.08, .44, .09), COLD)
    k.solid("masonry", [(.42 + i * w + s, y, -.88 + j * w) for y, w, s in ((1.10, .165, 0), (2.02, .135, .05)) for i in (-1, 1) for j in (-1, 1)], (.27, .25, .225), vary=False)
    for i in range(5):
        k.rock((.47 + k.rng.uniform(-.13, .13), 2.03, -.88 + k.rng.uniform(-.11, .11)), (.11, .08, .10), (.28, .26, .23))
    # Anvil on a stump, the smith's hammer on it
    k.pole((-.28, .03, .20), (-.28, .27, .20), .135, .120, OAK, n=11)
    k.box("metal", (-.28, .31, .20), (.13, .08, .10), (.09, .09, .10)), k.box("metal", (-.28, .385, .20), (.32, .075, .12), (.15, .15, .16))
    k.pole((-.12, .392, .20), (.05, .400, .20), .045, .006, (.15, .15, .16), "metal", 8)
    k.beam((-.42, .435, .13), (-.20, .435, .26), .020, .020, PINE), k.box("metal", (-.20, .443, .26), (.055, .055, .11), IRON, .55)
    # Table with a drawing of the ballista, weighted with stones
    for x in (-1.0, -.56):
        for z in (-.72, -.46):
            k.beam((x, .03, z), (x, .40, z), .045, .045, OAK)
    k.box("timber", (-.78, .42, -.59), (.58, .04, .38), PINE)
    P = np.array([[(x, .446 + .012 * np.sin(x * 21) + .03 * max(0, abs(x + .78) - .17), z) for x in np.linspace(-1.0, -.56, 9)] for z in (-.45, -.55, -.65, -.74)])
    k.grid("cloth", P, (.60, .49, .30))
    for a, b in (((-.92, -.60), (-.64, -.60)), ((-.88, -.70), (-.78, -.49)), ((-.68, -.70), (-.78, -.49)), ((-.90, -.53), (-.66, -.53))):
        k.beam((a[0], .456, a[1]), (b[0], .456, b[1]), .010, .008, (.10, .04, .025), "cloth")
    k.rock((-.98, .47, -.73), (.06, .05, .05)), k.rock((-.58, .47, -.47), (.05, .04, .05))
    # Trough, wheel, swords that nobody has finished
    k.box("timber", (.60, .13, .16), (.46, .22, .22), OAK), k.box("tar", (.60, .235, .16), (.38, .02, .14), (.012, .018, .020))
    k.wheel((1.02, .22, .72), .22, (.5, .22, 1))
    for i, x in enumerate((-.52, -.34, -.16)):
        k.beam((x, .05, -.99), (x + .03, .62 + .06 * i, -1.02), .040, .010, (.17, .15, .14), "metal", up=(0, 0, 1))
    k.barrel(-1.02, .62, .30, .115, open_=True)
    rubble(k, [(-.95, 1.08), (-.60, .85), (1.12, .95), (.80, .55), (1.28, .10), (.15, .95), (-1.38, .30), (.95, -.35), (.10, -.35)])
    k.ivy(Side("l", 1.32, 1.1), -.35, 0, .95, .30, 260), k.ivy(Side("b", 1.25, 1.17), .55, 0, 1.0, .30, 220)
    return k


def lost_mine():
    """Entrance to a mine in a rock, with rails, a cart and a blade stuck in the ore."""
    k = Kit("lost_mine")
    stone = (.155, .145, .128)
    for x, y, z, sx, sy, sz in ((-1.02, .42, -.62, .92, 1.25, 1.25), (1.05, .40, -.66, .90, 1.20, 1.20), (0, 1.42, -.74, 1.70, .86, 1.15), (-.62, 1.10, -.80, .95, 1.10, 1.05),
                                (.66, 1.12, -.82, .95, 1.05, 1.00), (0, .70, -1.12, 1.75, 1.60, .55), (-.18, 1.78, -.86, .90, .50, .80), (.52, 1.66, -.72, .60, .42, .62),
                                (-1.28, .20, .10, .46, .55, .60), (1.30, .18, .06, .42, .50, .55)):
        k.rock((x, y, z), (sx, sy, sz), stone, n=22)
    k.box("tar", (0, .46, -.42), (.80, .92, .06), (.004, .004, .005))
    for x in (-.45, .45):                   # props of the entrance
        k.beam((x, 0, -.16), (x * .93, .98, -.16), .11, .11, OAK)
        k.beam((x * .92, .68, -.13), (x * .45, .95, -.13), .055, .055, DARK)
    k.beam((-.62, 1.01, -.16), (.62, .985, -.16), .12, .13, OAK), k.beam((-.40, 1.10, -.22), (.52, 1.13, -.22), .10, .09, DARK)
    k.beam((-.40, .16, -.10), (.36, .70, -.09), .11, .026, GREY, up=(0, 0, 1)), k.beam((-.38, .80, -.08), (.40, .50, -.07), .10, .026, GREY, up=(0, 0, 1))
    k.lantern((.33, .80, -.06), .044)
    # Rails that end in the grass
    for i in range(7):
        k.beam((-.29, .025, -.10 + i * .19), (.29, .025, -.10 + i * .19 + k.rng.uniform(-.02, .02)), .07, .04, DARK)
    for x in (-.19, .19):
        k.beam((x, .062, -.20), (x, .062, .72), .026, .034, (.12, .065, .040), "metal"), k.beam((x, .062, .72), (x + .05, .075, 1.12), .026, .034, (.12, .065, .040), "metal")
    # Tipped cart and its ore
    k.solid("timber", [(.78 + i * w, y, .56 + j * d) for y, w, d in ((.12, .18, .25), (.42, .25, .33)) for i in (-1, 1) for j in (-1, 1)], (.095, .064, .042))
    for z in (.30, .56, .82):
        k.box("metal", (.78, .28, z), (.49, .30, .026), (.10, .06, .045), taper=-.16)
    k.box("tar", (.78, .425, .56), (.40, .016, .56), (.010, .009, .008))
    for z in (.38, .74):
        for x in (.57, .99):
            k.pole((x - .025, .09, z), (x + .025, .09, z), .09, .09, IRON, "metal", 11)
    for _ in range(11):
        k.rock((.78 + k.rng.uniform(-.17, .17), .45 + k.rng.uniform(0, .05), .56 + k.rng.uniform(-.23, .23)), (.14, .12, .13), (.30, .14, .075) if k.rng.random() < .6 else stone)
    # A block of ore with an old sword in it
    k.rock((-.76, .15, .62), (.52, .36, .46), (.20, .135, .105), n=18)
    for i in range(5):
        k.rock((-.76 + k.rng.uniform(-.17, .17), .28 + k.rng.uniform(-.03, .04), .64 + k.rng.uniform(-.12, .15)), (.08, .06, .08), (.42, .20, .09))
    k.beam((-.76, .24, .62), (-.70, .66, .60), .060, .014, (.42, .46, .50), "metal", up=(0, 0, 1))
    k.beam((-.81, .655, .60), (-.59, .69, .60), .030, .030, BRONZE, "metal"), k.pole((-.70, .67, .60), (-.682, .81, .595), .016, .014, HIDE, "cloth", 7)
    k.rock((-.68, .825, .595), (.045, .045, .045), BRONZE, "metal", 9)
    # Pickaxe against the prop, a crate
    k.beam((-.62, .02, .12), (-.52, .62, -.06), .026, .026, PINE), k.beam((-.68, .60, -.05), (-.36, .64, -.07), .030, .040, IRON, "metal")
    k.crate(-1.16, .66, .22, 0, .3), k.barrel(1.18, 1.00, .27, .10)
    rubble(k, [(-.42, .95), (.42, 1.10), (1.25, .55), (-1.25, .98), (.36, .20), (-.38, .25), (-1.02, 1.12)], .06, .17, stone)
    return k


def shrine():
    """Round shrine of an old faith: a ring of pillars around a hooded statue, taken over by ivy."""
    k = Kit("shrine")
    pale, dim = (.36, .345, .315), (.27, .26, .24)
    for r, h, y in ((1.30, .09, 0), (1.12, .09, .09), (.94, .09, .18)):
        n = 18
        for i in range(n):
            if r > 1.2 and i in (4, 11):
                continue                    # steps that have sunk
            g = np.array([i, i + .97]) * 2 * np.pi / n
            k.solid("stone", [(np.sin(a) * q, yy, np.cos(a) * q) for a in g for q in (r - .32, r) for yy in (y, y + h + k.rng.uniform(-.008, .008))], pale, .10)
    k.pole((0, .10, 0), (0, .265, 0), .70, .70, dim, "stone", 18)
    # Pillars. Two are broken, two still carry a lintel.
    for i, h in enumerate((1.22, 1.22, .78, 1.22, 1.22, .42)):
        a = np.pi / 6 + i * np.pi / 3
        x, z = np.sin(a) * .90, np.cos(a) * .90
        k.box("stone", (x, .315, z), (.24, .09, .24), dim, a)
        k.pole((x, .35, z), (x, .27 + h, z), .092, .078, pale, "stone", 12)
        for y in (.62, .95, 1.28):
            if y < .2 + h:
                k.pole((x, y, z), (x, y + .025, z), .098, .098, dim, "stone", 12)
        if h > 1:
            k.box("stone", (x, .27 + h + .03, z), (.23, .08, .23), dim, a)
        else:
            k.rock((x, .27 + h, z), (.15, .10, .15), pale)
    ring = [(np.sin(np.pi / 6 + i * np.pi / 3) * .90, 1.60, np.cos(np.pi / 6 + i * np.pi / 3) * .90) for i in range(6)]
    k.beam(ring[3], ring[4], .19, .13, pale, "stone"), k.beam(V(*ring[0]) + (.10, 0, 0), V(*ring[1]) - (0, 0, .10), .19, .13, pale, "stone")
    k.pole((.50, .10, 1.16), (1.02, .11, 1.02), .085, .080, pale, "stone", 12)          # fallen drum
    # The statue: a robe, folded hands with a bowl, a hood without a face
    k.lathe("stone", (0, .26, -.10), [(.27, 0), (.25, .12), (.205, .40), (.215, .66), (.235, .78), (.17, .90), (.085, .95)], dim, 16)
    for i in range(11):
        a = -1.9 + i * .38
        k.beam((np.sin(a) * .262, .27, -.10 + np.cos(a) * .262), (np.sin(a) * .205, .86, -.10 + np.cos(a) * .205), .030, .024, dim, "stone", up=(np.sin(a), 0, np.cos(a)))
    k.lathe("stone", (0, 1.13, -.11), [(.12, 0), (.142, .10), (.138, .20), (.095, .30), (.02, .355)], dim, 14)
    k.solid("tar", [(np.sin(a) * .085, 1.27 + np.cos(a) * .105, .018 + .012 * (abs(a) < 2)) for a in np.linspace(0, 6.0, 12)] + [(0, 1.27, -.02), (.05, 1.3, -.03)], (.004, .006, .008))
    for s in (-1, 1):
        k.box("light", (s * .030, 1.285, .034), (.018, .010, .008), (.45, .85, 1.))
        k.beam((s * .225, .98, -.06), (s * .09, .84, .16), .10, .09, dim, "stone")
    k.lathe("metal", (0, .82, .18), [(.03, 0), (.10, .03), (.125, .08), (.115, .08), (.02, .035)], BRONZE, 14)
    # Offerings and candles on the steps
    for i, (x, z, h) in enumerate(((-.42, .72, .10), (-.35, .78, .06), (.44, .66, .12), (.50, .74, .07), (-.62, .50, .08), (.22, .82, .05))):
        k.pole((x, .27, z), (x, .27 + h, z), .020, .018, (.62, .55, .42), "plaster", 8)
    k.rock((-.08, .30, .70), (.10, .09, .10), (.55, .47, .33), "plaster", 14)
    rubble(k, [(-1.25, .72), (1.30, -.30), (-1.18, -.80), (.35, 1.30), (-.70, 1.18), (1.05, .72)], .06, .17, pale)
    for i in (1, 3, 4):
        a = np.pi / 6 + i * np.pi / 3
        k.ivy(Side("f" if np.cos(a) > 0 else "b", .1, .085, np.sin(a) * .90, np.cos(a) * .90), 0, .28, .95, .10, 90)
    return k


def bear_den():
    """A low cave under a heap of boulders, with roots over the mouth, bones and a scratched trunk."""
    k = Kit("bear_den")
    stone, moss = (.175, .165, .148), (.105, .125, .055)
    for x, y, z, sx, sy, sz in ((-1.00, .38, -.40, .95, 1.10, 1.45), (1.02, .36, -.46, .92, 1.02, 1.40), (0, 1.12, -.62, 1.85, .72, 1.40), (-.66, .92, -.62, 1.00, .95, 1.25),
                                (.70, .90, -.68, .98, .92, 1.20), (0, .60, -1.12, 2.00, 1.35, .60), (-.30, 1.46, -.76, 1.05, .48, .95), (.55, 1.32, -.60, .70, .40, .80),
                                (-1.30, .20, .32, .52, .52, .62), (1.32, .18, .26, .48, .46, .58), (-.86, .14, .72, .36, .30, .34)):
        k.rock((x, y, z), (sx, sy, sz), stone, n=22)
    # The mouth is a hollow with a dark back wall.
    k.box("tar", (0, .38, -.52), (1.05, .86, .06), (.004, .004, .005))
    for x, y, z, s in ((-.72, 1.30, -.12, .52), (.18, 1.50, -.34, .60), (.82, 1.14, -.18, .44), (-1.16, .90, .02, .42), (1.22, .82, .0, .40)):
        k.rock((x, y - .07, z), (s, .24, s * .85), moss, n=20)
    # Roots of a tree that once stood on top hang over the mouth.
    for i, (x, x2, low) in enumerate(((-.46, -.52, .50), (-.24, -.20, .74), (.02, .06, .82), (.27, .22, .70), (.48, .55, .46))):
        k.pole((x * .7, 1.14, -.02), (x, .98, .13), .042, .034, DARK, n=7), k.pole((x, .98, .13), (x2, low, .14 + .02 * (i % 2)), .034, .010, DARK, n=6)
    k.pole((-.18, 1.36, -.40), (-.10, 1.82, -.48), .19, .15, OAK, n=11), k.pole((-.10, 1.82, -.48), (-.09, 1.83, -.48), .150, .145, PINE, n=11)
    # A fallen trunk where the bear sharpens its claws: four pale lines side by side.
    k.pole((1.30, .13, .62), (.92, .11, 1.30), .125, .105, OAK, n=11)
    for i in range(4):
        k.beam((1.20 - i * .055, .235 - .002 * i, .72 + i * .075), (1.10 - i * .055, .232 - .002 * i, .78 + i * .075), .020, .012, (.42, .30, .17))
    # Bones of its meals
    bone = (.58, .53, .42)
    for x, z, a, l in ((-.62, .92, .4, .30), (-.44, 1.14, 1.9, .24), (-.92, 1.18, -.7, .26), (.50, 1.06, 2.6, .22)):
        d = V(np.sin(a), 0, np.cos(a)) * l / 2
        c = V(x, .028, z)
        k.pole(c - d, c + d, .017, .017, bone, "plaster", 7)
        for e in (c - d, c + d):
            k.rock(e, (.060, .045, .055), bone, "plaster", 9)
    k.rock((-.70, .075, 1.24), (.17, .14, .15), bone, "plaster", 14), k.rock((-.66, .055, 1.34), (.10, .08, .13), bone, "plaster", 12)      # a skull
    for s in (-1, 1):
        k.rock((-.665 + s * .038, .092, 1.312), (.030, .030, .022), (.03, .025, .02), "plaster", 8)
    rubble(k, [(-.30, .62), (.44, .60), (1.02, .20), (-1.36, .88), (.12, 1.32), (-1.08, .52)], .05, .13, stone)
    k.ivy(Side("f", 1.30, .10), -.95, .45, .90, .28, 170), k.ivy(Side("f", 1.30, .12), .98, .40, .80, .26, 150)
    return k


def brazier():
    """Iron bowl on three legs with cold coals."""
    k = Kit("brazier")
    for i in range(3):
        a = i * 2 * np.pi / 3 + .4
        d = V(np.sin(a), 0, np.cos(a))
        k.beam(d * .20, d * .13 + (0, .30, 0), .026, .026, IRON, "metal"), k.beam(d * .13 + V(0, .30, 0), d * .19 + V(0, .56, 0), .026, .026, IRON, "metal")
        k.box("metal", d * .20 + V(0, .012, 0), (.06, .024, .06), IRON, a)
    for r, y in ((.135, .30), (.185, .55)):
        for i in range(12):
            g = np.array([i, i + 1]) * np.pi / 6
            k.beam((np.sin(g[0]) * r, y, np.cos(g[0]) * r), (np.sin(g[1]) * r, y, np.cos(g[1]) * r), .020, .028, (.075, .070, .068), "metal")
    k.lathe("metal", (0, .36, 0), [(.04, 0), (.12, .04), (.170, .12), (.182, .19), (.165, .19), (.15, .14), (.02, .12)], (.060, .056, .055), 14)
    for _ in range(14):
        a, r = k.rng.uniform(0, 6.3), k.rng.uniform(0, .11)
        k.rock((np.sin(a) * r, .53 + k.rng.uniform(-.01, .03), np.cos(a) * r), (.075, .055, .07), SOOT)
    for a in (.3, 1.7, 3.0):
        k.pole((np.sin(a) * .13, .52, np.cos(a) * .13), (-np.sin(a) * .06, .62, -np.cos(a) * .06), .022, .018, (.12, .085, .055), n=7)
    return k


def ballista():
    """A great crossbow on a stand of beams. The turret turns, the bolt leaves with the shot."""
    k = Kit("ballista")
    k.stone_base(.60, .60, .12, col=COLD)
    k.box("timber", (0, .145, 0), (1.12, .05, 1.12), GREY, vary=True)
    for s in (-1, 1):
        k.beam((s * .46, .19, -.46), (s * .46, .19, .46), .10, .09, OAK), k.beam((-.46, .20, s * .46), (.46, .20, s * .46), .10, .09, OAK)
        for t in (-1, 1):
            k.beam((s * .42, .20, t * .42), (s * .09, .70, t * .09), .075, .075, OAK), k.box("metal", (s * .42, .24, t * .42), (.13, .07, .13), IRON)
    k.pole((0, .17, 0), (0, .80, 0), .10, .085, DARK, n=10)
    k.pole((0, .70, 0), (0, .76, 0), .16, .16, IRON, "metal", 12), k.pole((0, .79, 0), (0, .82, 0), .20, .20, IRON, "metal", 14)
    for i, (x, z) in enumerate(((-.40, .20), (-.40, .10), (-.40, .0))):                # spare bolts
        k.pole((x, .27, z), (x + .03, .95, z - .10), .016, .016, PINE, n=6), k.pole((x + .03, .95, z - .10), (x + .036, 1.05, z - .115), .030, .002, (.20, .20, .21), "metal", 6)
    t = Kit("ballista_turret")
    t.finish = lambda: t.parts              # the axis of the turret is the origin
    t.beam((0, .06, -.62), (0, .06, .56), .15, .10, OAK)
    for s in (-1, 1):
        t.beam((s * .060, .125, -.60), (s * .060, .125, .54), .035, .045, PINE)
        t.beam((s * .10, .03, -.05), (s * .10, .09, .36), .035, .12, IRON, "metal")
        # Twisted rope in iron frames carries the arms.
        t.pole((s * .22, -.10, .40), (s * .22, .32, .40), .062, .062, ROPE, "cloth", 10)
        for y in (-.115, .335):
            t.pole((s * .22, y - .02, .40), (s * .22, y + .02, .40), .095, .095, IRON, "metal", 12)
        t.beam((s * .32, -.12, .40), (s * .32, .34, .40), .035, .08, OAK, up=(0, 0, 1))
        t.pole((s * .22, .10, .40), (s * .56, .115, .27), .040, .030, OAK, n=8), t.pole((s * .56, .115, .27), (s * .80, .12, .05), .030, .016, OAK, n=8)
        lash(t, (s * .54, .115, .28), (s * .60, .115, .23), .037, 2)
        t.beam((s * .79, .12, .06), (s * .02, .135, -.30), .011, .011, (.55, .47, .33), "cloth")
        t.pole((s * .10, .03, -.54), (s * .24, .03, -.54), .020, .020, OAK, n=7)
        for g in (.3, .3 + np.pi / 2):
            d = V(0, np.sin(g), np.cos(g)) * .15
            t.pole(V(s * .23, .03, -.54) - d, V(s * .23, .03, -.54) + d, .013, .013, PINE, n=6)
    for y in (-.13, .35):
        t.beam((-.36, y, .40), (.36, y, .40), .11, .05, OAK)
    t.box("metal", (0, .20, .47), (.24, .20, .018), (.075, .07, .068))                    # shield of the shooter
    b = Kit("ballista_bolt")
    b.finish = lambda: b.parts
    b.pole((0, 0, -.30), (0, 0, .46), .020, .020, PINE, n=8), b.pole((0, 0, .44), (0, 0, .64), .042, .002, (.26, .26, .28), "metal", 6)
    for q in range(3):
        a = q * 2 * np.pi / 3
        b.beam(V(np.sin(a), np.cos(a), 0) * .035 + (0, 0, -.28), V(np.sin(a), np.cos(a), 0) * .035 + (0, 0, -.12), .008, .06, CRIMSON, "cloth", up=(np.sin(a), np.cos(a), 0))
    write("ballista", [("Body", (0, 0, 0), k.finish()), ("Turret", (0, .84, 0), t.finish()), ("Bolt", (0, 1.00, 0), b.finish())])


PLACES = {"old_smithy": old_smithy, "lost_mine": lost_mine, "shrine": shrine, "bear_den": bear_den, "brazier": brazier}

if __name__ == "__main__":
    os.makedirs(B.OUT, exist_ok=True)
    for name in sys.argv[1:] or [*PLACES, "ballista"]:
        if name == "ballista":
            ballista()
        else:
            write(name, [("Body", (0, 0, 0), PLACES[name]().finish())])
