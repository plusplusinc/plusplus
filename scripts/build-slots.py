#!/usr/bin/env python3
"""Runs a build or test command once one of this Mac's few build slots is free, first come, first served.

    python3 scripts/build-slots.py <checkout> <command>...

The clone's checkouts share the slots, PLUSPLUS_MAX_BUILDS of them. A compile uses every core it
can get, so past a couple at once each only slows the rest: with three builds and six test runs
going, the load was 150 on 15 cores and nothing was idle (2026-12-23). A command that waits over
PLUSPLUS_BUILD_WAIT_SECONDS never starts and exits 75. The command's errors join its output, so
what this script says stays apart from them; its exit status is the command's.

scripts/common.sh's build_slot and scripts/test.sh call it. A slot is a lock on a file in
"<git common dir>/plusplus-build-slots", which the kernel drops with this process, so a killed
build leaves none taken. PLUSPLUS_NO_BUILD_SLOT=1 runs a command at once: one that needs no
slot, and everything started inside one, which has it set.
"""
import fcntl
import os
import signal
import subprocess
import sys
import time
from pathlib import Path

SLOTS = int(os.environ.get("PLUSPLUS_MAX_BUILDS", 2))
# Short enough to finish inside an agent's 10-minute command limit with the build after it.
WAIT_SECONDS = float(os.environ.get("PLUSPLUS_BUILD_WAIT_SECONDS", 300))


def lock(file):
    try:
        fcntl.flock(file, fcntl.LOCK_EX | fcntl.LOCK_NB)
        return True
    except BlockingIOError:
        return False


def free_slot(slots):
    return next((slot for slot in slots if lock(slot)), None)


def holders(slots):
    lines = []
    for slot in slots:
        slot.seek(0)
        lines.append(f"  {slot.read()}")
    return "\n".join(lines)


def take(folder):
    """An open slot file, locked until it closes, or exit 75."""
    slots = [open(folder / f"slot-{n}", "a+") for n in range(1, SLOTS + 1)]
    # Only the head of the line looks for a slot. The rest wait on the line's lock, which the
    # kernel hands on in the order they asked.
    with open(folder / "line", "w") as line:
        if lock(line) and (slot := free_slot(slots)):
            return slot
        print(f"waiting for a build slot, all {SLOTS} in use:\n{holders(slots)}", file=sys.stderr, flush=True)
        started = time.monotonic()

        def give_up(*_):
            print(f"no build slot came free in {WAIT_SECONDS:.0f}s, so nothing ran:\n{holders(slots)}\n"
                  "Run this command again; never stop another checkout's build.", file=sys.stderr)
            sys.exit(75)

        signal.signal(signal.SIGALRM, give_up)
        signal.setitimer(signal.ITIMER_REAL, WAIT_SECONDS)
        fcntl.flock(line, fcntl.LOCK_EX)  # at once for the head of the line, which has it
        while not (slot := free_slot(slots)):
            time.sleep(0.2)
        signal.setitimer(signal.ITIMER_REAL, 0)
        print(f"got a build slot after {time.monotonic() - started:.0f}s", file=sys.stderr, flush=True)
        return slot


def run(command, env):
    stops = (signal.SIGTERM, signal.SIGHUP, signal.SIGINT)
    # A stop that comes as the command starts waits until it can be passed on. Taken sooner, it
    # would end this process alone, freeing the slot with the command still running.
    before = signal.pthread_sigmask(signal.SIG_BLOCK, stops)
    child = subprocess.Popen(command, env=env, stderr=subprocess.STDOUT,
                             preexec_fn=lambda: signal.pthread_sigmask(signal.SIG_SETMASK, before))
    for number in stops:
        signal.signal(number, lambda received, _: child.send_signal(received))
    signal.pthread_sigmask(signal.SIG_SETMASK, before)
    status = child.wait()
    return 128 - status if status < 0 else status


def main():
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    checkout, *command = sys.argv[1:]
    if os.environ.get("PLUSPLUS_NO_BUILD_SLOT"):
        return run(command, os.environ)
    common = subprocess.run(["git", "-C", checkout, "rev-parse", "--path-format=absolute", "--git-common-dir"],
                            check=True, capture_output=True, text=True).stdout.strip()
    folder = Path(common, "plusplus-build-slots")
    folder.mkdir(exist_ok=True)
    with take(folder) as slot:
        slot.truncate(0)
        slot.write(f"{checkout}, since {time.strftime('%H:%M:%S')}")
        slot.flush()
        return run(command, {**os.environ, "PLUSPLUS_NO_BUILD_SLOT": "1"})


if __name__ == "__main__":
    sys.exit(main())
