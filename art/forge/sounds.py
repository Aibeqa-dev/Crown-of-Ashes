"""Builds the sounds of raid leaders, siege engines, hero skills, the blizzard, the ice and the traps in art/audio. Usage: python3 sounds.py [names]"""
import os, sys, wave
import numpy as np
from scipy.signal import butter, sosfilt

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../audio")
RATE = 22050


def save(name, x):
    x = x / np.abs(x).max() * .86
    with wave.open(f"{OUT}/{name}.wav", "wb") as f:
        f.setnchannels(1); f.setsampwidth(2); f.setframerate(RATE)
        f.writeframes((x * 32767).astype("<i2").tobytes())


def band(x, lo, hi):
    return sosfilt(butter(2, [lo, hi], "band", fs=RATE, output="sos"), x)


def horn(seconds=2.3):
    t = np.arange(int(RATE * seconds)) / RATE
    # The note climbs into place, holds and sags. Brighter partials arrive with the breath.
    f = 98 * (1 + .5 * np.clip((t - .55) / .12, 0, 1)) * (1 - .06 * np.exp(-t / .05)) * (1 - .05 * np.clip((t - 1.8) / .5, 0, 1)) * (1 + .006 * np.sin(2 * np.pi * 5.1 * t) * np.clip(t - .8, 0, 1))
    breath = np.clip(t / .16, 0, 1) * np.clip((seconds - t) / .5, 0, 1) ** 1.4 * (1 - .35 * np.exp(-((t - .56) / .05) ** 2))
    x = 0
    for detune in (1, 1.006, .5):
        p = 2 * np.pi * np.cumsum(f * detune) / RATE
        x = x + sum(np.sin(k * p + k) / k ** 1.05 * breath ** (1 + k * .16) for k in range(1, 13))
    x = np.tanh(x * .55) + .04 * band(np.random.default_rng(1).normal(size=len(t)), 300, 1800) * breath
    for delay, gain in ((.083, .30), (.151, .20), (.263, .13)):      # the valley answers
        d = int(delay * RATE); x[d:] += x[:-d] * gain
    return x * np.clip((seconds - t) / .08, 0, 1)


def fire(seconds=1.3):
    t = np.arange(int(RATE * seconds)) / RATE
    r = np.random.default_rng(2)
    n = r.normal(size=len(t))
    whoosh = band(n, 90, 900) * np.exp(-t / .32) * np.clip(t / .03, 0, 1)
    thump = np.sin(2 * np.pi * np.cumsum(46 + 70 * np.exp(-t / .05)) / RATE) * np.exp(-t / .16)
    crackle = np.zeros(len(t))
    for at in r.uniform(.05, 1.05, 34):
        i = int(at * RATE); k = r.integers(40, 160)
        crackle[i:i + k] += r.normal(size=k) * np.exp(-np.arange(k) / (k * .25)) * r.uniform(.2, 1)
    return whoosh * 2.4 + thump * 1.1 + band(crackle, 900, 6000) * .5 * np.exp(-t / .9)


def blizzard(seconds=9.0, fade=1.5):
    # Loops without a seam: the tail is faded into the beginning.
    n = int(RATE * (seconds + fade)); t = np.arange(n) / RATE
    r = np.random.default_rng(5)
    slow = lambda k, f: np.interp(t, np.arange(0, t[-1] + 2 / f, 1 / f), np.convolve(np.random.default_rng(k).normal(size=int(t[-1] * f) + 3), [.25, .5, .25], "same"))
    x = band(r.normal(size=n), 60, 420) * (1 + .45 * slow(6, .9)) + .35 * band(r.normal(size=n), 700, 3200) * (1 + .6 * slow(7, 1.3))
    # The wind whistles between the houses, its pitch follows the gusts.
    for k, base, gain in ((8, 430, .05), (9, 660, .03)):
        phase = 2 * np.pi * np.cumsum(base * (1 + .16 * slow(k, .7))) / RATE
        x += gain * np.sin(phase + .8 * band(r.normal(size=n), 20, 90)) * np.clip(.5 + slow(k + 10, .8), 0, 2)
    m = int(RATE * fade); w = np.sqrt(np.linspace(0, 1, m))
    x[:m] = x[:m] * w + x[-m:] * w[::-1]
    return x[:-m]


def snap(x, at, f, decay, gain, r):
    # A crack in a plate: a short falling note under a burst of noise.
    i = int(at * RATE); n = min(int(decay * 7 * RATE), len(x) - i); t = np.arange(n) / RATE
    body = np.sin(2 * np.pi * f * (t + .0108 * (1 - np.exp(-t / .012)))) * np.exp(-t / decay)
    x[i:i + n] += gain * (body + np.diff(r.normal(size=n + 1)) * np.exp(-t / (decay * .22)) * .55)


def ice_crack(seconds=.9):
    x = np.zeros(int(RATE * seconds)); r = np.random.default_rng(7)
    for at, f, decay, gain in ((0, 620, .03, 1), (.035, 900, .018, .5), (.09, 430, .05, .7), (.17, 1250, .012, .35), (.24, 780, .02, .4), (.33, 300, .08, .35)):
        snap(x, at, f, decay, gain, r)
    return x


def ice_break(seconds=1.7):
    t = np.arange(int(RATE * seconds)) / RATE; x = np.zeros(len(t)); r = np.random.default_rng(8)
    for at, f, decay, gain in ((0, 240, .07, 1.2), (.02, 520, .03, .8), (.07, 360, .05, .8), (.13, 820, .02, .5), (.2, 300, .06, .6), (.3, 1000, .015, .35)):
        snap(x, at, f, decay, gain, r)
    splash = band(r.normal(size=len(t)), 250, 1500)
    x += splash / np.abs(splash).max() * 1.1 * np.where(t < .16, 0, np.exp(-(t - .16) / .3)) * np.clip((t - .16) / .05, 0, 1)
    x += .6 * np.sin(2 * np.pi * 70 * t) * np.exp(-t / .12)
    for at in r.uniform(.4, 1.3, 16):      # bubbles
        i = int(at * RATE); f = r.uniform(350, 950); u = np.arange(min(int(.06 * RATE), len(t) - i)) / RATE
        x[i:i + len(u)] += .13 * np.sin(2 * np.pi * f * (u + 5 * u * u)) * np.exp(-u / .02)
    return x * np.clip((seconds - t) / .03, 0, 1)


def level_up(seconds=1.7):
    t = np.arange(int(RATE * seconds)) / RATE
    x = np.zeros(len(t))
    # Four plucked notes climb a fifth and an octave over a soft hum.
    for at, f, gain in ((0, 293.66, .8), (.11, 440, .8), (.22, 587.33, .9), (.36, 880, 1)):
        s = np.clip(t - at, 0, None); on = t >= at
        x += on * gain * sum(np.sin(2 * np.pi * f * k * (1 + .0006 * k * k) * s) * np.exp(-s * (2.6 + 1.7 * k)) / k ** 1.2 for k in range(1, 7)) * np.clip(s / .004, 0, 1)
    x += .22 * np.sin(2 * np.pi * 146.83 * t) * np.clip(t / .3, 0, 1) * np.exp(-t / .7)
    for delay, gain in ((.047, .28), (.091, .2), (.163, .12)):
        d = int(delay * RATE); x[d:] += x[:-d] * gain
    return x * np.clip((seconds - t) / .2, 0, 1)


def gust(seconds=.42):
    t = np.arange(int(RATE * seconds)) / RATE
    n = np.random.default_rng(3).normal(size=len(t))
    swell = np.exp(-((t - .13) / .085) ** 2)
    return (band(n, 260, 1100) + .7 * band(n, 900, 3600) * np.exp(-((t - .11) / .05) ** 2)) * swell


def ram_hit(seconds=1.1):
    # A log with an iron head against planks: a dull blow, wood that groans and a rattle of iron.
    t = np.arange(int(RATE * seconds)) / RATE; r = np.random.default_rng(11); n = r.normal(size=len(t))
    x = 1.5 * np.sin(2 * np.pi * np.cumsum(52 + 60 * np.exp(-t / .035)) / RATE) * np.exp(-t / .17)
    x += 1.1 * band(n, 110, 620) * np.exp(-t / .055)
    for f, d, g in ((178, .10, .7), (263, .07, .5), (412, .045, .35), (690, .03, .2)):
        x += g * np.sin(2 * np.pi * f * t) * np.exp(-t / d)
    for at, g in ((.09, .3), (.15, .2), (.23, .22), (.34, .12), (.47, .08)):
        s = np.clip(t - at, 0, None); on = t >= at
        x += on * g * sum(np.sin(2 * np.pi * f * s) * np.exp(-s / .028) for f in (1510, 2280, 3170)) * .4
    return x * np.clip((seconds - t) / .1, 0, 1)


def catapult_shot(seconds=1.5):
    # The rope lets go, the arm rushes through the air and slams into the beam.
    t = np.arange(int(RATE * seconds)) / RATE; r = np.random.default_rng(12); n = r.normal(size=len(t))
    x = .9 * np.sin(2 * np.pi * np.cumsum(118 + 90 * np.exp(-t / .04)) / RATE + 2 * np.sin(2 * np.pi * 31 * t)) * np.exp(-t / .10)
    x += 1.1 * band(n, 300, 1900) * np.exp(-((t - .10) / .05) ** 2)
    s = np.clip(t - .19, 0, None); on = t >= .19
    x += on * (1.5 * np.sin(2 * np.pi * np.cumsum(64 + 50 * np.exp(-s / .03)) / RATE) * np.exp(-s / .15) + .9 * band(n, 140, 800) * np.exp(-s / .05))
    for f, d, g in ((205, .11, .5), (338, .06, .35), (520, .04, .25)):
        x += on * g * np.sin(2 * np.pi * f * s) * np.exp(-s / d)
    x += on * .22 * band(n, 500, 1300) * (.5 + .5 * np.sin(2 * np.pi * 27 * t)) * np.exp(-s / .3)
    return x * np.clip((seconds - t) / .2, 0, 1)


def arrow_shot(seconds=.55):
    # The string snaps back and the arrow hisses away.
    t = np.arange(int(RATE * seconds)) / RATE; r = np.random.default_rng(13); n = r.normal(size=len(t))
    x = 1.1 * np.sin(2 * np.pi * np.cumsum(150 + 170 * np.exp(-t / .012)) / RATE + 1.4 * np.sin(2 * np.pi * 74 * t)) * np.exp(-t / .045)
    x += .7 * band(n, 700, 2600) * np.exp(-t / .012)
    x += .55 * band(n, 1500, 5200) * np.exp(-((t - .10) / .07) ** 2)
    return x * np.clip((seconds - t) / .1, 0, 1)


def shield_block(seconds=.6):
    # A blade on boards with an iron boss: a knock and a short ring.
    t = np.arange(int(RATE * seconds)) / RATE; r = np.random.default_rng(14); n = r.normal(size=len(t))
    x = 1.2 * np.sin(2 * np.pi * np.cumsum(120 + 110 * np.exp(-t / .02)) / RATE) * np.exp(-t / .06) + .9 * band(n, 240, 1300) * np.exp(-t / .022)
    for f, d, g in ((742, .09, .32), (1267, .07, .26), (2114, .05, .18), (3320, .03, .10)):
        x += g * np.sin(2 * np.pi * f * t) * np.exp(-t / d)
    return x * np.clip((seconds - t) / .1, 0, 1)


def jaws_snap(seconds=.75):
    t = np.arange(int(RATE * seconds)) / RATE
    r = np.random.default_rng(31)
    ring = sum(g * np.sin(2 * np.pi * f * t + p) * np.exp(-t / d) for f, g, d, p in (
        (612, .7, .16, 0), (1043, .9, .12, 1), (1687, .8, .09, 2), (2490, .6, .07, .5), (3710, .45, .05, 1.7), (5230, .3, .03, .9)))
    bite = band(r.normal(size=len(t)), 700, 7000) * np.exp(-t / .012) * 1.6
    thump = np.sin(2 * np.pi * np.cumsum(90 + 120 * np.exp(-t / .02)) / RATE) * np.exp(-t / .06) * .9
    x = ring * .55 + bite + thump
    d = int(.038 * RATE)        # the jaws bounce once
    x[d:] += x[:-d] * .38
    return x * np.clip((seconds - t) / .08, 0, 1)


def snaps(t, r, times, lo, hi):
    x = np.zeros(len(t))
    for at in times:
        i, k = int(at * RATE), r.integers(150, 420)
        k = min(k, len(t) - i)
        x[i:i + k] += r.normal(size=k) * np.exp(-np.arange(k) / (k * .16)) * r.uniform(.45, 1)
    return band(x, lo, hi)


def pit_fall(seconds=1.0):
    t = np.arange(int(RATE * seconds)) / RATE
    r = np.random.default_rng(32)
    twigs = snaps(t, r, np.r_[0, np.sort(r.uniform(.01, .24, 13))], 500, 4200) * 1.9
    late = np.clip(t - .20, 0, None)
    thud = np.sin(2 * np.pi * np.cumsum(52 + 60 * np.exp(-late / .03)) / RATE) * np.exp(-late / .10) * (t > .20)
    earth = band(r.normal(size=len(t)), 120, 900) * np.exp(-late / .13) * (t > .19) * 1.1
    return (twigs + thud * 1.3 + earth) * np.clip((seconds - t) / .1, 0, 1)


def trap_set(seconds=.55):
    t = np.arange(int(RATE * seconds)) / RATE
    r = np.random.default_rng(33)
    x = snaps(t, r, (.0, .09, .18, .33), 900, 5200) * 1.4
    for at, f in ((.0, 1800), (.09, 1950), (.18, 2080), (.33, 1240)):
        u = np.clip(t - at, 0, None)
        x += .35 * np.sin(2 * np.pi * f * u) * np.exp(-u / .018) * (t >= at)
    return x * np.clip((seconds - t) / .06, 0, 1)


CUES = {"war-horn": horn, "fire-burst": fire, "level-up": level_up, "gust": gust, "blizzard": blizzard, "ice-crack": ice_crack, "ice-break": ice_break,
        "ram-hit": ram_hit, "catapult-shot": catapult_shot, "arrow-shot": arrow_shot, "shield-block": shield_block,
        "jaws-snap": jaws_snap, "pit-fall": pit_fall, "trap-set": trap_set}

if __name__ == "__main__":
    for name in sys.argv[1:] or CUES:
        save(name, CUES[name]())
