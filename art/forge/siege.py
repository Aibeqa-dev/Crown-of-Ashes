"""Siege engines of the barbarians in art/ash/siege, assembled from masonry.py.

python3 siege.py           both
python3 siege.py ram       only this one

The front looks at +Z. Wheels, the log of the ram and the arm of the catapult are nodes of their own,
with the axis of their motion at the origin. scripts/siege_engine_3d.gd moves them.
"""
import os, sys
import numpy as np
import buildings as B
from masonry import *

B.OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../ash/siege")
HIDE, HIDE_DARK, ROPE, BONE = (.150, .092, .052), (.085, .052, .032), (.36, .27, .14), (.55, .47, .33)


def wheels(name, half, r):
    """Two solid plank wheels on one axle."""
    k = Kit(name)
    k.finish = lambda: k.parts             # the axle is the origin, so half of the wheel lies below zero
    k.pole((-half - .05, 0, 0), (half + .05, 0, 0), .026, .026, OAK, n=8)
    for x in (-half, half):
        g = np.arange(14) * 2 * np.pi / 14
        for a, b in ((-1, -.34), (-.32, .32), (.34, 1)):          # three planks
            pts = [(np.clip(np.cos(q), a, b) * r, np.sin(q) * r) for q in g]
            lim = [(c, s * np.sqrt(max(0, 1 - c * c)) ) for c in (a, b) for s in (-1, 1)]
            pts = [p for p, q in zip(pts, g) if a <= np.cos(q) <= b] + [(c * r, s * r) for c, s in lim]
            k.solid("timber", [(x + d, y, z) for y, z in pts for d in (-.028, .028)], PINE, amount=.2)
        s = np.sign(x)
        for z in (-.45, .45):
            k.box("timber", (x + s * .034, 0, z * r), (.018, r * 1.5, .040), OAK)
        k.pole((x + s * .02, 0, 0), (x + s * .062, 0, 0), .050, .042, IRON, "metal", 8)
        for i in range(14):                 # iron tyre
            a, b = g[i], g[i] + 2 * np.pi / 14
            k.beam((x, np.sin(a) * r, np.cos(a) * r), (x, np.sin(b) * r, np.cos(b) * r), .050, .012, IRON, "metal", up=(1, 0, 0))
    return k.finish()


def lash(k, a, b, r, n=4):
    """Turns of rope around a pole from a to b."""
    a, b = V(*a), V(*b)
    for i in range(n):
        p = a + (b - a) * (i + .15) / n
        k.pole(p, p + (b - a) * .72 / n, r, r, ROPE, "cloth", 8)


def ram():
    k = Kit("ram")
    X, Y = .30, .20
    for x in (-X, X):
        k.beam((x, Y, -.62), (x, Y, .46), .060, .070, OAK)
        for z in (-.46, .30):
            k.beam((x, Y, z), (x * .96, .80, z), .052, .052, OAK)
            k.box("metal", (x, Y + .01, z), (.075, .085, .075), IRON)
        k.beam((x * .97, .80, -.56), (x * .97, .80, .40), .050, .050, OAK)
        k.beam((x, .25, -.42), (x * .97, .76, -.12), .032, .036, PINE, up=(1, 0, 0))
        k.beam((x, .25, .26), (x * .97, .76, -.04), .032, .036, PINE, up=(1, 0, 0))
        k.pole((x * 1.0, .42, -.80), (x * 1.0, .42, -.40), .020, .022, PINE)        # handles
    for z in (-.60, -.08, .44):
        k.beam((-X - .02, Y, z), (X + .02, Y, z), .050, .055, OAK)
    for z in (-.46, .30):
        k.beam((-X, .80, z), (X, .80, z), .046, .050, OAK)
        k.beam((0, .82, z), (0, 1.02, z), .040, .040, OAK)
    k.beam((0, 1.03, -.62), (0, 1.03, .48), .046, .046, OAK)
    # Hides over the roof, sewn from several skins.
    for s in (-1, 1):
        zs = np.linspace(-.66, .52, 5)
        for i in range(4):
            a, b = zs[i] - .02, zs[i + 1] + .02
            rows, cols = np.linspace(0, 1, 6), np.linspace(a, b, 7)
            P = np.array([[(s * (.015 + .455 * t), 1.075 - .335 * t - .030 * np.sin(np.pi * t) * (1 + .5 * np.sin(z * 19 + i)) + .006 * ((i + (s > 0)) % 2)
                            - (.022 * np.abs(np.sin(z * 23 + i)) if t == 1 else 0), z) for z in (cols if s > 0 else cols[::-1])] for t in rows[::-1]])
            k.grid("cloth", P, k.tint(HIDE if (i + (s > 0)) % 2 else HIDE_DARK, .2), both=True)
        for i in range(5):
            z = zs[i]
            k.beam((s * .02, 1.095, z), (s * .485, .735, z), .026, .014, PINE, up=(0, 0, 1))
        for i in range(9):                  # stakes against those who come close
            z = -.52 + i * .115
            if i % 2 == 0:
                k.pole((s * .32, .235, z), (s * .47, .30, z + .03), .016, .002, BONE, n=5)
    for z in (-.30, .14):                   # chains
        for s in (-1, 1):
            for i in range(5):
                a, b = V(s * .10, .80, z), V(s * .075, .50, z)
                p, q = a + (b - a) * i / 5, a + (b - a) * (i + .8) / 5
                k.beam(p, q, .020 if i % 2 else .008, .008 if i % 2 else .020, IRON, "metal")
    # Skull on the ridge.
    k.rock((0, 1.12, .50), (.10, .11, .11), BONE, "plaster", 14)
    k.box("plaster", (0, 1.065, .545), (.055, .05, .05), BONE)
    for s in (-1, 1):
        k.rock((s * .024, 1.12, .555), (.024, .026, .02), (.012, .010, .009), "plaster", 7)
        k.pole((s * .04, 1.15, .49), (s * .13, 1.19, .50), .018, .013, BONE, "plaster", 6)
        k.pole((s * .13, 1.19, .50), (s * .165, 1.28, .51), .013, .002, BONE, "plaster", 6)

    log = Kit("ram_log")
    log.finish = lambda: log.parts
    log.pole((0, 0, -.60), (0, 0, .56), .078, .086, (.150, .100, .060), n=11)
    for z in (-.30, .14):
        lash(log, (0, 0, z - .045), (0, 0, z + .045), .098)
    for z in (-.52, -.05, .40):
        log.pole((0, 0, z - .02), (0, 0, z + .02), .094, .094, IRON, "metal", 11)
    # Iron head: a blunt beast's muzzle with horns.
    log.pole((0, 0, .50), (0, 0, .66), .104, .098, IRON, "metal", 10)
    log.pole((0, 0, .66), (0, -.006, .76), .098, .056, (.07, .07, .075), "metal", 10)
    for s in (-1, 1):
        log.pole((s * .07, .05, .56), (s * .15, .085, .53), .034, .026, IRON, "metal", 7)
        log.pole((s * .15, .085, .53), (s * .155, .055, .65), .026, .004, IRON, "metal", 7)
    log.box("metal", (0, .098, .60), (.045, .030, .13), IRON)
    r = .165
    write("ram", [("Body", (0, 0, 0), k.finish()), ("Log", (0, .47, 0), log.finish()),
                  ("AxleF", (0, r, .28), wheels("ram_wheels_f", .40, r)), ("AxleB", (0, r, -.42), wheels("ram_wheels_b", .40, r))])


def catapult():
    k = Kit("catapult")
    X, Y = .30, .22
    for x in (-X, X):
        k.beam((x, Y, -.62), (x, Y, .58), .075, .095, OAK)
        k.beam((x, Y, .02), (x * .93, .86, .10), .070, .060, OAK, up=(1, 0, 0))
        k.beam((x, .27, -.34), (x * .95, .72, .06), .045, .046, PINE, up=(1, 0, 0))
        k.beam((x, .27, .50), (x * .95, .72, .12), .045, .046, PINE, up=(1, 0, 0))
        for z in (-.56, .02, .52):
            k.box("metal", (x, Y, z), (.088, .108, .035), IRON)
        # Drums that hold the twisted rope.
        s = np.sign(x)
        k.pole((x + s * .03, .30, -.06), (x + s * .085, .30, -.06), .082, .076, IRON, "metal", 10)
        k.beam((x + s * .095, .22, -.06), (x + s * .095, .38, -.06), .018, .030, IRON, "metal")
    for z, h in ((-.60, .080), (-.30, .055), (.56, .080)):
        k.beam((-X - .03, Y, z), (X + .03, Y, z), h, h, OAK)
    lash(k, (-X, .30, -.06), (X, .30, -.06), .052, 9)
    k.beam((-X - .02, .86, .10), (X + .02, .86, .10), .085, .080, OAK)          # the beam that stops the arm
    k.pole((-.10, .86, .055), (.10, .86, .055), .060, .060, HIDE, "cloth", 9)
    lash(k, (-.115, .86, .055), (.115, .86, .055), .064, 3)
    # Winch at the back.
    k.pole((-X - .10, .30, -.50), (X + .10, .30, -.50), .036, .036, PINE, n=8)
    lash(k, (-.09, .30, -.50), (.09, .30, -.50), .046, 6)
    for x in (-X, X):
        k.beam((x, .22, -.50), (x, .36, -.50), .055, .080, OAK)
        s = np.sign(x)
        for g in (0.4, 0.4 + np.pi / 2):
            d = V(0, np.sin(g), np.cos(g)) * .125
            k.pole(V(x + s * .085, .30, -.50) - d, V(x + s * .085, .30, -.50) + d, .013, .013, OAK, n=6)
    # Spare stones between the beams, a hide and a horned skull in front.
    for i, (x, z) in enumerate(((-.13, .30), (.02, .34), (.15, .29), (-.05, .20), (.09, .19), (.02, .27))):
        k.rock((x, .275 + (.09 if i == 5 else 0), z), (.14, .13, .14), (.24, .225, .195))
    for i in range(5):
        k.box("timber", (0, .195, .12 + i * .075), (.56, .022, .070), GREY, amount=.25)
    k.rock((0, .30, .61), (.10, .10, .08), BONE, "plaster", 14)
    for s in (-1, 1):
        k.pole((s * .04, .32, .60), (s * .14, .37, .61), .018, .012, BONE, "plaster", 6)
        k.pole((s * .14, .37, .61), (s * .17, .46, .62), .012, .002, BONE, "plaster", 6)
        k.pole((s * .34, .30, .56), (s * .40, .44, .74), .020, .002, PINE, n=6)

    # The arm lies back at rest. At the origin it turns around X, the resting angle is part of the model.
    arm = Kit("catapult_arm")
    arm.finish = lambda: arm.parts
    arm.pole((0, 0, 0), (0, .02, -.66), .040, .030, (.17, .11, .065), n=9)
    for z in (-.12, -.36, -.54):
        lash(arm, (0, .004 - z * .02, z - .03), (0, .004 - z * .02, z + .03), .046 + z * .012, 3)
    g = np.linspace(0, 2 * np.pi, 15)
    bowl = [(.030, .000), (.085, .010), (.122, .050), (.135, .090)]
    for rows, flip in ((bowl, 1), ([(r * .90, y + .012) for r, y in bowl], -1)):
        P = np.array([[(np.sin(a * flip) * r, y, -.76 + np.cos(a * flip) * r) for a in g] for r, y in rows])
        arm.grid("timber", P, arm.tint(OAK if flip > 0 else DARK))
    for i in range(14):
        a, b = g[i], g[i + 1]
        arm.beam((np.sin(a) * .130, .092, -.76 + np.cos(a) * .130), (np.sin(b) * .130, .092, -.76 + np.cos(b) * .130), .018, .018, IRON, "metal")
    stone = Kit("catapult_stone")
    stone.finish = lambda: stone.parts
    p = B.unit(stone.rng.normal(size=(26, 3))) * .105 * stone.rng.uniform(.88, 1.04, (26, 1))
    stone.solid("stone", p, (.25, .235, .205))
    r = .19
    write("catapult", [("Body", (0, 0, 0), k.finish()), ("Arm", (0, .30, -.06), arm.finish()), ("Stone", (0, .41, -.82), stone.finish()),
                       ("AxleF", (0, r, .36), wheels("cat_wheels_f", .42, r)), ("AxleB", (0, r, -.36), wheels("cat_wheels_b", .42, r))])


if __name__ == "__main__":
    os.makedirs(B.OUT, exist_ok=True)
    for name in sys.argv[1:] or ["ram", "catapult"]:
        {"ram": ram, "catapult": catapult}[name]()
