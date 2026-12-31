#!/usr/bin/env python3
"""Runs the checks of the game and says which of them failed. The exit code is 0 only when everything passed.

python tests/run_checks.py --godot PATH                  all checks that need no window, and the network game
python tests/run_checks.py --godot PATH --only raid,boss the checks with one of these words in the name
python tests/run_checks.py --godot PATH --drawn          the checks that look at the picture

Every check gets an empty profile, so saved worlds and settings are not touched. On Linux each one also gets
a network of its own, which lets several run at a time. Elsewhere they share the port of the game and take turns.
"""
import argparse
import os
import pathlib
import re
import shutil
import subprocess
import sys
import tempfile
import time
from concurrent.futures import ThreadPoolExecutor

PROJECT = pathlib.Path(__file__).resolve().parent.parent
PORT = 24680
# They look at the picture, and without a window they hang or have nothing to look at.
DRAWN = {"felling_arrow_smoke": "480x360", "trap_view_smoke": "", "wind_view_smoke": ""}
# They measure how fast the game answers in real time, so nothing else may run beside them.
ALONE = ["bad_link_smoke", "character_ui_smoke", "settlement_ui_smoke"]
NETWORK = "multiplayer_smoke"
# Godot prints these and goes on, so a check may end well without having checked anything.
BROKEN = re.compile(r"SCRIPT ERROR|Parse Error", re.IGNORECASE)


def own_network() -> bool:
    if not sys.platform.startswith("linux") or shutil.which("unshare") is None:
        return False
    return subprocess.run(["unshare", "-rn", "true"], capture_output=True).returncode == 0


def raise_loopback() -> None:
    """A new network starts with its loopback switched off."""
    import fcntl
    import socket
    import struct
    up_and_running = struct.pack("16sh", b"lo", 0x1 | 0x40)
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
        fcntl.ioctl(probe, 0x8914, up_and_running)


def play(godot: str, arguments: list, log: pathlib.Path, seconds: float) -> str:
    """Returns why the run failed, or an empty text."""
    with log.open("wb") as output:
        try:
            code = subprocess.run([godot, "--path", str(PROJECT), *arguments], stdout=output, stderr=output, timeout=seconds).returncode
        except subprocess.TimeoutExpired:
            return f"no end after {seconds:.0f} s"
    text = log.read_text(encoding="utf-8", errors="replace")
    if code != 0:
        told = [line for line in text.splitlines() if "FAILED" in line]
        return told[-1] if told else f"exit code {code}"
    broken = BROKEN.search(text)
    return text[broken.start():].splitlines()[0] if broken else ""


def play_network(godot: str, log: pathlib.Path, seconds: float) -> str:
    """A server and a player: a new world, the same world again, and a damaged save restored from its backup."""
    folder = pathlib.Path(tempfile.mkdtemp())
    save, stop = folder / "world.json", folder / "stop"
    for phase in ["populate", "restore", "recover"]:
        if phase == "recover":
            save.write_text('{"version":1}')
        server_log = log.with_suffix(f".{phase}.server.log")
        with server_log.open("wb") as output:
            server = subprocess.Popen([godot, "--headless", "--path", str(PROJECT), "--", "--server", f"--port={PORT}",
                f"--seed={1848 if phase == 'populate' else 99173}", "--max-players=4", f"--save={save}",
                f"--stop-file={stop}", "--run-seconds=260"], stdout=output, stderr=output)
        try:
            until = time.monotonic() + 30
            while b"Crown of Ashes ready" not in server_log.read_bytes():
                if time.monotonic() > until or server.poll() is not None:
                    return f"{phase}: the server is not ready"
                time.sleep(0.1)
            failure = play(godot, ["--headless", "-s", f"res://tests/{NETWORK}.gd", "--", f"--port={PORT}",
                f"--phase={'populate' if phase == 'populate' else 'restore'}", f"--receipt={folder / 'receipt.json'}"],
                log.with_suffix(f".{phase}.log"), seconds)
            if failure:
                return f"{phase}: {failure}"
            stop.touch()
            if server.wait(15) != 0:
                return f"{phase}: the server did not save and stop"
            stop.unlink()
            if phase == "recover" and "Recovered world from" not in server_log.read_text(encoding="utf-8", errors="replace"):
                return "recover: the backup was not used"
        finally:
            if server.poll() is None:
                server.kill()
                server.wait()
    return ""


def run_one(name: str, options: argparse.Namespace) -> int:
    """The part that runs inside the network and the profile of one check."""
    if options.inside == "network":
        raise_loopback()
    log = options.logs / f"{name}.log"
    began = time.monotonic()
    if name == NETWORK:
        failure = play_network(options.godot, log, options.seconds)
    else:
        window = ["--headless"]
        if options.drawn:
            window = ["--resolution", DRAWN[name]] if DRAWN[name] else []
        failure = play(options.godot, [*window, "-s", f"res://tests/{name}.gd", "--", "--local", f"--port={PORT}"], log, options.seconds)
    print(f"{'FAILED' if failure else 'ok':6} {name} {time.monotonic() - began:.0f} s {failure}", flush=True)
    return 1 if failure else 0


def start(name: str, options: argparse.Namespace, networks: bool) -> bool:
    profile = tempfile.mkdtemp(prefix="crown-check-")
    command = [sys.executable, __file__, "--godot", options.godot, "--logs", str(options.logs), "--seconds", str(options.seconds),
        "--inside", "network" if networks else "profile", "--only", name]
    if options.drawn:
        command.append("--drawn")
        if sys.platform.startswith("linux") and not os.environ.get("DISPLAY"):
            command = ["xvfb-run", "-a", *command]
    if networks:
        command = ["unshare", "-rn", *command]
    # Godot keeps its user folder below one of these.
    places = {**os.environ, "XDG_DATA_HOME": profile, "APPDATA": profile}
    passed = subprocess.run(command, env=places).returncode == 0
    shutil.rmtree(profile, ignore_errors=True)
    return passed


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--godot", default=os.environ.get("GODOT_EXE") or shutil.which("godot"), help="Godot 4.6.3, or GODOT_EXE")
    parser.add_argument("--only", default="", help="parts of names, with commas between them")
    parser.add_argument("--drawn", action="store_true")
    parser.add_argument("--jobs", type=int, default=max(1, (os.cpu_count() or 2)))
    parser.add_argument("--seconds", type=float, default=0.0, help="the longest time for one check")
    parser.add_argument("--logs", type=pathlib.Path, default=pathlib.Path(tempfile.gettempdir()) / "crown-checks")
    parser.add_argument("--inside", help=argparse.SUPPRESS)
    options = parser.parse_args()
    if not options.godot:
        parser.error("pass the path to Godot with --godot or GODOT_EXE")
    options.seconds = options.seconds or (900.0 if options.drawn else 240.0)
    options.logs.mkdir(parents=True, exist_ok=True)
    if options.inside:
        return run_one(options.only, options)

    names = sorted(DRAWN) if options.drawn else sorted(path.stem for path in (PROJECT / "tests").glob("*_smoke.gd") if path.stem not in DRAWN)
    words = [word for word in options.only.split(",") if word]
    names = [name for name in names if not words or any(word in name for word in words)]
    if not names:
        parser.error("no check has such a name")
    networks = own_network()
    together = [name for name in names if name not in ALONE]
    with ThreadPoolExecutor(options.jobs if networks else 1) as pool:
        passed = dict(zip(together, pool.map(lambda name: start(name, options, networks), together)))
    for name in names:
        if name in ALONE:
            passed[name] = start(name, options, networks)
    failed = [name for name in names if not passed[name]]
    print(f"{len(names) - len(failed)} of {len(names)} checks passed. Logs: {options.logs}")
    if failed:
        print("Failed: " + ", ".join(failed))
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
