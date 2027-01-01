"""Clips of the game skeleton.

Standing, walking and running are recordings of real people from the CMU Graphics Lab motion capture
database, in the version fitted by DeepMind (dm_control, file cmu_2020_dfe3e9e0.h5). Work and combat are
choreographed here: key poses for the body, the feet and the tool, solved with inverse kinematics.
Usage: CMU_MOCAP=.../cmu_2020_dfe3e9e0.h5 python3 moves.py  -> clips.npz
       python3 moves.py leaders  -> only the moves of the barbarian leaders
"""
import os, sys
import numpy as np
from scipy.interpolate import PchipInterpolator, CubicSpline
from scipy.spatial.transform import Rotation as R
from rig import REST, ORDER, PARENT, game
from human import unit, SKIRT, CLOAK

HERE = os.path.dirname(os.path.abspath(__file__))
BODY = [b for b in ORDER if not b.startswith(("Skirt", "Cloak"))]
KIDS = {b: [c for c in BODY if PARENT.get(c) == b] for b in BODY}
OFF = {b: REST[b] - REST[PARENT[b]] for b in BODY if b != "Root"}
FPS = 30


def euler(x=0, y=0, z=0):
    return R.from_euler("YXZ", [y, x, z], degrees=True).as_matrix()


def frame(d, h):
    """Orthonormal frame with d on its second axis and the hinge h on its first."""
    d = unit(d); h = unit(h - d * (h @ d))
    return np.stack([h, d, np.cross(h, d)], 1)


def between(a, b):
    a, b = unit(a), unit(b)
    v, c = np.cross(a, b), a @ b
    if c < -.9999:
        return R.from_rotvec(np.pi * unit(np.cross(a, (1, 0, 0)) + 1e-9)).as_matrix()
    K = np.array([[0, -v[2], v[1]], [v[2], 0, -v[0]], [-v[1], v[0], 0]])
    return np.eye(3) + K + K @ K / (1 + c)


def joints(G, pelvis):
    P = {"Root": np.zeros(3), "Pelvis": np.asarray(pelvis, float)}
    for b in BODY[2:]:
        P[b] = P[PARENT[b]] + G[PARENT[b]] @ OFF[b]
    return P


def limb(G, P, up, low, end, target, pole):
    """Turns a two-bone limb so that its end reaches the target. The middle joint bends toward the pole."""
    a = P[up]
    u, l = OFF[low], OFF[end]
    U, L = np.linalg.norm(u), np.linalg.norm(l)
    v = np.asarray(target, float) - a
    n = np.clip(np.linalg.norm(v), abs(U - L) + .02, (U + L) * .995)
    d = unit(v)
    pole = np.asarray(pole, float); pole = unit(pole - d * (pole @ d))
    x = (n * n + U * U - L * L) / (2 * n)
    mid = d * x + pole * np.sqrt(max(0, U * U - x * x))
    # The hinge is the axis across the limb. It stays where the drafting pose has it.
    hinge = np.cross(d, pole) if up.startswith("Thigh") else np.cross(pole, d)
    if up.startswith("Thigh"):
        rest = np.array([1., 0, 0])
        hinge = np.cross(pole, d) * -1
        hinge = hinge if hinge @ G["Pelvis"][:, 0] > 0 else -hinge
    else:
        # The forearm folds forward, so both hinges run to the right. Against a hinge to the left
        # the arm turns half around itself and the shoulder collapses.
        hinge = np.cross(pole, d)
        rest = np.cross(u, l)
    G[up] = frame(mid, hinge) @ frame(u, rest).T
    G[low] = frame(d * n - mid, hinge) @ frame(l, rest).T


ROLLS = np.radians(np.arange(-120, 121, 3))


def grip(hand):
    """A wrist bends about 70 degrees; past that the grip gives way."""
    q = R.from_matrix(hand).as_rotvec()
    return R.from_rotvec(q * min(1, 1.5 / max(np.linalg.norm(q), 1e-6)))


def plan(hands, axis, loop=False):
    """Turns of the forearm around itself, so that the wrist reaches the grip in every frame.
    The whole move is weighed at once: a turn costs little, a sudden one a lot, or the hand would flip over."""
    n = len(hands)
    hands = list(hands) * 3 if loop else hands
    turns = np.array([R.from_rotvec(unit(axis) * a).as_matrix() for a in ROLLS])
    bend = np.arccos(np.clip((np.einsum("aij,fij->fa", turns, np.array(hands)) - 1) / 2, -1, 1))
    cost = 3 * np.maximum(0, bend - 1.5) + .05 * np.abs(ROLLS)
    wrist = np.array([[grip(t.T @ h).as_quat() for t in turns] for h in hands])
    best, back = cost[0], []
    for c, a, b in zip(cost[1:], wrist, wrist[1:]):
        flip = 2 * np.arccos(np.clip(np.abs(b @ a.T), 0, 1))
        way = best[None] + 2 * (ROLLS[:, None] - ROLLS[None]) ** 2 + 3 * flip ** 2
        back.append(way.argmin(1))
        best = way.min(1) + c
    k = [int(best.argmin())]
    for b in back[::-1]:
        k.append(int(b[k[-1]]))
    k = k[::-1]
    return ROLLS[k[n:2 * n] if loop else k]


# -- recordings -----------------------------------------------------------
class Take:
    BODIES = "root lfemur ltibia lfoot ltoes rhipjoint rfemur rtibia rfoot rtoes lowerback upperback thorax lowerneck upperneck head face lclavicle lhumerus lradius lwrist lhand lfingers lthumb rclavicle rhumerus rradius rwrist rhand rfingers rthumb".split()

    def __init__(self, key, start, end):
        import h5py
        w = h5py.File(os.environ["CMU_MOCAP"], "r")["CMU_" + key]["walkers/walker_0"]
        turn = np.array([[1, 0, 0], [0, 0, 1], [0, -1, 0.]])       # z up -> y up
        P = w["body_positions"][:].T.reshape(-1, 31, 3)[start:end] @ turn.T
        Q = w["body_quaternions"][:].T.reshape(-1, 31, 4)[start:end]
        M = R.from_quat(Q[..., [1, 2, 3, 0]].reshape(-1, 4)).as_matrix().reshape(len(P), 31, 3, 3)
        self.M = turn @ M
        self.P = P
        self.i = {b: k for k, b in enumerate(self.BODIES)}
        # Face +Z on average.
        side = (P[:, self.i["lfemur"]] - P[:, self.i["rfemur"]]).mean(0)
        travel = P[-1, 0] - P[0, 0]
        ahead = travel if np.linalg.norm(travel[[0, 2]]) > .8 else np.cross(side, (0, 1, 0))
        a = np.arctan2(ahead[0], ahead[2])
        T = euler(0, -np.degrees(a), 0)
        self.M, self.P = T @ self.M, self.P @ T.T

    def pose(self, f):
        """Global rotations of the game bones for one frame."""
        M, P, i = self.M[f], self.P[f], self.i
        G = {"Root": np.eye(3)}
        for b, c in (("Pelvis", "root"), ("Spine", "lowerback"), ("Chest", "thorax"), ("Neck", "lowerneck"), ("Head", "head")):
            G[b] = M[i[c]]
        for s, c in (("+", "l"), ("-", "r")):
            x = M[i["thorax"]]
            v = x.T @ (P[i[c + "humerus"]] - P[i[c + "clavicle"]])
            rest = np.array([.18 * (1 if s == "+" else -1), .09, .011])
            G["Clav" + s] = x @ between(rest, v)
            for ours, up, low, end in ((("Thigh", "Shin", "Foot"), "femur", "tibia", "foot"), (("Arm", "Fore", "Palm"), "humerus", "radius", "wrist")):
                d1, d2 = P[i[c + low]] - P[i[c + up]], P[i[c + end]] - P[i[c + low]]
                h = np.cross(d2, d1) if ours[0] == "Thigh" else np.cross(d1, d2)
                h = -h if ours[0] == "Arm" else h
                # A nearly straight limb has no clear hinge, so blend with the side axis of its parent.
                side = (G["Pelvis"] if ours[0] == "Thigh" else x)[:, 0]
                h = unit(h) * min(1, np.linalg.norm(h) / .02) * (1 if h @ side > 0 or ours[0] == "Arm" else -1) + side * .35
                for bone, d, e in ((ours[0], d1, ours[1]), (ours[1], d2, ours[2])):
                    G[bone + s] = frame(d, h) @ frame(OFF[e + s], np.array([1., 0, 0])).T
            toe = P[i[c + "toes"]] - P[i[c + "foot"]]
            fwd = unit(toe)
            knee = G["Shin" + s][:, 0]
            G["Foot" + s] = frame(fwd, knee) @ euler(SOLE_TILT) @ frame(np.array([0, -.085, .156]), np.array([1., 0, 0])).T
            G["Toe" + s] = G["Foot" + s].copy()
            G["Palm" + s] = G["Fore" + s] @ euler(0, 0, 0)
        return G


SOLE_TILT = 0          # set by build() so that a standing foot is flat
SOLE = [np.array([0, -.105, -.055]), np.array([0, -.105, .10])]


def lowest(G, P, s=None):
    return min((P["Foot" + k] + G["Foot" + k] @ q)[1] for k in (s or "+-") for q in SOLE)


def local(G):
    return {b: R.from_matrix(G[PARENT[b]].T @ G[b]) for b in BODY if b != "Root"}


def world(q):
    G = {"Root": np.eye(3)}
    for b in BODY[1:]:
        G[b] = G[PARENT[b]] @ q[b].as_matrix()
    return G


SWAP = {b: (b[:-1] + {"+": "-", "-": "+"}[b[-1]] if b[-1] in "+-" else b) for b in BODY}


def mirror(q):
    out = {}
    for b, r in q.items():
        v = r.as_rotvec()
        out[SWAP[b]] = R.from_rotvec(v * (1, -1, -1))
    return out


def mix(a, b, t):
    return {k: a[k] * R.from_rotvec((a[k].inv() * b[k]).as_rotvec() * t) for k in a}


def gait(key, start, end, seconds=None, fps=FPS):
    """One clean cycle: closed, symmetric and in place. Returns clip and ground speed."""
    t = Take(key, start, end)
    i = t.i
    reach = (t.P[:, i["lfoot"]] - t.P[:, i["rfoot"]])[:, 2]
    rises = [k for k in range(1, len(reach)) if reach[k - 1] < 0 <= reach[k]]
    if len(rises) < 2:
        rises = [k for k in range(1, len(reach)) if reach[k - 1] >= 0 > reach[k]]
    a, b = rises[0], rises[1]
    if len(rises) > 2 and rises[2] < len(reach) - 4:
        a, b = rises[1], rises[2]
    n = 32
    leg = np.linalg.norm(OFF["Shin+"]) + np.linalg.norm(OFF["Foot+"])
    k = leg / (.405 + .416)
    poses, pel = [], []
    for f in np.linspace(a, b, n, endpoint=False):
        f0 = int(f); u = f - f0
        poses.append(mix(local(t.pose(f0)), local(t.pose(f0 + 1)), u))
        pel.append(t.P[f0, 0] * (1 - u) + t.P[f0 + 1, 0] * u)
    pel = np.array(pel) * k
    end_pose, end_pel = local(t.pose(b)), t.P[b, 0] * k
    speed = (end_pel - pel[0])[2] / ((b - a) * .03)
    # Spread the difference between the two ends over the cycle.
    err = {q: (end_pose[q].inv() * poses[0][q]).as_rotvec() for q in poses[0]}
    poses = [{q: p[q] * R.from_rotvec(err[q] * (j / n)) for q in p} for j, p in enumerate(poses)]
    pel = pel - np.outer(np.arange(n) / n, end_pel - pel[0])
    pel -= pel.mean(0) * (1, 0, 1)
    poses = [mix(poses[j], mirror(poses[(j + n // 2) % n]), .5) for j in range(n)]
    pel = (pel + np.roll(pel, -n // 2, 0) * (-1, 1, 1)) / 2
    low = []
    for p, q in zip(poses, pel):
        G = world(p); low.append(lowest(G, joints(G, q)))
    return poses, pel, np.array(low), (b - a) * .03, speed


# -- choreography ---------------------------------------------------------
STAND = {
    "pel": (0, 0, 0), "pelE": (0, 0, 0), "spi": (2, 0, 0), "che": (3, 0, 0), "hea": (0, 0, 0),
    "fL": (.115, .03, 8, 0, 0), "fR": (-.115, -.03, -8, 0, 0),              # x, z, yaw, lift, pitch
    "hR": (-.30, .86, .12), "aR": (0, .1, 1), "eR": (0, -1, .1),
    "hL": (.30, .86, .12), "aL": (0, .1, 1), "eL": (0, -1, .1),
    "pR": (-.55, -.35, -.75), "pL": (.55, -.35, -.75),
    "grip": (0,), "along": (-.30,), "loose": (1,),
}


def act(keys, seconds, loop=False, fps=FPS, base=None):
    """keys: [(moment, {channel: value})]. A channel keeps its last value until the next mention."""
    n = int(round(seconds * fps)) + 1
    T = np.linspace(0, seconds, n)
    start = dict(STAND); start.update(base or {})
    ch = {}
    for c, v in start.items():
        ts, vs = [], []
        for t, k in keys:
            if c in k:
                ts.append(t); vs.append(k[c])
        if not ts:
            ch[c] = np.repeat(np.array([v], float), n, 0)
            continue
        if ts[0] > 0:
            ts.insert(0, 0); vs.insert(0, vs[-1] if loop else v)
        if ts[-1] < seconds:
            ts.append(seconds); vs.append(vs[0] if loop else vs[-1])
        vs = np.array(vs, float); ts = np.array(ts, float)
        if len(ts) == 2 and np.allclose(vs[0], vs[1]):
            ch[c] = np.repeat(vs[:1], n, 0)
        elif loop:
            m = len(ts) - 1
            tt = np.r_[ts[-3:-1] - seconds if m > 1 else ts[-2:-1] - seconds, ts, ts[1:3] + seconds if m > 1 else ts[1:2] + seconds]
            vv = np.r_[vs[-3:-1] if m > 1 else vs[-2:-1], vs, vs[1:3] if m > 1 else vs[1:2]]
            keep = np.r_[True, np.diff(tt) > 1e-6]
            ch[c] = PchipInterpolator(tt[keep], vv[keep])(T)
        else:
            ch[c] = PchipInterpolator(ts, vs)(T)
    frames = [{k: v[f] for k, v in ch.items()} for f in range(n)]
    need = [{} for _ in frames]
    for c, r in zip(frames, need):
        solve(c, r)
    rolls = {s: plan([r[s] for r in need], OFF["Palm" + s], loop) for s in "+-"}
    poses, pels = [], []
    for f, c in enumerate(frames):
        poses.append(None); pels.append(None)
        poses[-1], pels[-1] = solve(c, {s: rolls[s][f] for s in "+-"})
    return poses, np.array(pels), seconds


def solve(c, rolls=None):
    """rolls: turns of the forearms. An empty one is filled with what the hands need."""
    G = {"Root": np.eye(3)}
    G["Pelvis"] = euler(*c["pelE"])
    G["Spine"] = G["Pelvis"] @ euler(*c["spi"])
    G["Chest"] = G["Spine"] @ euler(*c["che"])
    # The gaze stays ahead while the body turns and bends under it.
    e = R.from_matrix(G["Chest"]).as_euler("YXZ", degrees=True)
    look = euler(c["hea"][0] + e[1] * .35, c["hea"][1] + e[0] * .30, c["hea"][2] + e[2] * .2)
    q = R.from_matrix(G["Chest"].T @ look).as_rotvec()
    G["Neck"] = G["Chest"] @ R.from_rotvec(q * .45).as_matrix()
    G["Head"] = G["Chest"] @ R.from_rotvec(q).as_matrix()
    pel = REST["Pelvis"] + c["pel"]
    for b in BODY:
        G.setdefault(b, np.eye(3))
    for s in "+-":
        for b in ("Clav", "Arm", "Fore", "Palm"):
            G[b + s] = G["Chest"]
    P = joints(G, pel)
    for s, k, x in (("+", "L", 1), ("-", "R", -1)):
        fx, fz, yaw, lift, pitch = c["f" + k]
        Gf = euler(pitch, yaw, 0)
        ankle = np.array([fx, REST["Foot+"][1] + lift, fz])
        if pitch > 0:                      # up on the toes
            ankle = ankle + np.array([0, .12 * np.sin(np.radians(pitch)), .05 * (1 - np.cos(np.radians(pitch)))])
        fwd = euler(0, yaw * .8, 0) @ np.array([0, 0, 1.])
        limb(G, P, "Thigh" + s, "Shin" + s, "Foot" + s, ankle, fwd + (0, .1, 0))
        G["Foot" + s] = Gf
        G["Toe" + s] = euler(0, yaw, 0) if pitch > 0 else Gf
    hands = {}
    for s, k in (("-", "R"), ("+", "L")):
        a = unit(c["a" + k]); e_ = np.asarray(c["e" + k], float); e_ = unit(e_ - a * (e_ @ a))
        pos = np.asarray(c["h" + k], float)
        if k == "L":
            g = float(c["grip"][0])
            if g > 0:
                ar, er, pr = hands["-"][1], hands["-"][2], hands["-"][0]
                pos = pos * (1 - g) + (pr + ar * float(c["along"][0])) * g
                a = unit(a * (1 - g) + ar * g); e_ = unit(e_ * (1 - g) + er * g)
        hands[s] = (pos, a, e_)
    for s, k, x in (("-", "R", -1), ("+", "L", 1)):
        pos, a, e_ = hands[s]
        # Fist: the shaft leaves on the thumb side, the edge points away from the knuckles.
        Gp = np.stack([np.cross(-e_, a), -e_, a], 1)
        shoulder = P["Clav" + s] + G["Chest"] @ OFF["Arm" + s]
        v = G["Chest"].T @ (pos - shoulder)
        reach = np.linalg.norm(v)
        lift = np.clip((v[1] / reach + .35) * 26, -4, 30)
        ahead = np.clip(v[2] / reach * 20 + max(0, reach - .44) * 90, -14, 30)
        G["Clav" + s] = G["Chest"] @ euler(0, -x * ahead, x * lift)
        P["Arm" + s] = P["Clav" + s] + G["Clav" + s] @ OFF["Arm" + s]
        loose = float(c["loose"][0])
        wrist = pos - Gp @ np.array([0, -.055, 0.]) * 1.0
        limb(G, P, "Arm" + s, "Fore" + s, "Palm" + s, wrist, G["Chest"] @ np.asarray(c["p" + k], float))
        if rolls is None:
            turn = plan([G["Fore" + s].T @ Gp], OFF["Palm" + s])[0]
        elif s in rolls:
            turn = rolls[s]
        else:
            rolls[s], turn = G["Fore" + s].T @ Gp, 0
        G["Fore" + s] = G["Fore" + s] @ R.from_rotvec(unit(OFF["Palm" + s]) * turn).as_matrix()
        G["Palm" + s] = G["Fore" + s] @ grip(G["Fore" + s].T @ Gp).as_matrix()
    return local(G), pel


def close(clip):
    return clip


def build():
    global SOLE_TILT
    clips, info = {}, {}
    still = Take("015_04", 3110, 3240)
    flat = np.mean([still.pose(f)["Foot" + s] @ np.array([0, 0, 1.]) for f in (0, 60, 120) for s in "+-"], 0)
    SOLE_TILT = np.degrees(np.arcsin(flat[1]))
    # Recordings -----------------------------------------------------------
    for name, key, a, b, air in (("Walk", "035_01", 0, 97, False), ("Run", "009_01", 0, 40, True)):
        poses, pel, low, sec, speed = gait(key, a, b)
        pel[:, 1] -= np.percentile(low, 12) if air else 0
        if not air:                                    # one foot is always down
            s = np.r_[low, low, low]; s = np.convolve(s, np.ones(3) / 3, "same")[len(low):2 * len(low)]
            pel[:, 1] -= s
        clips[name] = (poses + poses[:1], np.r_[pel, pel[:1]], sec)
        info[name] = speed
        if name == "Walk":
            hold = solve({k: np.array(v, float) for k, v in {**STAND, "hR": (-.21, .93, .30), "hL": (.21, .93, .30), "aR": (.75, .1, .6), "eR": (-.2, -.9, .5), "aL": (-.75, .1, .6), "eL": (.2, -.9, .5), "pR": (-.8, -.4, -.5), "pL": (.8, -.4, -.5)}.items()})[0]
            carry = []
            for p in poses:
                q = dict(p)
                for s in "+-":
                    for b in ("Clav", "Arm", "Fore", "Palm"):
                        q[b + s] = hold[b + s]
                q["Spine"] = R.from_euler("x", -5, degrees=True) * R.from_rotvec(p["Spine"].as_rotvec() * .5)
                q["Chest"] = R.from_rotvec(p["Chest"].as_rotvec() * .4)
                carry.append(q)
            pc = pel.copy(); pc[:, 1] -= .012
            clips["Carry"] = (carry + carry[:1], np.r_[pc, pc[:1]], sec * 1.06)
            info["Carry"] = speed / 1.06
    # Breathing and shifting weight.
    t = Take("015_04", 3110, 3240)
    n = 41
    raw = [local(t.pose(int(f))) for f in np.linspace(0, len(t.P) - 1, n)]
    q0 = raw[0]
    turn = local(t.pose(0))
    k = (np.linalg.norm(OFF["Shin+"]) + np.linalg.norm(OFF["Foot+"])) / .821
    pel = t.P[np.linspace(0, len(t.P) - 1, n).astype(int), 0] * k
    m = (n - 1)
    back = [mix(raw[j], raw[0], np.sin(np.pi / 2 * np.clip((j / m - .6) / .4, 0, 1)) ** 2) for j in range(n)]
    pel = np.array([pel[j] + (pel[0] - pel[j]) * np.sin(np.pi / 2 * np.clip((j / m - .6) / .4, 0, 1)) ** 2 for j in range(n)])
    pel -= pel.mean(0) * (1, 0, 1)
    low = np.mean([lowest(world(p), joints(world(p), q)) for p, q in zip(back, pel)])
    pel[:, 1] -= low
    clips["Idle"] = (back, pel, 4.0)

    # Work -------------------------------------------------------------------
    two = {"grip": (1,), "along": (-.30,)}
    ready = {"fL": (.13, .15, 10, 0, 0), "fR": (-.14, -.13, -28, 0, 0)}
    clips["Chop"] = act([
        (0, {"pel": (0, -.03, .02), "pelE": (4, -6, 0), "spi": (7, -4, 0), "che": (8, -6, 0), "hR": (-.10, .96, .34), "aR": (.10, .62, .78), "eR": (.55, -.6, .3), "pR": (-.8, -.5, -.3), "pL": (.8, -.5, -.3)}),
        (.40, {"pel": (-.045, -.015, -.05), "pelE": (-2, -30, 2), "spi": (-2, -16, 3), "che": (-3, -24, 5), "hR": (-.30, 1.33, .00), "aR": (-.28, .80, -.53), "eR": (-.2, .5, .85), "pR": (-.9, -.2, -.5), "pL": (.4, -.8, .1), "fL": (.13, .15, 10, 0, 0), "fR": (-.14, -.13, -28, 0, 0)}),
        (.50, {"pel": (-.02, -.03, .00), "pelE": (3, -6, 0), "spi": (5, -14, 2), "che": (6, -20, 3), "hR": (-.25, 1.30, .22), "aR": (-.42, .62, .10), "eR": (.2, .1, .95), "fR": (-.14, -.13, -20, 0, 8)}),
        (.59, {"pel": (.03, -.075, .075), "pelE": (12, 20, -2), "spi": (12, 8, -2), "che": (12, 14, -3), "hR": (-.02, .92, .47), "aR": (.02, .08, .99), "eR": (.85, -.52, 0), "fR": (-.13, -.12, -8, 0, 20)}),
        (.70, {"pel": (.034, -.083, .078), "pelE": (13, 22, -2), "spi": (13, 9, -2), "che": (13, 15, -3), "hR": (.00, .905, .468), "aR": (.05, .06, .99)}),
        (.92, {"pel": (.01, -.055, .03), "pelE": (8, 8, 0), "spi": (9, 2, 0), "che": (10, 3, 0), "hR": (-.05, .93, .38), "aR": (.10, .35, .93), "eR": (.7, -.6, .1), "fR": (-.14, -.13, -20, 0, 6)}),
    ], 1.42, True, base={**two, **ready})
    clips["Mine"] = act([
        (0, {"pel": (0, -.03, 0), "pelE": (5, -4, 0), "spi": (8, -2, 0), "che": (9, -3, 0), "hR": (-.08, .92, .36), "aR": (.04, .45, .89), "eR": (0, -.89, .45), "pR": (-.85, -.4, -.3), "pL": (.85, -.4, -.3)}),
        (.34, {"pel": (-.03, .0, -.03), "pelE": (-3, -14, 0), "spi": (-3, -8, 0), "che": (-4, -8, 2), "hR": (-.21, 1.24, .22), "aR": (-.12, .93, -.30), "eR": (.1, .3, .95)}),
        (.62, {"pel": (-.02, .012, -.055), "pelE": (-9, -10, 0), "spi": (-9, -4, 0), "che": (-11, -3, 0), "hR": (-.10, 1.56, .02), "aR": (.0, .45, -.89), "eR": (0, .89, .45), "pR": (-.85, .1, .35), "pL": (.85, .1, .35), "fL": (.13, .15, 10, 0, 0), "fR": (-.14, -.13, -28, 0, 10), "along": (-.24,)}),
        (.74, {"pel": (0, -.03, .02), "pelE": (5, -2, 0), "spi": (5, -2, 0), "che": (3, -2, 0), "hR": (-.08, 1.50, .30), "aR": (.0, .92, .10), "eR": (0, -.1, .95)}),
        (.85, {"pel": (.01, -.12, .055), "pelE": (20, 4, 0), "spi": (19, 2, 0), "che": (15, 2, 0), "hR": (-.03, .80, .48), "aR": (.02, -.22, .97), "eR": (0, -.97, -.22), "pR": (-.9, -.1, -.3), "pL": (.9, -.1, -.3), "fR": (-.14, -.13, -20, 0, 18), "along": (-.32,)}),
        (.98, {"pel": (.01, -.13, .058), "pelE": (21, 4, 0), "spi": (20, 2, 0), "che": (16, 2, 0), "hR": (-.03, .775, .48), "aR": (.02, -.26, .97), "eR": (0, -.97, -.26)}),
        (1.22, {"pel": (0, -.07, .02), "pelE": (12, 0, 0), "spi": (14, 0, 0), "che": (12, 0, 0), "hR": (-.06, .84, .42), "aR": (.03, .05, .99), "eR": (0, -.99, .05), "fR": (-.14, -.13, -26, 0, 4)}),
    ], 1.66, True, base={**two, **ready})
    clips["Build"] = act([
        (0, {"pel": (.01, -.035, .02), "pelE": (6, -4, 0), "spi": (8, -4, 0), "che": (9, -6, 0), "hea": (10, 3, 0), "hR": (-.13, 1.10, .36), "aR": (.10, .72, .68), "eR": (.1, -.68, .72), "hL": (.13, .98, .36), "aL": (-.6, .4, .6), "eL": (0, -.7, .6), "pR": (-.8, -.6, -.2), "pL": (.8, -.6, -.2)}),
        (.30, {"pel": (-.01, -.025, .0), "pelE": (4, -12, 0), "spi": (5, -8, 0), "che": (5, -12, 2), "hR": (-.25, 1.33, .16), "aR": (-.10, .90, -.42), "eR": (.05, .4, .9)}),
        (.44, {"pel": (.015, -.05, .035), "pelE": (8, 4, 0), "spi": (10, 2, 0), "che": (12, 4, -1), "hR": (-.03, 1.03, .45), "aR": (.12, .16, .98), "eR": (.05, -.98, .16), "hea": (12, 2, 0)}),
        (.54, {"hR": (-.05, 1.06, .43), "aR": (.12, .36, .92), "eR": (.05, -.92, .36)}),
        (.80, {"pel": (.01, -.035, .02), "hR": (-.12, 1.10, .37), "aR": (.10, .70, .70)}),
    ], 1.08, True, base={"fL": (.13, .10, 10, 0, 0), "fR": (-.13, -.09, -16, 0, 0)})
    # Combat -----------------------------------------------------------------
    guard = {"pel": (0, -.045, .01), "pelE": (5, -10, 0), "spi": (5, -4, 0), "che": (6, -6, 0), "hR": (-.20, 1.00, .30), "aR": (.12, .80, .58), "eR": (.1, -.55, .8),
             "hL": (.20, 1.06, .28), "aL": (-.35, .75, .55), "eL": (-.2, -.5, .8), "pR": (-.75, -.6, -.3), "pL": (.75, -.6, -.3), "fL": (.13, .16, 8, 0, 0), "fR": (-.14, -.14, -30, 0, 0)}
    clips["Attack"] = act([
        (0, guard),
        (.17, {"pel": (-.035, -.03, -.045), "pelE": (-1, -34, 1), "spi": (-2, -14, 2), "che": (-4, -20, 4), "hR": (-.33, 1.37, .00), "aR": (-.25, .62, -.74), "eR": (-.1, .75, .65), "hL": (.22, 1.10, .34), "pR": (-.95, -.1, -.4), "fL": (.13, .16, 8, .0, 0)}),
        (.25, {"pel": (0, -.05, .04), "pelE": (5, -4, 0), "spi": (4, -10, 2), "che": (5, -16, 3), "hR": (-.28, 1.36, .22), "aR": (-.38, .66, .15), "eR": (.2, 0, .97), "fL": (.13, .25, 8, .045, 0)}),
        (.33, {"pel": (.015, -.09, .13), "pelE": (13, 16, -2), "spi": (10, 6, -2), "che": (10, 10, -4), "hR": (-.06, 1.10, .60), "aR": (-.02, .12, .99), "eR": (.70, -.70, .1), "hL": (.28, 1.00, .10), "fL": (.13, .34, 6, 0, 0), "fR": (-.14, -.13, -22, 0, 26)}),
        (.43, {"pel": (.03, -.10, .14), "pelE": (15, 34, -2), "spi": (12, 14, -3), "che": (13, 20, -6), "hR": (.22, .84, .47), "aR": (.80, -.25, .55), "eR": (.4, -.75, -.6), "hL": (.31, .96, -.06), "pR": (-.5, -.2, .2)}),
        (.52, {"pel": (.03, -.10, .13), "pelE": (14, 36, -2), "hR": (.25, .82, .42), "aR": (.86, -.28, .42)}),
        (.86, {**guard}),
    ], .86, False, base=guard)
    shield = {"pel": (0, -.10, .0), "pelE": (8, -26, 0), "spi": (8, -4, 0), "che": (9, -4, 0), "hea": (4, 4, 0), "hL": (.12, 1.15, .46), "aL": (-.55, .80, .10), "eL": (-.5, -.4, .75), "pL": (.55, -.8, -.1),
              "hR": (-.31, 1.03, .12), "aR": (.12, .72, .68), "eR": (.1, -.7, .7), "pR": (-.5, -.6, -.6), "fL": (.13, .20, 4, 0, 0), "fR": (-.15, -.17, -42, 0, 0)}
    clips["Block"] = act([(0, shield), (.55, {"pel": (.008, -.108, .006), "hL": (.12, 1.162, .465), "che": (10, -5, 0)}), (1.1, {"pel": (-.004, -.10, -.004), "hL": (.124, 1.145, .455)})], 1.65, True, base=shield)
    clips["Hit"] = act([
        (0, {}),
        (.10, {"pel": (0, -.05, -.07), "pelE": (-10, 8, 0), "spi": (16, 6, 3), "che": (17, 8, 4), "hea": (16, -8, 5), "hR": (-.27, 1.06, .26), "hL": (.20, 1.05, .28), "aR": (.4, .6, .6), "aL": (-.4, .6, .6), "fR": (-.13, -.03, -14, .03, 6)}),
        (.22, {"pel": (0, -.065, -.10), "pelE": (-6, 6, 0), "spi": (10, 4, 2), "che": (12, 4, 2), "fR": (-.14, -.19, -22, 0, 0), "hR": (-.32, 1.00, .22), "hL": (.28, 1.02, .24)}),
        (.40, {"pel": (0, -.03, -.05), "fR": (-.13, -.12, -14, .02, 0)}),
        (.59, {k: STAND[k] for k in ("pel", "pelE", "spi", "che", "hea", "hR", "hL", "aR", "aL", "fR")}),
    ], .59)
    down = {"fL": (.13, .52, 12, .0, 0), "fR": (-.15, .47, -20, 0, 0)}
    clips["Death"] = act([
        (0, {}),
        (.16, {"pel": (0, -.05, -.08), "pelE": (-12, 5, 0), "spi": (12, 0, 0), "che": (14, 0, 0), "hea": (14, 0, 0), "hR": (-.36, 1.12, .20), "hL": (.34, 1.14, .22)}),
        (.48, {"pel": (.02, -.36, -.26), "pelE": (-30, 8, 3), "spi": (14, 0, 0), "che": (12, 0, 0), "hea": (10, 0, 0), "hR": (-.46, .78, -.10), "hL": (.46, .82, -.08), "fL": (.13, .14, 12, 0, -8), "fR": (-.15, .06, -16, 0, -6)}),
        (.78, {"pel": (.03, -.715, -.36), "pelE": (-66, 9, 4), "spi": (5, 0, 0), "che": (3, 0, 0), "hea": (-60, 6, 0), "hR": (-.52, .22, -.52), "hL": (.50, .24, -.46), "fL": (.15, .30, 16, .0, -14), "fR": (-.17, .24, -22, 0, -12)}),
        (.95, {"pel": (.03, -.73, -.38), "pelE": (-90, 9, 5), "spi": (0, 0, 0), "che": (0, 0, 0), "hea": (-84, 10, 0), "hR": (-.60, .07, -.62), "hL": (.58, .07, -.52), "aR": (-.6, .1, -.6), "aL": (.6, .1, -.6), "fL": (.17, .34, 22, -.02, -30), "fR": (-.19, .30, -30, -.02, -28)}),
        (1.08, {"pel": (.03, -.715, -.385), "pelE": (-87, 9, 5), "hea": (-80, 14, 0)}),
        (1.25, {"pel": (.03, -.73, -.39), "pelE": (-90, 9, 5), "hea": (-86, 24, 0), "fL": (.17, .345, 24, -.03, -36), "fR": (-.19, .31, -34, -.03, -34)}),
    ], 1.56)
    aim = {"pelE": (0, -62, 0), "spi": (0, -8, 0), "che": (0, -8, 0), "fL": (.03, .19, -20, 0, 0), "fR": (-.03, -.18, -78, 0, 0), "eL": (0, .05, 1), "aL": (-.10, 1, 0), "aR": (0, .95, .1), "eR": (-.4, 0, .9)}
    clips["Shoot"] = act([
        (0, {**aim, "pel": (0, -.02, 0), "hea": (6, 0, 0), "hL": (.10, 1.10, .50), "hR": (-.05, 1.08, .36), "pL": (.8, -.6, 0), "pR": (-.8, -.1, -.5), "aL": (-.35, .93, .1)}),
        (.15, {"hL": (.04, 1.36, .60), "hR": (.02, 1.35, .46), "hea": (0, 0, 0), "aL": (-.12, 1, 0)}),
        (.42, {"pel": (0, -.03, -.02), "che": (-3, -12, 0), "hL": (.03, 1.375, .615), "hR": (-.045, 1.405, .02), "pR": (-.9, .45, -.5), "aL": (-.10, 1, 0)}),
        (.52, {"hR": (-.045, 1.405, .015), "hL": (.03, 1.375, .615)}),
        (.60, {"che": (-1, -15, 0), "hR": (-.13, 1.40, -.10), "hL": (.035, 1.37, .635)}),
        (1.05, {"pel": (0, -.028, -.015), "hR": (-.14, 1.36, -.09), "hL": (.035, 1.36, .625)}),
        (1.35, {"hR": (-.34, 1.16, .10), "pR": (-.9, -.2, -.5)}),          # past the shoulder, not through it
        (1.8, {"pel": (0, -.02, 0), "che": (0, -8, 0), "hea": (6, 0, 0), "hL": (.10, 1.10, .50), "hR": (-.05, 1.08, .36), "aL": (-.35, .93, .1), "pR": (-.8, -.1, -.5)}),
    ], 1.8, base=aim)
    for name, pitch in (("Walk", 4), ("Carry", 3), ("Run", 3), ("Idle", 3)):
        poses, pel, sec = clips[name]
        clips[name] = (level(poses, pitch), pel, sec)
    return clips, info


def leaders():
    """Moves of the barbarian leaders. Each one shows for a second what is coming, so it can be avoided."""
    clips = {}
    two = {"grip": (1,), "along": (-.32,)}
    ready = {"fL": (.15, .17, 10, 0, 0), "fR": (-.16, -.16, -30, 0, 0)}
    # The weapon goes up slowly, hangs over the head and lands at 1.20 s.
    clips["Slam"] = act([
        (0, {"pel": (0, -.03, 0), "pelE": (5, -6, 0), "spi": (7, -3, 0), "che": (8, -4, 0), "hR": (-.10, .94, .34), "aR": (.06, .50, .86), "eR": (0, -.86, .50), "pR": (-.85, -.4, -.3), "pL": (.85, -.4, -.3)}),
        (.38, {"pel": (-.03, -.02, -.05), "pelE": (-3, -18, 0), "spi": (-3, -10, 0), "che": (-4, -10, 2), "hR": (-.20, 1.28, .20), "aR": (-.12, .94, -.24), "eR": (.1, .25, .95)}),
        (.74, {"pel": (-.02, .012, -.070), "pelE": (-11, -8, 0), "spi": (-10, -3, 0), "che": (-12, -2, 0), "hea": (6, 0, 0), "hR": (-.09, 1.57, .02), "aR": (0, .42, -.90), "eR": (0, .90, .42), "pR": (-.85, .1, .35), "pL": (.85, .1, .35), "fR": (-.16, -.16, -30, 0, 10), "along": (-.25,)}),
        (1.02, {"pel": (-.02, .018, -.080), "pelE": (-13, -8, 0), "spi": (-11, -3, 0), "che": (-13, -2, 0), "hR": (-.09, 1.58, .00), "aR": (0, .34, -.94), "eR": (0, .94, .34)}),
        (1.12, {"pel": (0, -.05, .04), "pelE": (6, -2, 0), "spi": (6, -2, 0), "che": (4, -2, 0), "hR": (-.08, 1.46, .34), "aR": (0, .88, .30), "eR": (0, -.3, .9), "fL": (.15, .27, 10, .03, 0)}),
        (1.20, {"pel": (.01, -.20, .10), "pelE": (25, 3, 0), "spi": (21, 2, 0), "che": (16, 2, 0), "hea": (-8, 0, 0), "hR": (-.03, .68, .52), "aR": (.02, -.34, .94), "eR": (0, -.94, -.34), "pR": (-.9, -.1, -.3), "pL": (.9, -.1, -.3), "fL": (.16, .30, 10, 0, 0), "fR": (-.16, -.16, -24, 0, 22), "along": (-.33,)}),
        (1.52, {"pel": (.01, -.215, .10), "pelE": (27, 3, 0), "spi": (22, 2, 0), "che": (17, 2, 0), "hR": (-.03, .655, .52), "aR": (.02, -.38, .92)}),
        (2.0, {"pel": (0, -.05, .02), "pelE": (9, 0, 0), "spi": (10, 0, 0), "che": (10, 0, 0), "hea": (0, 0, 0), "hR": (-.08, .88, .38), "aR": (.05, .35, .93), "eR": (0, -.93, .35), "fL": (.15, .20, 10, 0, 0), "fR": (-.16, -.16, -28, 0, 4)}),
    ], 2.0, base={**two, **ready})
    # Crouches with the axe drawn back, then leaps at 0.80 s.
    back = {"hR": (-.36, 1.02, -.18), "aR": (-.35, .35, -.87), "eR": (-.3, .85, .4), "pR": (-.9, .2, -.5)}
    clips["Charge"] = act([
        (0, {"pel": (0, -.05, 0), "pelE": (8, -10, 0), "spi": (6, -4, 0), "che": (6, -6, 0), "hR": (-.24, .98, .24), "aR": (.0, .8, .6), "eR": (.1, -.55, .8), "hL": (.22, 1.04, .26)}),
        (.34, {"pel": (-.02, -.19, -.05), "pelE": (24, -34, 0), "spi": (12, -8, 0), "che": (12, -14, 0), "hea": (-16, 4, 0), **back, "hL": (.18, 1.04, .42), "fL": (.15, .24, 8, 0, 0), "fR": (-.16, -.24, -36, 0, 16)}),
        (.70, {"pel": (-.02, -.215, -.07), "pelE": (27, -38, 0), "spi": (13, -9, 0), "che": (13, -16, 0)}),
        (.80, {"pel": (0, -.13, .06), "pelE": (24, -20, 0), "fR": (-.16, -.22, -26, 0, 34)}),
    ], .80, base=ready)
    # Fills the chest, throws the head back and roars from 1.00 s on.
    clips["Howl"] = act([
        (0, {}),
        (.42, {"pel": (0, -.07, .02), "pelE": (14, 0, 0), "spi": (12, 0, 0), "che": (14, 0, 0), "hea": (18, 0, 0), "hR": (-.22, .92, .26), "hL": (.22, .92, .26), "aR": (.3, .1, .9), "aL": (-.3, .1, .9), "fL": (.15, .10, 14, 0, 0), "fR": (-.15, -.10, -22, 0, 0)}),
        (.92, {"pel": (0, -.02, .03), "pelE": (-7, 0, 0), "spi": (-10, 0, 0), "che": (-13, 0, 0), "hea": (-26, 0, 0), "hR": (-.50, 1.13, .06), "hL": (.50, 1.13, .06), "aR": (-.45, .75, .45), "aL": (.45, .75, .45), "eR": (-.4, -.5, .7), "eL": (.4, -.5, .7), "pR": (-.5, -.8, -.4), "pL": (.5, -.8, -.4)}),
        (1.20, {"pel": (0, -.035, .035), "che": (-15, 2, 0), "hea": (-29, 4, 0), "hR": (-.52, 1.15, .05), "hL": (.52, 1.12, .05)}),
        (1.50, {"pel": (0, -.02, .03), "che": (-13, -2, 0), "hea": (-27, -4, 0), "hR": (-.51, 1.12, .06), "hL": (.51, 1.15, .06)}),
        (1.95, {k: STAND[k] for k in ("pel", "pelE", "spi", "che", "hea", "hR", "hL", "aR", "aL", "eR", "eL", "pR", "pL")}),
    ], 1.95)
    # Raises the staff to the sky and strikes the ground with it at 1.30 s.
    clips["Cast"] = act([
        (0, {"hR": (-.34, .98, .34), "aR": (0, 1, .06), "eR": (.35, 0, .94), "pR": (-.41, .88, -.26)}),
        (.45, {"pel": (0, -.01, -.02), "pelE": (-3, 6, 0), "spi": (-4, 3, 0), "che": (-6, 4, 0), "hea": (-10, 0, 0), "hR": (-.25, 1.42, .36), "aR": (.06, .98, .16), "eR": (.59, 0, .81), "pR": (-.53, .85, .07), "hL": (.34, 1.22, .30), "aL": (.2, .7, .6), "eL": (.3, -.4, .8), "pL": (.7, -.7, -.2)}),
        (.85, {"hR": (-.24, 1.48, .38), "aR": (.10, .96, .24), "hL": (.40, 1.30, .26), "hea": (-14, 0, 0), "che": (-8, 6, 0)}),
        (1.16, {"hR": (-.24, 1.49, .38), "aR": (.04, .98, .18), "hL": (.42, 1.32, .24)}),
        (1.30, {"pel": (0, -.075, .05), "pelE": (6, -4, 0), "spi": (5, -2, 0), "che": (4, -4, 0), "hea": (6, 0, 0), "hR": (-.21, 1.11, .48), "aR": (0, .99, .10), "eR": (.99, 0, -.16), "pR": (-.5, .68, -.54), "hL": (.30, 1.04, .46), "aL": (-.2, .3, .9), "eL": (.2, -.9, .3)}),
        (1.62, {"pel": (0, -.08, .05), "hR": (-.21, 1.10, .48)}),
        (2.05, {"pel": (0, -.01, 0), "pelE": (0, 0, 0), "spi": (2, 0, 0), "che": (3, 0, 0), "hea": (0, 0, 0), "hR": (-.34, .98, .34), "eR": (.35, 0, .94), "pR": (-.41, .88, -.26), "hL": (.30, .88, .14), "aL": (0, .1, 1), "eL": (0, -1, .1)}),
    ], 2.05, base={"fL": (.12, .12, 10, 0, 0), "fR": (-.13, -.08, -18, 0, 0)})
    return clips


def level(poses, pitch):
    """Raises the head of a recording to the given mean pitch and keeps its movement."""
    ahead = np.mean([world(q)["Head"][:, 2] for q in poses], 0)
    turn = pitch - np.degrees(np.arctan2(-ahead[1], np.hypot(ahead[0], ahead[2])))
    out = []
    for q in poses:
        G = world(q)
        neck, head = euler(turn * .4, 0, 0) @ G["Neck"], euler(turn, 0, 0) @ G["Head"]
        out.append({**q, "Neck": R.from_matrix(G["Chest"].T @ neck), "Head": R.from_matrix(neck.T @ head)})
    return out


def lift(axis, angle):
    """Turns a hanging bone outward by angle around the given horizontal axis."""
    return R.from_rotvec(np.asarray(axis) * angle)


def drape(q, pel):
    """Cloth joints of one pose: skirts lie over the legs, cloaks hang from the back and rest on the heels."""
    G = world(q); P = joints(G, pel)
    out = {}
    up = np.array([0, 1., 0])
    flat = G["Pelvis"][1, 1] < .5              # on the ground nothing hangs
    down = np.array([0, -1., 0]) if flat else G["Pelvis"].T @ -up
    knee = {s: G["Pelvis"].T @ (P["Shin" + s] - P["Pelvis"]) for s in "+-"}
    ankle = {s: G["Pelvis"].T @ (P["Foot" + s] - P["Pelvis"]) for s in "+-"}
    knee0 = {s: REST["Shin" + s] - REST["Pelvis"] for s in "+-"}
    ankle0 = {s: REST["Foot" + s] - REST["Pelvis"] for s in "+-"}
    top = lambda pts, d: .02 * np.log(sum(np.exp(p @ d / .02) for p in pts.values()))
    for i in range(SKIRT):
        a = i / SKIRT * 2 * np.pi
        d = np.array([np.sin(a), 0, np.cos(a)])
        hang = np.clip(np.arcsin(np.clip(down @ d, -1, 1)), -.12, .35)
        k = top(knee, d) - top(knee0, d)
        t1 = max(np.arctan2(k, .42), hang)
        t2 = max(np.arctan2(top(ankle, d) - top(ankle0, d) - k, .42), hang)
        t1, t2 = np.clip(t1, -.12, 1.45), np.clip(t2, -.25, 1.6)
        axis = np.cross(-up, d)
        out[f"Skirt{i}a"] = lift(axis, t1 * .85)
        out[f"Skirt{i}b"] = lift(axis, t1 * .15 + (t2 - t1) * .15)
        out[f"Skirt{i}c"] = lift(axis, (t2 - t1) * .55)
    down = np.array([0, -1., 0]) if flat else G["Chest"].T @ -up
    lean = np.clip(np.arctan2(-down[2], max(-down[1], .05)), -.05, .9)
    for i, x in enumerate((-1, 0, 1)):
        gap = []
        for name, off in (("Pelvis", 0), ("Shin", 1), ("Foot", 1)):
            v = []
            for s, side in (("+", 1), ("-", -1)):
                b = name + s if off else name
                here = (G["Chest"].T @ (P[b] - P["Chest"]))[2]
                v.append(-(here - (REST[b] - REST["Chest"])[2]) - (.10 if off and x * side < 0 else 0))
            gap.append(max(max(v), 0))
        y = [REST[f"Cloak{i}{k}"][1] for k in "abcd"] + [.34]
        height = [REST[b][1] for b in ("Foot+", "Shin+", "Pelvis")]
        reach = [max(np.interp(h, height, gap[::-1]) if h < REST["Pelvis"][1] else gap[0] * (y[0] - h) / (y[0] - REST["Pelvis"][1]), np.tan(lean) * (y[0] - h)) for h in y]
        before = 0
        for k, n in enumerate("abcd"):
            t = np.clip(np.arctan2(reach[k + 1] - reach[k], y[k] - y[k + 1]), -.3, 1.2)
            out[f"Cloak{i}{n}"] = lift((1, 0, 0), t - before)
            before = t
    return out


def pack(clips, path, out=None):
    out = dict(out or {})
    for name, (poses, pel, sec) in clips.items():
        n = len(poses)
        out[name + "/time"] = np.linspace(0, sec, n).astype("f4")
        out[name + "/Root.pos"] = (np.asarray(pel) - REST["Pelvis"]).astype("f4")
        poses = [{**p, **drape(p, at)} for p, at in zip(poses, pel)]
        for b in [b for b in poses[0] if b != "Root"]:
            q = np.array([p[b].as_quat() for p in poses])
            for k in range(1, n):
                if q[k] @ q[k - 1] < 0:
                    q[k] = -q[k]
            out[f"{name}/{game(b)}"] = q.astype("f4")
    np.savez_compressed(path, **out)


if __name__ == "__main__":
    path = os.path.join(HERE, "clips.npz")
    if sys.argv[1:] == ["leaders"]:         # needs no recordings, the other clips stay
        clips, info = leaders(), {}
        pack(clips, path, np.load(path))
    else:
        clips, info = build()
        clips.update(leaders())
        pack(clips, path)
    for n, (p, q, s) in clips.items():
        print(n, len(p), round(s, 2), round(info.get(n, 0), 3))
