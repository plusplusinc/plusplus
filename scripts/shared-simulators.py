#!/usr/bin/env python3
"""Lends this Mac's few permanent simulators to the clone's checkouts, one checkout at a time.

"PlusPlus Shared 1" and "PlusPlus Shared 2" are iPhone 17s; "PlusPlus Shared <device type>" is the
one of any other type, made the first time a checkout borrows it. A checkout holds a simulator
alone from its first use until it gives it back, so two never share an app, its data, or its
settings. One left unused for 30 minutes (PLUSPLUS_SIM_IDLE_MINUTES), with no xcodebuild running in
its checkout, goes to the next checkout that asks, and one whose checkout is gone goes at once.

They are kept, never made afresh: a new simulator's first boot took 21 s and 356 s of processor
time, an old one's 4 s and 151 s (2026-12-23), and the Claude app asks the maintainer to approve
each new one by its id, which an update to a newer runtime keeps.

    python3 scripts/shared-simulators.py <checkout> claim [<device type>]  # "<udid> <state> <new|kept> <name>"; waits
    python3 scripts/shared-simulators.py <checkout> held [<name>]          # "<udid> <name>", or fails saying why
    python3 scripts/shared-simulators.py <checkout> cleaned <name>         # a new holder's cleaning is done
    python3 scripts/shared-simulators.py <checkout> any                    # an iPhone's name to build for, unheld
    python3 scripts/shared-simulators.py <checkout> release                # shuts down and gives back all it holds
    python3 scripts/shared-simulators.py <checkout> list
    python3 scripts/shared-simulators.py <checkout> udid <name>            # any simulator's id, held or not
    python3 scripts/shared-simulators.py <checkout> tidy [--dry-run]       # for scripts/tidy.sh
    python3 scripts/shared-simulators.py <checkout> behind                 # those still on an older runtime

scripts/common.sh and scripts/sim.sh call it. A claim is a file named for the simulator in
"<git common dir>/plusplus-shared-simulators": who holds it, and, by its modification time, when
a script last used it. Every change to one is made under one lock.
"""
import contextlib
import fcntl
import json
import os
import re
import subprocess
import sys
import time
from pathlib import Path

PREFIX = "PlusPlus Shared "
IPHONE = "iPhone 17"
# How many iPhones there are, and so how many are booted at once. Each booted one takes about 2 GB
# and some 250 processes; four at once filled a 48 GB Mac and most of its swap (2026-11-01).
IPHONES = int(os.environ.get("PLUSPLUS_MAX_BOOTED_SIMS", 2))
IDLE_SECONDS = float(os.environ.get("PLUSPLUS_SIM_IDLE_MINUTES", 30)) * 60
# Short enough to finish inside an agent's 10-minute command limit with a build before it.
WAIT_SECONDS = float(os.environ.get("PLUSPLUS_SIM_WAIT_SECONDS", 300))
# A "PlusPlus <worktree>" simulator, one a checkout made for itself before these were shared, is
# deleted once shut down this long: a branch with the older scripts makes it again when it runs.
OLD_SECONDS = 3600


def simctl(*args, check=True):
    return subprocess.run(["xcrun", "simctl", *args], check=check, capture_output=True, text=True).stdout


def devices():
    """Every simulator, as simctl lists it, with its runtime's identifier added."""
    listed = json.loads(simctl("list", "devices", "--json"))["devices"]
    return [{**device, "runtime": runtime} for runtime, some in listed.items() for device in some]


def device_named(name):
    found = [d for d in devices() if d["name"] == name]
    if len(found) > 1:
        sys.exit(f'{len(found)} simulators are named "{name}"; ask the maintainer to delete the extras')
    return found[0] if found else None


def newest_runtime(kind):
    """(device type's identifier, newest installed runtime's) for a device type's name. A beta
    runtime can carry only a new device, so only runtimes that list the type count."""
    found = [([int(p) for p in r["version"].split(".")], t["identifier"], r["identifier"])
             for r in json.loads(simctl("list", "runtimes", "--json"))["runtimes"] if r["isAvailable"]
             for t in r["supportedDeviceTypes"] if t["name"] == kind]
    if not found:
        sys.exit(f'no installed runtime runs "{kind}"; `xcrun simctl list devicetypes` names the types, '
                 "and Xcode > Settings > Components installs runtimes")
    return max(found)[1:]


def ready(name, kind):
    """The simulator by this name, made when missing and moved to the newest runtime when on an
    older one, keeping its id. Only for one nobody else holds: the move shuts it down."""
    device_type, runtime = newest_runtime(kind)
    device = device_named(name)
    if device and device["runtime"] != runtime:
        if device["state"] != "Shutdown":
            simctl("shutdown", device["udid"])
        simctl("upgrade", device["udid"], runtime)
        device = device_named(name)
    if not device:
        simctl("create", name, device_type, runtime)
        device = device_named(name)
    return device


def kind_of(name):
    rest = name.removeprefix(PREFIX)
    return IPHONE if rest.isdigit() else rest


class Claims:
    def __init__(self, checkout):
        self.checkout = checkout
        common = subprocess.run(["git", "-C", checkout, "rev-parse", "--path-format=absolute", "--git-common-dir"],
                                check=True, capture_output=True, text=True).stdout.strip()
        self.folder = Path(common, "plusplus-shared-simulators")
        self.folder.mkdir(exist_ok=True)

    @contextlib.contextmanager
    def lock(self):
        """One process at a time; the kernel drops it with the process, so a kill leaves none."""
        with open(self.folder / ".lock", "w") as file:
            fcntl.flock(file, fcntl.LOCK_EX)
            yield

    def read(self, name):
        """{"checkout", "new", "idle" in seconds}, or None when nobody holds it."""
        path = self.folder / name
        try:
            return {**json.loads(path.read_text()), "idle": time.time() - path.stat().st_mtime}
        except FileNotFoundError:
            return None

    def write(self, name, new):
        """Whole or not at all, since holders() reads outside the lock."""
        written = self.folder / ".writing"
        written.write_text(json.dumps({"checkout": self.checkout, "new": new}))
        written.replace(self.folder / name)

    def names(self):
        return sorted(p.name for p in self.folder.iterdir() if p.name.startswith(PREFIX))

    def mine(self):
        return [name for name in self.names() if self.read(name)["checkout"] == self.checkout]

    def abandoned(self, claim):
        """Why its holder has lost it, or None while it is in use."""
        if not os.path.isdir(claim["checkout"]):
            return "its checkout is gone"
        if claim["idle"] <= IDLE_SECONDS:
            return None
        # A long test run marks its use only as it starts. The worktrees sit inside the main
        # checkout, and their runs are not its own.
        running = re.compile(f"xcodebuild.*{re.escape(claim['checkout'])}/(?!\\.claude/worktrees/)")
        commands = subprocess.run(["ps", "-axww", "-o", "command="], capture_output=True, text=True).stdout
        if any(running.search(command) for command in commands.splitlines()):
            return None
        return f"unused for {claim['idle'] / 60:.0f}m"

    def give_back(self, name):
        """Shuts it down before the claim goes, so the next holder boots it clean."""
        device = device_named(name)
        if device and device["state"] != "Shutdown":
            simctl("shutdown", device["udid"])
        (self.folder / name).unlink()

    def take(self, names):
        """One of these that is this checkout's already, else free, else abandoned; else None."""
        with self.lock():
            held = {name: self.read(name) for name in names}
            for name, claim in held.items():
                if claim and claim["checkout"] == self.checkout:
                    os.utime(self.folder / name)
                    return name
            for name, claim in sorted(held.items(), key=lambda item: item[1] is not None):
                if claim:
                    why = self.abandoned(claim)
                    if not why:
                        continue
                    print(f'taking "{name}" from {claim["checkout"]}, {why}', file=sys.stderr)
                    self.give_back(name)
                self.write(name, new=True)
                return name

    def holders(self):
        return [f'  {name}: {claim["checkout"]}, last used {claim["idle"] / 60:.0f}m ago'
                for name in self.names() if (claim := self.read(name))]


def claim(claims, kind=IPHONE):
    names = [f"{PREFIX}{n}" for n in range(1, IPHONES + 1)] if kind == IPHONE else [PREFIX + kind]
    deadline, told = time.monotonic() + WAIT_SECONDS, False
    while not (name := claims.take(names)):
        holders = "\n".join(claims.holders())
        if time.monotonic() >= deadline:
            print(f"every {kind} is still in use after {WAIT_SECONDS:.0f}s:\n{holders}\n"
                  "Run this command again later; never shut down one another checkout holds.", file=sys.stderr)
            sys.exit(75)
        if not told:
            print(f"waiting for {kind}, all in use:\n{holders}", file=sys.stderr)
            told = True
        # Only a holder's own shutdown frees one, and nothing announces it, so look again.
        time.sleep(min(15, max(0.1, deadline - time.monotonic())))
    new = claims.read(name)["new"]
    try:
        with claims.lock():  # or a build's any_iphone() could make it at the same moment
            device = ready(name, kind)
    except BaseException:
        # Nothing was borrowed, so leave the next checkout nothing to wait for.
        if new:
            (claims.folder / name).unlink(missing_ok=True)
        raise
    print(device["udid"], device["state"], "new" if new else "kept", name)


def held(claims, name=None):
    with claims.lock():
        mine = claims.mine()
        name = name or next((n for n in mine if kind_of(n) == IPHONE), None)
        if name not in mine:
            sys.exit(f"this checkout doesn't hold {name or 'an iPhone simulator'}: never borrowed, given back, or "
                     "taken by another checkout after sitting unused. scripts/run.sh borrows an iPhone and "
                     "installs the app; scripts/sim.sh borrow <device type>, another device")
        os.utime(claims.folder / name)
    print(device_named(name)["udid"], name)


def cleaned(claims, name):
    with claims.lock():
        if name in claims.mine():
            claims.write(name, new=False)


def udid(claims, name):
    device = device_named(name)
    if not device:
        sys.exit(f'no simulator is named "{name}"')
    print(device["udid"])


def any_iphone(claims):
    name = f"{PREFIX}1"
    with claims.lock():
        if not device_named(name):
            ready(name, IPHONE)
    print(name)


def release(claims):
    with claims.lock():
        for name in claims.mine():
            claims.give_back(name)
            print(f'gave back "{name}"')


def list_all(claims):
    print("\n".join(claims.holders()) or "no shared simulator is in use")


def tidy(claims, dry_run):
    """Gives back what no one uses, moves the free ones to the newest runtime before tidy.sh
    deletes the older one from under them, and deletes checkouts' own from before the sharing."""
    with claims.lock():
        for name in claims.names():
            if why := claims.abandoned(claims.read(name)):
                print(f'tidy: give back simulator "{name}", {why}')
                if not dry_run:
                    claims.give_back(name)
        for device in devices():
            if device["name"].startswith(PREFIX) and not dry_run and not claims.read(device["name"]):
                ready(device["name"], kind_of(device["name"]))
    for device in devices():
        name = device["name"]
        if not name.startswith("PlusPlus ") or name.startswith(PREFIX) or device["state"] != "Shutdown":
            continue
        # simctl rewrites this file as a simulator boots and shuts down.
        used = os.path.getmtime(Path(device["dataPath"]).parent / "device.plist")
        if time.time() - used > OLD_SECONDS:
            print(f'tidy: delete simulator "{name}"')
            if not dry_run:
                simctl("delete", device["udid"])


def behind(claims):
    """The shared simulators tidy() left on an older runtime, since they are held: deleting that
    runtime would delete them. One already without a runtime has nothing left to keep."""
    for device in devices():
        name = device["name"]
        if name.startswith(PREFIX) and device.get("isAvailable", True):
            if device["runtime"] != newest_runtime(kind_of(name))[1]:
                print(name)


def main():
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    checkout, command, *args = sys.argv[1:]
    try:
        claims = Claims(checkout)
        if command == "tidy":
            return tidy(claims, "--dry-run" in args)
        {"claim": claim, "held": held, "cleaned": cleaned, "release": release, "list": list_all,
         "any": any_iphone, "udid": udid, "behind": behind}[command](claims, *args)
    except subprocess.CalledProcessError as error:
        sys.exit(f"{' '.join(error.cmd)} failed: {(error.stderr or '').strip()}")


if __name__ == "__main__":
    main()
