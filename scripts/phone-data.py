#!/usr/bin/env python3
"""Backs up the app's store off a phone before an install, and compares the store after it.

    python3 -I scripts/phone-data.py back-up <phone's UDID> <bundle id> <folder>
    python3 -I scripts/phone-data.py compare <phone's UDID> <bundle id> <backup> <version>

scripts/device.sh runs both around each install. `back-up` prints the backup's path, or nothing
when the phone doesn't have the app, and fails, so nothing is installed, when the store can't be
found, copied, or read, or a workout is in progress. `compare` first waits for the app, which has
to be running, to bring the store to the build's newest version, "32.0.0"; it fails when anything
has gone, or it can't tell. It names tables, columns, and counts, never a value: the
output ends up in transcripts, and the store is the person's own.
"""
import json
import os
import plistlib
import shutil
import sqlite3
import subprocess
import sys
import tempfile
import time
from collections import Counter
from contextlib import closing
from pathlib import Path

FOLDER = "Application Support"
STORE = "PlusPlus.store"
# What SQLite has not yet folded into the store is in the first of these.
SIDE_FILES = (f"{STORE}-wal", f"{STORE}-shm")
IN_PROGRESS = "SELECT count(*) FROM ZSTOREDWORKOUTSESSION WHERE ZENDEDAT IS NULL"
# How long the app may take to open its store after an install, or to stop writing to it.
SETTLE_SECONDS = float(os.environ.get("PLUSPLUS_SETTLE_SECONDS", 60))


class NotYet(Exception):
    """The phone could not be read as it must be, which a moment more may put right."""


def devicectl(*arguments):
    run = subprocess.run(["xcrun", "devicectl", "device", *arguments, "--quiet", "--json-output", "-"],
                         stdout=subprocess.PIPE, text=True)
    if run.returncode != 0:
        raise NotYet("devicectl could not read the phone (it says why above)")
    return json.loads(run.stdout)["result"]


def copy_once(udid, bundle_id, folder):
    # A -wal the app has since folded in would be read over the newer store.
    for file in folder.iterdir():
        file.unlink()
    listed = devicectl("info", "files", "--device", udid, "--domain-type", "appDataContainer",
                       "--domain-identifier", bundle_id, "--subdirectory", "Library")["files"]
    paths = {file["relativePath"] for file in listed}
    names = [name for name in (STORE, *SIDE_FILES) if f"{FOLDER}/{name}" in paths]
    if STORE not in names:
        raise NotYet(f"the app is on the phone, but there is no {STORE} where it keeps one: open the app there once "
                     "if it never has been, else find where its store went before installing over it")
    for name in names:
        devicectl("copy", "from", "--device", udid, "--domain-type", "appDataContainer",
                  "--domain-identifier", bundle_id, "--source", f"Library/{FOLDER}/{name}",
                  "--destination", str(folder / name))
    # The -shm is only an index of the -wal, and a reader changes it too.
    return {name: (folder / name).read_bytes() for name in names if not name.endswith("-shm")}


def copy(udid, bundle_id, folder, check=lambda folder: None):
    """Copies the store into `folder`. Its files come one at a time, so with the app writing they
    can be from different moments, and SQLite can't always tell: they are taken once two copies in a
    row are the same, and `check` raises nothing."""
    deadline = time.monotonic() + SETTLE_SECONDS
    last = None
    while True:
        try:
            files, last = last, copy_once(udid, bundle_id, folder)
            if files != last:
                raise NotYet("the app kept writing to its store as it was copied")
            check(folder)
            return
        except NotYet as reason:
            if time.monotonic() > deadline:
                sys.exit(f"{reason} (tried for {SETTLE_SECONDS:.0f} s)")


def read(folder, ask):
    """What `ask` finds in the store in `folder`, read from a copy: opening one can change it."""
    with tempfile.TemporaryDirectory() as scratch:
        for file in folder.iterdir():
            shutil.copy(file, scratch)
        try:
            with closing(sqlite3.connect(f"file:{scratch}/{STORE}?mode=rw", uri=True)) as store:
                store.text_factory = bytes
                [found] = store.execute("PRAGMA integrity_check").fetchone()
                if found != b"ok":
                    sys.exit("the store copied off the phone is damaged")
                return ask(store)
        except sqlite3.Error as error:
            sys.exit(f"could not read the store copied off the phone: {error}")


def versions(store):
    [plist] = store.execute("SELECT Z_PLIST FROM Z_METADATA").fetchone()
    return plistlib.loads(plist)["NSStoreModelVersionIdentifiers"]


def check_opened(udid, folder, version):
    """That the build has opened the store, as far as can be told from outside: it is running, and
    the store is at its version. One that crashed, or can't open the store, must not pass."""
    running = devicectl("info", "processes", "--device", udid)["runningProcesses"]
    if not any(process.get("executable", "").endswith("/PlusPlus.app/PlusPlus") for process in running):
        raise NotYet("PlusPlus is not running on the phone: it was closed, or it crashed as it opened")
    if version not in read(folder, versions):
        raise NotYet("the app has not brought its store to this build's version, so it may not have opened it")


def back_up(udid, bundle_id, folder):
    # All apps: by default only those a developer installed are listed, and TestFlight's is not one.
    try:
        installed = devicectl("info", "apps", "--device", udid, "--bundle-id", bundle_id, "--include-all-apps")["apps"]
    except NotYet as reason:
        sys.exit(str(reason))
    if not installed:
        print("the app is not on the phone, so there is nothing to back up", file=sys.stderr)
        return
    backup = Path(folder) / time.strftime("%Y-%m-%d-%H%M%S")
    backup.mkdir(mode=0o700, parents=True)
    try:
        copy(udid, bundle_id, backup)
        if read(backup, lambda store: store.execute(IN_PROGRESS).fetchone()[0]):
            sys.exit("a workout is in progress on the phone: finish or discard it there, then run again")
    except BaseException:
        # Half a copy, or a damaged one, would look like a backup.
        shutil.rmtree(backup)
        raise
    print(backup)


def tables(store):
    """Each table the app declares, as its rows by what identifies them: their own id, the exercise
    they are about, or failing both SQLite's number, which a migration may change. Rows with one id
    are told apart by their order, so a second copy of one counts. A link to another table's row is
    that row's id."""
    names = [name.decode() for [name] in store.execute(
        "SELECT name FROM sqlite_master WHERE type = 'table' AND name LIKE 'ZSTORED%' ORDER BY name")]
    found, ids = {}, {}
    for name in names:
        rows = store.execute(f"SELECT * FROM {name} ORDER BY Z_PK")
        columns = [column[0] for column in rows.description]
        key = next(column for column in ("ZID", "ZEXERCISEID", "Z_PK") if column in columns)
        found[name], seen, ids[name] = {}, Counter(), {}
        for values in rows:
            row = dict(zip(columns, values))
            seen[row[key]] += 1
            found[name][row[key], seen[row[key]]] = row
            ids[name][row["Z_PK"]] = row[key]
    for rows in found.values():
        for row in rows.values():
            for column in row:
                linked = ids.get(f"ZSTORED{column[1:]}")
                if linked is not None:
                    row[column] = linked.get(row[column], row[column])
    return found


def differences(before, after):
    """A line for each table that differs, and whether anything has gone: a row, or a value, with
    its column or emptied in it. Z_ columns are Core Data's own."""
    lines, lost = [], False
    for table, old in before.items():
        new = after.get(table, {})
        gone, came = len(old.keys() - new.keys()), len(new.keys() - old.keys())
        changed, columns, dropped = 0, set(), set()
        for key in old.keys() & new.keys():
            held = {column: value for column, value in old[key].items() if not column.startswith("Z_")}
            emptied = {column for column, value in held.items() if value is not None and new[key].get(column) is None}
            differ = {column for column, value in held.items() if new[key].get(column) != value} - emptied
            dropped |= emptied
            changed += bool(differ)
            columns |= differ
        lost = lost or gone > 0 or bool(dropped)
        parts = [f"{gone} gone"] * bool(gone) + [f"{came} new"] * bool(came)
        if changed:
            parts.append(f"{changed} changed ({', '.join(sorted(columns))})")
        if dropped:
            parts.append(f"values gone ({', '.join(sorted(dropped))})")
        if parts:
            lines.append(f"  {table}: {', '.join(parts)}")
    return lines, lost


def compare(udid, bundle_id, backup, version):
    before = read(Path(backup), tables)
    if not before:
        sys.exit("the backup has none of the app's tables, so there is nothing to compare")
    with tempfile.TemporaryDirectory() as after:
        copy(udid, bundle_id, Path(after), lambda folder: check_opened(udid, folder, version))
        lines, lost = differences(before, read(Path(after), tables))
    rows = sum(map(len, before.values()))
    if not lines:
        print(f"the phone's data is as it was: {rows} rows in {len(before)} tables")
        return
    print(f"the phone's data after the install, against {rows} rows before:", *lines, sep="\n", flush=True)
    if lost:
        sys.exit(f"something has gone from the phone. What it had is in {backup}")


if __name__ == "__main__":
    os.umask(0o077)
    commands = {("back-up", 5): back_up, ("compare", 6): compare}
    command = commands.get((sys.argv[1] if len(sys.argv) > 1 else "", len(sys.argv)))
    if not command:
        sys.exit(__doc__)
    command(*sys.argv[2:])
