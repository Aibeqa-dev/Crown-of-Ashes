"""Work and combat after recordings of real people.

The body, the feet and the hands come from the CMU Graphics Lab motion capture database, in its BVH version
(github.com/una-dinosauria/cmu-mocap). The actors had nothing in their hands, so the tool is laid into the fists
here, and the moments of the blow stay where the game expects them.
Usage: CMU_BVH=folder with 80_71.bvh and the others python3 recorded.py  -> replaces these clips in clips.npz
"""
import os, sys
import numpy as np
from scipy.interpolate import PchipInterpolator
from scipy.ndimage import gaussian_filter1d
from scipy.spatial.transform import Rotation as R
import moves
from moves import BODY, FPS, OFF, STAND, euler, joints, local, lowest, mix, pack, plan, solve, world
from human import unit
from rig import REST
import bvh


class Take(moves.Take):
    """A BVH recording in the shape that `moves` knows."""
    NAMES = {"root": "Hips", "lowerback": "LowerBack", "thorax": "Spine1", "lowerneck": "Neck", "head": "Head",
             **{s + a: side + b for s, side in (("l", "Left"), ("r", "Right")) for a, b in
                (("femur", "UpLeg"), ("tibia", "Leg"), ("foot", "Foot"), ("toes", "ToeBase"), ("clavicle", "Shoulder"),
                 ("humerus", "Arm"), ("radius", "ForeArm"), ("wrist", "Hand"), ("fingers", "FingerBase"))}}

    def __init__(self, key, ahead):
        """ahead: how many degrees the target lies to the left of where the actor faces in the file."""
        names, _, P, M = bvh.load(os.path.join(os.environ["CMU_BVH"], key + ".bvh"))
        self.i = {ours: names.index(theirs) for ours, theirs in self.NAMES.items()}
        T = euler(0, -ahead, 0)
        self.P, self.M = P @ T.T, T @ M
        i = self.i
        length = lambda a, b: np.linalg.norm(self.P[0, i[a]] - self.P[0, i[b]])
        self.leg = (np.linalg.norm(OFF["Shin+"]) + np.linalg.norm(OFF["Foot+"])) / (length("lfemur", "ltibia") + length("ltibia", "lfoot"))
        self.arm = (np.linalg.norm(OFF["Fore+"]) + np.linalg.norm(OFF["Palm+"])) / (length("lhumerus", "lradius") + length("lradius", "lwrist"))

    def at(self, f):
        """Positions and rotations between two frames."""
        a = int(np.clip(np.floor(f), 0, len(self.P) - 2)); u = f - a
        turn = R.from_matrix(self.M[a]); step = (turn.inv() * R.from_matrix(self.M[a + 1])).as_rotvec()
        return self.P[a] * (1 - u) + self.P[a + 1] * u, (turn * R.from_rotvec(step * u)).as_matrix()


def angles(M):
    y, x, z = R.from_matrix(M).as_euler("YXZ", degrees=True)
    return np.array([x, y, z])


def track(keys, T, loop, seconds):
    """Values between hand-set keys. In a loop the last key runs into the first."""
    ts = np.array([k[0] for k in keys], float); vs = np.array([k[1] for k in keys], float)
    if loop:
        ts = np.r_[ts[-2:] - seconds, ts, ts[:2] + seconds]; vs = np.r_[vs[-2:], vs, vs[:2]]
    return PchipInterpolator(ts, vs)(np.clip(T, ts[0], ts[-1]))


def body(take, time, seconds, loop, n):
    """Channels of `moves.solve` for every frame of a clip. time: [(moment of the clip, frame of the recording)]."""
    i = take.i
    T = np.linspace(0, seconds, n)
    ts, fs = np.array(time, float).T
    frames = PchipInterpolator(ts, fs)(T)
    out = []
    start = None
    for f in frames:
        P, M = take.at(f)
        c = {k: np.array(v, float) for k, v in STAND.items()}
        feet = (P[i["lfoot"]] + P[i["rfoot"]]) / 2
        if start is None:
            start = feet * (1, 0, 1)
        pelvis = (P[0] - start) * take.leg
        c["pel"] = pelvis - REST["Pelvis"] * (0, 1, 0)
        hips, spine, chest = M[i["root"]], M[i["lowerback"]], M[i["thorax"]]
        c["pelE"], c["spi"], c["che"] = angles(hips), angles(hips.T @ spine), angles(spine.T @ chest)
        for s, k in (("l", "L"), ("r", "R")):
            ankle = (P[i[s + "foot"]] - start) * take.leg
            toe = P[i[s + "toes"]] - P[i[s + "foot"]]
            c["f" + k] = np.array([ankle[0], ankle[2], np.degrees(np.arctan2(toe[0], toe[2])), ankle[1], 0])
            shoulder, elbow, hand = (P[i[s + b]] for b in ("humerus", "radius", "wrist"))
            fingers = unit(P[i[s + "fingers"]] - hand)
            c["reach" + k] = chest.T @ (hand - shoulder) * take.arm
            line = unit(hand - shoulder); out_ = (elbow - shoulder) - line * ((elbow - shoulder) @ line)
            usual = np.array([.55 if k == "L" else -.55, -.35, -.75])
            c["p" + k] = unit(chest.T @ out_ * 14 + usual * .5)
            c["fore" + k] = unit(hand - elbow)
        out.append(c)
    return T, out


def plant(out, floor):
    """A foot that stands in the recording stands here too: it keeps one place instead of trembling or sliding."""
    for k in "LR":
        f = np.array([c["f" + k] for c in out])
        lift = np.clip(f[:, 3] - f[:, 3].min() - .012, 0, None)
        down = lift < .015
        a = 0
        while a < len(f):
            b = a
            while b < len(f) and down[b] == down[a]:
                b += 1
            if down[a]:
                f[a:b, :3] = f[a:b, :3].mean(0)
            a = b
        for q in range(3):
            f[:, q] = gaussian_filter1d(f[:, q], .8, mode="nearest")
        # A lifted heel is a foot on its toes. Small lifts are that, large ones are steps.
        f[:, 4] = np.clip(lift / .12, 0, 1) * 22 * floor
        f[:, 3] = np.where(lift > .05, lift - .05, 0)
        for c, v in zip(out, f):
            c["f" + k] = v


def ring(out, share=.3):
    """Closes a loop: the last part of the clip glides into its first frame."""
    n = len(out) - 1
    for k in out[0]:
        v = np.array([c[k] for c in out], float)
        gap = v[0] - v[n]
        w = np.clip((np.arange(n + 1) / n - (1 - share)) / share, 0, 1); w = w * w * (3 - 2 * w)
        for c, x, u in zip(out, v, w):
            c[k] = x + gap * u


def ends(out, T, a, b, seconds, guard):
    """A single move starts and ends in the same stance as before, so it joins the other clips."""
    for c, t in zip(out, T):
        u = max(1 - t / a if a else 0, 1 - (seconds - t) / b if b else 0, 0); u = u * u * (3 - 2 * u)
        for k, v in guard.items():
            if k in c:
                c[k] = np.asarray(c[k], float) * (1 - u) + np.asarray(v, float) * u


def lay(out, T, tracks, loop, seconds, add=False):
    """Channels set by hand over the recording, or added to it."""
    for k, keys in tracks.items():
        for c, v in zip(out, track(keys, T, loop, seconds)):
            c[k] = np.asarray(c[k], float) + v if add else v


def finish(out, tool, T, seconds, loop, two, rest=None, left=None):
    """Lays the tool into the fists and solves the limbs."""
    axis, edge = (track([(t, k[j]) for t, k in tool], T, loop, seconds) for j in (0, 1))
    for c, a, e in zip(out, axis, edge):
        G = {"Pelvis": euler(*c["pelE"])}
        G["Chest"] = G["Pelvis"] @ euler(*c["spi"]) @ euler(*c["che"])
        G["Spine"] = G["Pelvis"] @ euler(*c["spi"])
        pel = REST["Pelvis"] + c["pel"]
        at = pel + G["Pelvis"] @ OFF["Spine"] + G["Spine"] @ OFF["Chest"]
        for s, k in (("-", "R"), ("+", "L")):
            shoulder = at + G["Chest"] @ (OFF["Clav" + s] + OFF["Arm" + s])
            if "fix" + k not in c:
                c["h" + k] = shoulder + G["Chest"] @ c["reach" + k] + c["fore" + k] * .055
        c["aR"], c["eR"] = unit(a), unit(e)
        if two:
            c["grip"], c["along"] = np.array([1.]), np.array([two])
            # Both hands hold one shaft. Where the left one cannot reach it, or would fold into the shoulder, the shaft moves.
            shoulder = at + G["Chest"] @ (OFF["Clav+"] + OFF["Arm+"])
            most = np.linalg.norm(OFF["Fore+"]) + np.linalg.norm(OFF["Palm+"]) - .012
            way = c["hR"] + c["aR"] * two - shoulder
            far = np.linalg.norm(way)
            c["hR"] = c["hR"] + unit(way) * (np.clip(far, .36, most) - far)
        else:
            c["aL"] = unit(G["Chest"] @ np.array([-.35, .75, .55])); c["eL"] = unit(G["Chest"] @ np.array([-.2, -.5, .8]))
    if two:
        smooth(out, ("hR",), .7)
    if rest:
        pose, start, end = rest
        ends(out, T, start, end, seconds, {k: pose[k] for k in ("hR", "hL", "aL", "eL")})
    if left:
        lay(out, T, left, loop, seconds)
    return spare(out, seconds, loop)


def spare(out, seconds, loop):
    """Poses from channels that already say where the hands are."""
    need = [{} for _ in out]
    for c, r in zip(out, need):
        solve(c, r)
    rolls = {s: plan([r[s] for r in need], OFF["Palm" + s], loop) for s in "+-"}
    poses, pels = zip(*[solve(c, {s: rolls[s][f] for s in "+-"}) for f, c in enumerate(out)])
    return list(poses), np.array(pels), seconds


def smooth(out, keys, width):
    for k in keys:
        v = gaussian_filter1d(np.array([c[k] for c in out], float), width, axis=0, mode="nearest")
        for c, x in zip(out, v):
            c[k] = x


def height(out, want):
    """The recording's floor is not ours: the pelvis keeps the mean height that fits the legs."""
    top = max(c["pel"][1] for c in out)
    for c in out:
        c["pel"] = c["pel"] + (0, want - top, 0)


def build():
    clips = {}
    # Mining: both hands swing the pick from behind the head, the back bends after them.
    take = Take("80_71", 0)
    S, n = 1.66, 51
    T, c = body(take, [(0, 160.5), (.34, 169), (.66, 177.5), (.78, 181), (.86, 184.5), (1.0, 187), (1.3, 190.5), (1.66, 192.5)], S, True, n)
    height(c, -.005); plant(c, 1); ring(c, .25); smooth(c, ("reachR", "reachL", "pR", "pL"), .6)
    lay(c, T, {"pel": [(0, (0, -.03, 0)), (.62, (0, 0, -.02)), (.86, (0, -.07, -.05)), (1.0, (0, -.085, -.055)), (1.3, (0, -.05, -.02))],
               "pelE": [(0, (6, 0, 0)), (.62, (-2, 0, 0)), (.86, (14, 0, 0)), (1.0, (16, 0, 0)), (1.3, (11, 0, 0))],
               "che": [(0, (3, 0, 0)), (.66, (-3, 0, 0)), (.90, (7, 0, 0)), (1.04, (9, 0, 0)), (1.35, (6, 0, 0))]}, True, S, True)
    lay(c, T, {"reachR": [(0, (0, 0, 0)), (.28, (0, 0, 0)), (.50, (.05, .15, .03)), (.68, (.04, .12, .03)), (.86, (0, .07, .02)), (1.0, (0, .13, .03)), (1.3, (0, .08, 0))]}, True, S, True)
    lay(c, T, {"fL": [(0, (.13, .15, 10, 0, 0))], "fR": [(0, (-.14, -.12, -28, 0, 2)), (.64, (-.14, -.12, -28, 0, 4)), (.88, (-.14, -.12, -22, 0, 16)), (1.1, (-.14, -.12, -23, 0, 13)), (1.4, (-.14, -.12, -28, 0, 3))]}, True, S)
    lay(c, T, {"pR": [(0, (-.85, -.4, -.3)), (.34, (-.9, -.3, -.2)), (.58, (-.85, .1, .35)), (.72, (-.85, .1, .3)), (.90, (-.9, -.2, -.3))],
               "pL": [(0, (.85, -.4, -.3)), (.34, (.9, -.3, -.1)), (.58, (.85, .1, .35)), (.72, (.85, .1, .3)), (.90, (.9, -.2, -.3))]}, True, S)
    clips["Mine"] = finish(c, [(0, ((.04, .35, .93), (0, -.93, .35))), (.34, ((-.10, .93, .05), (.1, 0, .99))), (.64, ((-.08, .60, -.80), (0, .8, .6))), (.77, ((0, .95, .15), (0, -.1, .95))),
                               (.86, ((.02, -.08, .99), (0, -.99, -.08))), (1.0, ((.02, -.13, .99), (0, -.99, -.13))), (1.3, ((.03, .02, .99), (0, -.99, .05)))], T, S, True, -.25)
    # Hammering: the recorded man leans over the work and taps. The stance and its sway are his, the swing is wider,
    # since his few centimetres cannot be seen from the height of the camera.
    take = Take("62_07", 62)
    S, n = 1.08, 33
    T, c = body(take, [(0, 110), (1.08, 142)], S, True, n)
    for k in ("pelE", "spi", "che"):
        for q in c:
            q[k] = q[k] * .8
    height(c, -.02); plant(c, 0); ring(c, .5)
    for q in c:
        q["fL"][4] = q["fR"][4] = 0
    smooth(c, ("pel", "pelE", "spi", "che"), 1.5)
    lay(c, T, {"che": [(0, (0, 0, 0)), (.27, (-5, -9, 2)), (.47, (4, 6, -1)), (.64, (1, 2, 0))], "spi": [(0, (0, 0, 0)), (.24, (-3, -5, 1)), (.45, (3, 3, 0)), (.62, (1, 1, 0))],
               "pel": [(0, (0, 0, 0)), (.24, (-.012, .008, -.012)), (.45, (.008, -.014, .012)), (.66, (0, -.004, .003))]}, True, S, True)
    clips["Build"] = finish(c, [(0, ((.10, .66, .74), (.1, -.74, .66))), (.20, ((.0, .95, .25), (.1, -.25, .95))), (.32, ((-.10, .86, -.50), (.05, .5, .86))), (.385, ((-.04, .98, .0), (.05, 0, .99))), (.44, ((.10, .14, .98), (.05, -.98, .14))),
                                (.53, ((.10, .42, .90), (.05, -.90, .42))), (.63, ((.10, .30, .94), (.05, -.94, .30))), (.80, ((.10, .55, .83), (.05, -.83, .55)))], T, S, True, 0,
                            left={"hR": [(0, (-.14, 1.09, .36)), (.20, (-.22, 1.24, .25)), (.32, (-.26, 1.34, .15)), (.385, (-.18, 1.26, .30)), (.44, (-.05, 1.03, .45)), (.53, (-.07, 1.075, .43)), (.63, (-.07, 1.05, .43)), (.80, (-.10, 1.06, .40))],
                                  "hL": [(0, (.12, .98, .38)), (.44, (.12, .972, .385)), (.70, (.122, .982, .378))], "aL": [(0, (-.6, .4, .6))], "eL": [(0, (0, -.7, .6))],
                                  "pR": [(0, (-.8, -.6, -.2)), (.32, (-.9, -.35, -.3)), (.44, (-.7, -.7, -.2))], "pL": [(0, (.8, -.6, -.2))], "hea": [(0, (14, 4, 0)), (.44, (17, 3, 0))]})
    # A blow with a one-handed weapon: weight back, hips first, then chest, then arm, and the weapon runs out to the left.
    guard = {"pel": (0, -.045, .01), "pelE": (5, -10, 0), "spi": (5, -4, 0), "che": (6, -6, 0), "hR": (-.20, 1.00, .30), "hL": (.20, 1.06, .28), "aL": (-.35, .75, .55), "eL": (-.2, -.5, .8),
             "pR": (-.75, -.6, -.3), "pL": (.75, -.6, -.3), "hea": (0, 0, 0)}
    take = Take("02_08", 0)
    S, n = .86, 27
    T, c = body(take, [(0, 42), (.16, 48), (.25, 53.5), (.33, 59.5), (.43, 65), (.54, 70), (.86, 75)], S, False, n)
    mid = np.mean([q["pel"] for q in c], 0)
    for q in c:
        q["pelE"] = q["pelE"] * (1, .62, 1) + (3, 8, 0)
        q["pel"] = (q["pel"] - mid) * (.8, 1, .8)
    lay(c, T, {"pel": [(0, (-.01, -.05, .0)), (.16, (-.02, -.05, -.05)), (.33, (.01, -.085, .11)), (.45, (.02, -.095, .125)), (.86, (0, -.05, .02))],
               "pelE": [(0, (0, 0, 0)), (.33, (8, 3, 0)), (.45, (10, 10, 0)), (.86, (0, 0, 0))], "che": [(0, (0, 0, 0)), (.16, (-4, -6, 3)), (.36, (5, 4, -3)), (.50, (7, 10, -4)), (.86, (0, 0, 0))]}, False, S, True)
    # The recorded cut is level. Raised at the start and lowered at the end it comes down on the enemy.
    lay(c, T, {"reachR": [(0, (0, .05, 0)), (.17, (.08, .36, -.02)), (.25, (.04, .25, 0)), (.33, (.0, -.08, .02)), (.43, (0, -.40, -.06)), (.54, (0, -.46, -.08)), (.86, (0, -.2, 0))],
               "reachL": [(0, (0, 0, 0)), (.22, (0, 0, 0)), (.38, (.10, -.34, -.14)), (.58, (.08, -.36, -.16)), (.86, (0, 0, 0))]}, False, S, True)
    lay(c, T, {"fL": [(0, (.13, .16, 8, 0, 0)), (.15, (.13, .16, 8, 0, 4)), (.24, (.13, .25, 8, .045, 0)), (.32, (.13, .34, 6, 0, 0)), (.55, (.13, .34, 6, 0, 0)), (.68, (.13, .25, 7, .03, 0)), (.80, (.13, .16, 8, 0, 0)), (.86, (.13, .16, 8, 0, 0))],
               "fR": [(0, (-.14, -.14, -30, 0, 0)), (.18, (-.14, -.14, -30, 0, 0)), (.33, (-.14, -.13, -22, 0, 24)), (.50, (-.14, -.13, -18, 0, 28)), (.80, (-.14, -.14, -30, 0, 0)), (.86, (-.14, -.14, -30, 0, 0))]}, False, S)
    ends(c, T, .17, .34, S, {k: guard[k] for k in ("pel", "pelE", "spi", "che", "pR", "pL")})
    clips["Attack"] = finish(c, [(0, ((.12, .80, .58), (.1, -.55, .8))), (.16, ((-.25, .70, -.66), (-.1, .7, .7))), (.25, ((-.42, .62, .15), (.2, 0, .97))), (.33, ((-.06, .14, .99), (.7, -.7, .1))),
                                 (.43, ((.78, -.24, .58), (.4, -.75, -.6))), (.54, ((.88, -.20, .36), (.4, -.75, -.6))), (.70, ((.45, .45, .70), (.35, -.8, .2))), (.86, ((.12, .80, .58), (.1, -.55, .8)))],
                             T, S, False, 0, (guard, .17, .34))
    # Waiting behind the shield: the small sway and the breathing of a man standing ready.
    shield = {"pel": (0, -.10, .0), "pelE": (8, -26, 0), "spi": (8, -4, 0), "che": (9, -4, 0), "hea": (4, 4, 0), "hL": (.12, 1.15, .46), "aL": (-.55, .80, .10), "eL": (-.5, -.4, .75), "pL": (.55, -.8, -.1),
              "hR": (-.31, 1.03, .12), "aR": (.12, .72, .68), "eR": (.1, -.7, .7), "pR": (-.5, -.6, -.6), "fL": (.13, .20, 4, 0, 0), "fR": (-.15, -.17, -42, 0, 0)}
    take = Take("77_03", -88)
    S, n = 1.65, 51
    T, c = body(take, [(0, 60), (1.65, 110)], S, True, n)
    ring(c, .5)
    for k in ("pel", "pelE", "spi", "che"):
        v = np.array([q[k] for q in c]); v = gaussian_filter1d(v - v.mean(0), 2, axis=0, mode="wrap")
        most = {"pel": .014}.get(k, 2.2)
        v = v * min(1.5, most / max(np.abs(v).max(), 1e-6))
        for q, x in zip(c, v):
            q[k] = np.array(shield[k], float) + x
            if k == "pel":
                q["sway"] = x
    for q in c:
        for k, v in shield.items():
            if k not in ("pel", "pelE", "spi", "che"):
                q[k] = np.array(v, float)
        for k in ("hL", "hR"):
            q[k] = q[k] + q["sway"] * 1.1
        del q["sway"]
    clips["Block"] = spare(c, S, True)
    # A hit runs through the body: the chest gives first, then hips and head, the arms come last and the foot catches it.
    T = np.linspace(0, .59, 19)
    c = [{k: np.array(v, float) for k, v in STAND.items()} for _ in T]
    zero = lambda k: STAND[k]
    lay(c, T, {"che": [(0, zero("che")), (.07, (20, 10, 5)), (.20, (9, 5, 2)), (.36, (1, -1, 0)), (.59, zero("che"))], "spi": [(0, zero("spi")), (.09, (17, 7, 3)), (.24, (9, 4, 1)), (.42, (1, 0, 0)), (.59, zero("spi"))],
               "pelE": [(0, (0, 0, 0)), (.11, (-11, 9, 0)), (.27, (-5, 5, 0)), (.45, (1, 1, 0)), (.59, (0, 0, 0))], "pel": [(0, (0, 0, 0)), (.12, (0, -.045, -.075)), (.26, (.005, -.07, -.10)), (.44, (0, -.025, -.04)), (.59, (0, 0, 0))],
               "hea": [(0, (0, 0, 0)), (.05, (-6, 2, 0)), (.13, (18, -9, 6)), (.28, (8, -4, 2)), (.42, (-2, 0, 0)), (.59, (0, 0, 0))],
               "hR": [(0, zero("hR")), (.06, (-.30, .90, .17)), (.16, (-.29, 1.08, .29)), (.30, (-.33, .99, .22)), (.45, (-.31, .85, .11)), (.59, zero("hR"))],
               "hL": [(0, zero("hL")), (.07, (.30, .90, .17)), (.18, (.23, 1.07, .30)), (.33, (.30, .99, .22)), (.47, (.31, .85, .11)), (.59, zero("hL"))],
               "aR": [(0, zero("aR")), (.16, (.4, .6, .6)), (.35, (.15, .3, .9)), (.59, zero("aR"))], "aL": [(0, zero("aL")), (.18, (-.4, .6, .6)), (.35, (-.15, .3, .9)), (.59, zero("aL"))],
               "fR": [(0, zero("fR")), (.06, (-.115, -.04, -9, .01, 8)), (.13, (-.125, -.12, -16, .035, 3)), (.21, (-.14, -.19, -22, 0, 0)), (.38, (-.14, -.19, -22, 0, 0)), (.48, (-.13, -.10, -14, .02, 0)), (.57, zero("fR")), (.59, zero("fR"))]}, False, .59)
    clips["Hit"] = spare(c, .59, False)
    # Death: a man whose legs were pulled from under him. From the ground on he lies as he always did.
    S, n = 1.56, 48
    take = Take("90_18", 0)
    T, c = body(take, [(0, 13), (.16, 17.5), (.48, 24), (.80, 30), (.95, 32.5), (1.56, 40)], S, False, n)
    first = c[0]["pel"].copy()
    for q in c:
        q["pel"] = (q["pel"] - first) * (1, 1, .55)
        for k, (x, _) in {"R": (-1, 0), "L": (1, 0)}.items():
            q["h" + k] = REST["Chest"] + q["pel"]            # replaced below
    lying = {"pel": (.03, -.73, -.39), "pelE": (-90, 9, 5), "spi": (0, 0, 0), "che": (0, 0, 0)}
    ends(c, T, .12, .01, S, {k: STAND[k] for k in ("pel", "pelE", "spi", "che")})
    for q, t in zip(c, T):
        u = np.clip((t - .55) / .40, 0, 1); u = u * u * (3 - 2 * u)
        for k, v in lying.items():
            q[k] = q[k] * (1 - u) + np.array(v, float) * u
        q["hea"] = np.array(STAND["hea"], float); q["pR"], q["pL"] = (np.array(STAND[k], float) for k in ("pR", "pL"))
    lay(c, T, {"pel": [(0, (0, 0, 0)), (.93, (0, 0, 0)), (1.03, (0, .018, 0)), (1.14, (0, 0, 0)), (1.56, (0, 0, 0))], "pelE": [(0, (0, 0, 0)), (.95, (0, 0, 0)), (1.05, (3, 0, 0)), (1.2, (0, 0, 0)), (1.56, (0, 0, 0))]}, False, S, True)
    lay(c, T, {"hea": [(0, (0, 0, 0)), (.16, (12, 0, 0)), (.50, (6, 0, 0)), (.80, (-50, 6, 0)), (.97, (-84, 10, 0)), (1.08, (-77, 15, 0)), (1.25, (-86, 24, 0)), (1.56, (-86, 24, 0))],
               "hR": [(0, STAND["hR"]), (.20, (-.40, 1.05, .30)), (.48, (-.52, .86, .05)), (.78, (-.56, .26, -.46)), (.93, (-.60, .07, -.60)), (1.04, (-.60, .11, -.61)), (1.16, (-.60, .07, -.62)), (1.56, (-.60, .07, -.62))],
               "hL": [(0, STAND["hL"]), (.17, (.37, 1.10, .32)), (.46, (.52, .92, .08)), (.80, (.55, .24, -.42)), (.97, (.58, .07, -.51)), (1.08, (.58, .10, -.515)), (1.2, (.58, .07, -.52)), (1.56, (.58, .07, -.52))],
               "aR": [(0, STAND["aR"]), (.95, (-.6, .1, -.6)), (1.56, (-.6, .1, -.6))], "aL": [(0, STAND["aL"]), (.95, (.6, .1, -.6)), (1.56, (.6, .1, -.6))],
               "fL": [(0, STAND["fL"]), (.14, (.115, .03, 8, 0, 0)), (.34, (.12, .16, 10, .05, -6)), (.55, (.13, .25, 12, .03, -14)), (.78, (.15, .30, 16, .01, -16)), (1.0, (.17, .345, 22, -.02, -30)), (1.25, (.17, .345, 24, -.03, -36)), (1.56, (.17, .345, 24, -.03, -36))],
               "fR": [(0, STAND["fR"]), (.20, (-.115, -.03, -8, 0, 0)), (.42, (-.14, .10, -14, .05, -4)), (.60, (-.16, .21, -20, .02, -12)), (.80, (-.17, .25, -23, .01, -14)), (1.04, (-.19, .305, -30, -.02, -28)), (1.28, (-.19, .31, -34, -.03, -34)), (1.56, (-.19, .31, -34, -.03, -34))]}, False, S)
    clips["Death"] = spare(c, S, False)
    return clips


if __name__ == "__main__":
    path = sys.argv[1] if len(sys.argv) > 1 else os.path.join(moves.HERE, "clips.npz")
    made = build()
    pack(made, path, np.load(os.path.join(moves.HERE, "clips.npz")))
    for name, (poses, pel, seconds) in made.items():
        print(name, len(poses), seconds, pel.round(3)[::8].tolist())
