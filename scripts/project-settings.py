#!/usr/bin/env python3
"""Takes the build settings Xcode writes into the project file back out.

    scripts/project-settings.py strip            # PlusPlus.xcodeproj/project.pbxproj
    scripts/project-settings.py strip <pbxproj>  # another project file

Settings live in Config/*.xcconfig, and scripts/lint.sh fails on one in the project file. Making a
target from a template, or opening a target's General tab, writes some in. `strip` removes every
setting from every `buildSettings` block, single-line or a list, and touches nothing else, printing
each with its target and configuration: check that Config/ holds the ones worth keeping. It writes
only a file `plutil -lint` can read, so it runs on a Mac.

Tests: python3 scripts/project-settings-test.py, which scripts/test.sh runs.
"""
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PROJECT = ROOT / "PlusPlus.xcodeproj" / "project.pbxproj"

# Settings the project file keeps. The Live Activity's template wrote this one, and
# Config/LiveActivity.xcconfig states it too, so it changes nothing either way.
KEPT = {"LD_RUNPATH_SEARCH_PATHS[sdk=macosx*]"}

BLOCK = re.compile(r"^(\t*)buildSettings = \{\n(.*?)^\1\};\n", re.M | re.S)
CONFIGURATION = re.compile(r"^\t\t(\w+) /\* (.+?) \*/ = \{\n\t\t\tisa = XCBuildConfiguration;", re.M)
CONFIGURATION_LIST = re.compile(
    r'/\* Build configuration list for \w+ "([^"\n]+)" \*/ = \{\n.*?buildConfigurations = \(\n(.*?)\);',
    re.S)


def settings(body, indent):
    """Each setting in a buildSettings block's body, as (name, its lines). A list's runs to `);`."""
    # A setting starts at the block's own indent plus one, and ends at a `;` on a line there.
    value = rf"(?:[^\n]*;\n|\(\n(?:{indent}\t\t[^\n]*\n)*{indent}\t\);\n)"
    setting = re.compile(rf'{indent}\t("?)([^\s"]+)\1 = {value}')
    position = 0
    while position < len(body):
        match = setting.match(body, position)
        if not match:
            raise ValueError(f"can't read the setting at {body[position:].splitlines()[0].strip()!r}")
        yield match[2], match[0]
        position = match.end()


def strip(text):
    """The project file without its settings, and a line for each one removed."""
    owners = {identifier: name for name, members in CONFIGURATION_LIST.findall(text)
              for identifier in re.findall(r"^\s*(\w+)", members, re.M)}
    configurations = [(m.start(), owners.get(m[1], "no target"), m[2])
                      for m in CONFIGURATION.finditer(text)]
    removed = []

    def emptied(block):
        owner, configuration = next(
            (c[1:] for c in reversed(configurations) if c[0] < block.start()), ("no target", "?"))
        kept = ""
        for name, lines in settings(block[2], block[1]):
            if name in KEPT:
                kept += lines
            else:
                removed.append(f"{owner}, {configuration}: {' '.join(lines.split())}")
        return f"{block[1]}buildSettings = {{\n{kept}{block[1]}}};\n"

    return BLOCK.sub(emptied, text), removed


def main(arguments):
    if not arguments or arguments[0] != "strip" or len(arguments) > 2:
        print(__doc__.strip(), file=sys.stderr)
        return 64
    path = Path(arguments[1]) if len(arguments) == 2 else PROJECT
    try:
        text, removed = strip(path.read_bytes().decode())
    except (OSError, ValueError) as error:
        print(f"{path}: {error}. Nothing was changed.", file=sys.stderr)
        return 1
    if not removed:
        print("No build settings to remove.")
        return 0
    # `-` reads stdin, so a result that doesn't parse is never written.
    parsed = subprocess.run(["plutil", "-lint", "-"], input=text.encode(), capture_output=True)
    if parsed.returncode != 0:
        reason = (parsed.stdout + parsed.stderr).decode().strip()
        print(f"{path}: doesn't parse without its settings: {reason}. Nothing was changed.",
              file=sys.stderr)
        return 1
    path.write_bytes(text.encode())
    print("\n".join(removed))
    print(f"Removed {len(removed)}. Check that Config/*.xcconfig holds each one worth keeping.")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
