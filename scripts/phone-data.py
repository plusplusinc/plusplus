#!/usr/bin/env python3
"""Backs up the app's store off a phone before an install, and compares the store after it.

    python3 -I scripts/phone-data.py back-up <phone's UDID> <bundle id> <folder>
    python3 -I scripts/phone-data.py compare <phone's UDID> <bundle id> <backup>

scripts/device.sh runs both around each install. `back-up` prints the backup's path, or nothing
when the phone has no store to lose, and fails, so nothing is installed, when the store can't be
copied or read, or a workout is in progress. `compare` fails when a row has gone, or it can't
tell. It names tables, columns, and counts, never a value: the output ends up in transcripts, and
the store is the person's own.
"""
import json
import os
import shutil
import sqlite3
import subprocess
import sys
import tempfile
import time
from contextlib import closing
from pathlib import Path

STORE = "PlusPlus.store"
# What SQLite has not yet folded into the store is in the first of these.
SIDE_FILES = (f"{STORE}-wal", f"{STORE}-shm")
IN_PROGRESS = "SELECT count(*) FROM ZSTOREDWORKOUTSESSION WHERE ZENDEDAT IS NULL"


def devicectl(*arguments):
    run = subprocess.run(["xcrun", "devicectl", "device", *arguments, "--quiet", "--json-output", "-"],
                         stdout=subprocess.PIPE, text=True)
    if run.returncode != 0:
        sys.exit("devicectl could not read the phone (it says why above)")
    return json.loads(run.stdout)["result"]


def stored_files(udid, bundle_id):
    """The store's files on the phone, by name, each with its path in the app's container."""
    if not devicectl("info", "apps", "--device", udid, "--bundle-id", bundle_id)["apps"]:
        return {}
    files = devicectl("info", "files", "--device", udid, "--domain-type", "appDataContainer",
                      "--domain-identifier", bundle_id, "--subdirectory", "Library")["files"]
    paths = [f"Library/{file['relativePath']}" for file in files]
    return {Path(path).name: path for path in paths if Path(path).name in (STORE, *SIDE_FILES)}


def copy(udid, bundle_id, files, folder):
    for name, path in files.items():
        devicectl("copy", "from", "--device", udid, "--domain-type", "appDataContainer",
                  "--domain-identifier", bundle_id, "--source", path, "--destination", str(folder / name))
        if not (folder / name).is_file():
            sys.exit(f"devicectl copied no {name} off the phone")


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
                    sys.exit("the store copied off the phone is damaged, or changed as it was copied")
                return ask(store)
        except sqlite3.Error as error:
            sys.exit(f"could not read the store copied off the phone: {error}")


def back_up(udid, bundle_id, folder):
    files = stored_files(udid, bundle_id)
    if not files:
        return
    backup = Path(folder) / time.strftime("%Y-%m-%d-%H%M%S")
    backup.mkdir(mode=0o700, parents=True)
    try:
        copy(udid, bundle_id, files, backup)
    except SystemExit:
        # Half a copy would look like a backup.
        shutil.rmtree(backup)
        raise
    if read(backup, lambda store: store.execute(IN_PROGRESS).fetchone()[0]):
        sys.exit("a workout is in progress on the phone: finish or discard it there, then run again")
    print(backup)


def tables(store):
    """Each table the app declares, as its rows by their own id, or by SQLite's where they have none."""
    names = [name.decode() for [name] in store.execute(
        "SELECT name FROM sqlite_master WHERE type = 'table' AND name LIKE 'ZSTORED%' ORDER BY name")]
    found = {}
    for name in names:
        rows = store.execute(f"SELECT * FROM {name}")
        columns = [column[0] for column in rows.description]
        key = columns.index("ZID" if "ZID" in columns else "Z_PK")
        found[name] = {row[key]: dict(zip(columns, row)) for row in rows}
    return found


def differences(before, after):
    """A line for each table that differs, and whether a row has gone. Only columns both have are
    compared, so a newer version's own say nothing; Z_ columns are SQLite's and Core Data's."""
    lines, lost = [], False
    for table, old in before.items():
        new = after.get(table, {})
        gone, came = len(old.keys() - new.keys()), len(new.keys() - old.keys())
        changed, columns = 0, set()
        for key in old.keys() & new.keys():
            differ = {column for column in old[key].keys() & new[key].keys()
                      if not column.startswith("Z_") and old[key][column] != new[key][column]}
            changed += bool(differ)
            columns |= differ
        lost = lost or gone > 0
        parts = [f"{gone} gone"] * bool(gone) + [f"{came} new"] * bool(came)
        if changed:
            parts.append(f"{changed} changed ({', '.join(sorted(columns))})")
        if parts:
            lines.append(f"  {table}: {', '.join(parts)}")
    return lines, lost


def compare(udid, bundle_id, backup):
    before = read(Path(backup), tables)
    if not before:
        sys.exit("the backup has none of the app's tables, so there is nothing to compare")
    with tempfile.TemporaryDirectory() as after:
        copy(udid, bundle_id, stored_files(udid, bundle_id), Path(after))
        lines, lost = differences(before, read(Path(after), tables))
    rows = sum(map(len, before.values()))
    if not lines:
        print(f"the phone's data is as it was: {rows} rows in {len(before)} tables")
        return
    print(f"the phone's data after the install, against {rows} rows before:", *lines, sep="\n")
    if lost:
        sys.exit(f"rows have gone from the phone. What it had is in {backup}")


if __name__ == "__main__":
    os.umask(0o077)
    commands = {"back-up": back_up, "compare": compare}
    if len(sys.argv) != 5 or sys.argv[1] not in commands:
        sys.exit(__doc__)
    commands[sys.argv[1]](*sys.argv[2:])
