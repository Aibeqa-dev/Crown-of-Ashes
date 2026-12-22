"""Tileable detail maps shared by all characters: a grey grain and a normal map per material."""
import sys
import numpy as np
from PIL import Image

N = 512
Y, X = np.mgrid[0:N, 0:N] / N
R = np.random.default_rng(11)


def noise(octaves=((4, 1), (8, .5), (16, .25), (32, .12), (64, .06)), stretch=(1, 1)):
    out = np.zeros((N, N))
    for f, a in octaves:
        fy, fx = max(1, int(f * stretch[1])), max(1, int(f * stretch[0]))
        g = R.normal(size=(fy, fx))
        y, x = Y * fy, X * fx
        i, j = y.astype(int), x.astype(int)
        u, v = y - i, x - j
        u, v = u * u * (3 - 2 * u), v * v * (3 - 2 * v)
        s = lambda a_, b_: g[(i + a_) % fy, (j + b_) % fx]
        out += a * ((s(0, 0) * (1 - v) + s(0, 1) * v) * (1 - u) + (s(1, 0) * (1 - v) + s(1, 1) * v) * u)
    return out / out.std()


def save(name, grain, height, strength):
    g = np.clip(grain, 0, 1)
    Image.fromarray((g * 255).astype("uint8")).convert("RGB").save(f"{sys.argv[1]}/{name}_grain.png", optimize=True)
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * strength
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * strength
    n = np.stack([-dx, dy, np.ones_like(dx)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    Image.fromarray(((n * .5 + .5) * 255).astype("uint8")).save(f"{sys.argv[1]}/{name}_normal.png", optimize=True)


# Woven cloth
t = 48
warp, weft = np.sin(X * t * 2 * np.pi), np.sin(Y * t * 2 * np.pi)
over = (np.floor(X * t) + np.floor(Y * t)) % 2
weave = np.where(over > 0, np.abs(np.sin(X * t * np.pi)), np.abs(np.sin(Y * t * np.pi)))
slub = noise(((6, .6), (12, .6), (40, .5)), (1, 4)) + noise(((6, .6), (12, .6), (40, .5)), (4, 1))
worn = noise()
save("cloth", .90 + .05 * (weave - .6) + .015 * slub + .03 * worn, weave * .5 + .05 * slub, 1.0)
# Leather: cells and creases
pts = R.uniform(size=(900, 2))
from scipy.spatial import cKDTree
tree = cKDTree(np.concatenate([pts + (a, b) for a in (-1, 0, 1) for b in (-1, 0, 1)]))
d, _ = tree.query(np.stack([X, Y], -1).reshape(-1, 2), k=2)
cell = np.clip((d[:, 1] - d[:, 0]).reshape(N, N) * 60, 0, 1)
crease = np.abs(noise(((3, 1), (7, .7), (15, .5))))
crease = np.clip(crease * 5, 0, 1)
save("leather", .86 + .035 * cell + .03 * crease + .04 * noise(), cell * .55 + crease * .7 + .06 * noise(((64, 1),)), 1.7)
# Forged metal
scr = noise(((90, 1),), (.06, 1.5)) * .5 + noise(((120, 1),), (1.4, .05)) * .4
dent = noise(((5, 1), (10, .6)))
save("metal", .86 + .035 * scr + .05 * noise(), dent * .9 + scr * .06, 2.0)
# Mail rings, two offset rows
k = 20
def rings(ox, oy, tilt):
    u, v = (X * k + ox) % 1 - .5, (Y * k + oy) % 1 - .5
    r = np.hypot(u, v)
    return np.exp(-((r - .40) / .105) ** 2) * (1 + tilt * v)
a, b = rings(0, 0, .9), rings(.5, .5, -.9)
m = np.maximum(a, b)
save("mail", .30 + .66 * np.clip(m, 0, 1), m * 5, 1.3)
# Hair strands along V
s = noise(((60, 1), (130, .8), (30, .5)), (1, .04))
save("hair", .82 + .085 * s, s * .5, 1.0)
# Hewn timber, fibres along V
f = noise(((40, 1), (90, .7), (18, .6)), (1, .035))
crack = np.clip(noise(((26, 1), (50, .5)), (1, .06)) - 1.25, 0, 1.2)
save("timber", .86 + .055 * f - .22 * crack + .03 * noise(((3, 1), (6, .5))), f * .32 - crack * 1.6, 1.3)
# Rough stone and fired clay
pit = np.clip(noise(((34, 1), (70, .7))) - 1.1, 0, 1.5)
save("stone", .85 + .055 * noise() - .12 * pit + .02 * noise(((128, 1),)), noise(((8, 1), (18, .7), (40, .4))) * .55 - pit * .9, 1.6)
# Lime plaster with trowel marks
tr = noise(((5, 1), (11, .8)), (1.6, .7))
save("plaster", .91 + .022 * tr + .022 * noise(((3, 1), (7, .6))) + .012 * noise(((128, 1),)), tr * .55 + noise(((60, .5), (120, .4))) * .10, 1.5)
# Window glass lit from inside: small leaded panes, brighter in the middle
r = np.hypot(X - .5, Y - .42)
glow = np.clip(1.08 - 1.15 * r, .25, 1) * (.95 + .04 * noise(((5, 1), (9, .6))))
lead = np.minimum(np.abs(((X + Y) * 4) % 1 - .5), np.abs(((X - Y) * 4) % 1 - .5))
glow *= np.where(lead < .035, .45, 1)
Image.fromarray((np.clip(np.stack([glow, glow ** 1.25, glow ** 1.7], -1), 0, 1) * 255).astype("uint8")).resize((256, 256)).save(f"{sys.argv[1]}/window_glow.png", optimize=True)
