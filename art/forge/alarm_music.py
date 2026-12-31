"""Composes the alarm music that plays while the barbarians draw near and writes a seamless loop.

python3 art/forge/alarm_music.py art/audio/alarm-theme.ogg

Needs fluidsynth, ffmpeg and the FluidR3 GM soundfont (Debian package fluid-soundfont-gm, MIT license).
"""
import random
import struct
import subprocess
import sys
import tempfile
from pathlib import Path

SOUNDFONT = "/usr/share/sounds/sf2/FluidR3_GM.sf2"
BPM = 92
TICKS = 480
BARS = 16
LOOP = BARS * 4 * 60 / BPM

# channel: (General MIDI program, volume, pan)
PARTS = {
    0: (116, 122, 64),  # taiko
    1: (47, 104, 50),   # timpani
    2: (43, 104, 74),   # contrabass
    3: (42, 88, 80),    # cello
    4: (44, 72, 44),    # tremolo strings
    5: (60, 100, 40),   # horns
    6: (52, 62, 64),    # choir
    7: (57, 78, 84),    # trombone
}
# The root of each bar: D minor with the uneasy E flat and B flat.
ROOTS = [38, 38, 39, 38, 38, 38, 34, 33, 38, 38, 39, 38, 34, 36, 39, 33]
OSTINATO = [0, 0, 7, 0, 0, 8, 7, 3]


def compose():
    rng = random.Random(7)
    notes = []

    def play(channel, beat, length, pitch, velocity):
        notes.append((channel, beat, length, pitch, max(1, min(127, velocity + rng.randint(-5, 5)))))

    for bar in range(BARS):
        start = bar * 4
        root = ROOTS[bar]
        full = bar >= 8
        # Drums: a slow heartbeat first, a march afterwards, a roll into every fourth bar.
        for beat, force in [(0, 118), (0.75, 78), (2, 104)] + ([(1.5, 80), (2.75, 84), (3.5, 92)] if full else []):
            play(0, start + beat, 0.5, 45, force)
            if beat in (0, 2):
                play(0, start + beat, 0.5, 38, force - 8)
        if bar % 4 == 3:
            for step in range(8):
                play(0, start + 3 + step / 8, 0.12, 50, 58 + step * 8)
        play(1, start, 1.5, root + 12 if root < 36 else root, 92)
        if full:
            play(1, start + 3, 0.8, root + 12 if root < 36 else root, 74)
        # Low strings pulse in eighths.
        for step, offset in enumerate(OSTINATO):
            force = 96 if step % 4 == 0 else 74
            play(2, start + step / 2, 0.36, root, force)
            play(3, start + step / 2, 0.32, root + 12 + offset, force - (0 if full else 14))
        # A held shiver above them.
        play(4, start, 4, root + 24, 66 if full else 52)
        play(4, start, 4, root + 31 if root != 33 else root + 28, 62 if full else 46)
        play(6, start, 4, root + 24, 70 if full else 50)
        if full:
            play(6, start, 4, root + 27 if root in (38, 36, 39) else root + 28, 58)
    # The horn call rises to the fifth, then strains a half step above it.
    for start in (0, 16, 32, 48):
        for beat, length, pitch, force in [(0, 1.4, 50, 96), (1.5, 0.45, 50, 88), (2, 3.6, 57, 112),
                                           (8, 1.4, 51, 98), (9.5, 0.45, 57, 92), (10, 3.8, 57 if start == 48 else 58, 114)]:
            play(5, start + beat, length, pitch, force)
            if start >= 32:
                play(7, start + beat, length, pitch - 12, force - 10)
    return notes


def quantity(value):
    out = [value & 0x7F]
    while value := value >> 7:
        out.append(value & 0x7F | 0x80)
    return bytes(reversed(out))


def midi(notes, rounds, parts=PARTS, bpm=BPM, bars=BARS):
    events = [(0, 0, b"\xff\x51\x03" + struct.pack(">I", 60_000_000 // bpm)[1:])]
    for channel, (program, volume, pan) in parts.items():
        events += [(0, 1, bytes([0xC0 | channel, program])), (0, 1, bytes([0xB0 | channel, 7, volume])),
                   (0, 1, bytes([0xB0 | channel, 10, pan])), (0, 1, bytes([0xB0 | channel, 91, 70])), (0, 1, bytes([0xB0 | channel, 93, 0]))]
    for turn in range(rounds):
        for channel, beat, length, pitch, velocity in notes:
            begin = round((turn * bars * 4 + beat) * TICKS)
            events += [(begin, 3, bytes([0x90 | channel, pitch, velocity])),
                       (begin + round(length * TICKS) - 1, 2, bytes([0x80 | channel, pitch, 0]))]
    track, last = b"", 0
    for tick, _order, data in sorted(events, key=lambda event: event[:2]):
        track += quantity(tick - last) + data
        last = tick
    track += b"\x00\xff\x2f\x00"
    return b"MThd" + struct.pack(">IHHH", 6, 0, 1, TICKS) + b"MTrk" + struct.pack(">I", len(track)) + track


def main():
    target = Path(sys.argv[1])
    with tempfile.TemporaryDirectory() as folder:
        song, sound = Path(folder, "song.mid"), Path(folder, "song.wav")
        song.write_bytes(midi(compose(), 3))
        subprocess.run(["fluidsynth", "-ni", "-q", "-g", "0.5", "-r", "44100", "-o", "synth.chorus.active=0",
                        "-F", sound, SOUNDFONT, song], check=True)
        # The second round starts under the tail of the first one, so its end runs into its beginning.
        cut = f"atrim=start_sample={round(LOOP * 44100)}:end_sample={round(LOOP * 2 * 44100)},asetpts=N/SR/TB"
        subprocess.run(["ffmpeg", "-y", "-v", "error", "-i", sound, "-af", f"highpass=f=30,bass=g=-3:f=90,treble=g=5:f=1800,alimiter=limit=0.8:level=0,{cut}",
                        "-ar", "44100", "-c:a", "libvorbis", "-q:a", "4", "-map_metadata", "-1", target], check=True)


if __name__ == "__main__":
    main()
