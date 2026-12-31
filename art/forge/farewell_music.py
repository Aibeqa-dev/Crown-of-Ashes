"""Composes the melody of the farewell to the dead after a raid.

python3 art/forge/farewell_music.py art/audio/farewell-theme.ogg

Needs the same programs and soundfont as alarm_music.py.
"""
import random
import subprocess
import sys
import tempfile
from pathlib import Path

from alarm_music import SOUNDFONT, midi

BPM = 70
BARS = 4
SECONDS = 14.5

# channel: (General MIDI program, volume, pan)
PARTS = {
    0: (14, 78, 64),   # tubular bell
    1: (42, 112, 72),  # cello, the voice of the melody
    2: (48, 66, 50),   # strings
    3: (43, 84, 60),   # contrabass
    4: (52, 56, 64),   # choir
}
# D minor, G minor, B flat, A that falls back to D: a lament that comes to rest.
CHORDS = [(38, (57, 62, 65)), (43, (58, 62, 67)), (34, (58, 62, 65)), (38, (57, 62, 65))]
# Beat, length and pitch of the cello.
MELODY = [(1, 1.5, 62), (2.5, 0.5, 64), (3, 1.9, 65), (5, 1.0, 62), (6, 0.5, 60), (6.5, 1.4, 58),
          (8, 1.5, 57), (9.5, 0.5, 58), (10, 1.0, 55), (11, 0.95, 52), (12, 4.0, 50)]


def compose():
    rng = random.Random(11)
    notes = [(0, 0, 4, 50, 84), (0, 8, 4, 50, 62)]
    for bar, (root, chord) in enumerate(CHORDS):
        notes.append((3, bar * 4, 4, root, 62))
        for pitch in chord:
            notes.append((2, bar * 4 + rng.random() * 0.06, 4, pitch, 48 + rng.randint(-3, 3)))
            if bar in (1, 2):
                notes.append((4, bar * 4, 4, pitch, 42))
    for beat, length, pitch in MELODY:
        notes.append((1, beat, length, pitch, 88 + rng.randint(-6, 6)))
    return notes


def main():
    target = Path(sys.argv[1])
    with tempfile.TemporaryDirectory() as folder:
        song, sound = Path(folder, "song.mid"), Path(folder, "song.wav")
        song.write_bytes(midi(compose(), 1, PARTS, BPM, BARS))
        subprocess.run(["fluidsynth", "-ni", "-q", "-g", "0.6", "-r", "44100", "-o", "synth.chorus.active=0",
                        "-o", "synth.reverb.room-size=0.85", "-o", "synth.reverb.level=0.7", "-F", sound, SOUNDFONT, song], check=True)
        subprocess.run(["ffmpeg", "-y", "-v", "error", "-i", sound, "-af", f"highpass=f=35,lowpass=f=7000,atrim=end={SECONDS},"
                        f"afade=t=out:st={SECONDS - 3}:d=3,loudnorm=I=-18:TP=-2", "-ar", "44100", "-c:a", "libvorbis", "-q:a", "4",
                        "-map_metadata", "-1", target], check=True)


main()
