#!/usr/bin/env python3
"""`scripts/device.sh`'s arguments, its turn to a link when no iPhone is in reach, and the backup
and comparison around an install, with `xcrun` and `xcodebuild` replaced by stand-ins that record
each call: no build, no phone, no network.

    python3 scripts/device-test.py
"""
import fcntl
import json
import os
import plistlib
import shutil
import sqlite3
import subprocess
import tempfile
import unittest
from contextlib import closing
from pathlib import Path

DEVICE = Path(__file__).resolve().with_name("device.sh")
STAND_IN = """#!/bin/bash
echo "$(basename "$0") $*" >> "$CALLS"
case "$(basename "$0") $*" in
    "xcrun devicectl list devices"*) echo "${DEVICES:-$NO_DEVICES}" ;;
    *) exit 1 ;;
esac
"""


def device(kind, udid, name, transport):
    return {"properties": {
        "hardware": {"deviceType": kind, "udid": udid, "reality": "physical"},
        "connection": {"pairingState": "paired", "transportType": transport,
                       "state": "connected"},
        "state": {"name": name},
    }}


PHONE_AND_WATCH = json.dumps({"result": {"devices": [
    device("iPhone", "PHONE-1", "Test iPhone", "wired"),
    device("appleWatch", "WATCH-1", "Test Watch", None),
]}})


class StandIns(unittest.TestCase):
    device = DEVICE

    def setUp(self):
        self.dir = tempfile.TemporaryDirectory()
        self.calls = Path(self.dir.name) / "calls"
        self.calls.touch()
        tools = Path(self.dir.name) / "bin"
        tools.mkdir()
        for name in ("xcrun", "xcodebuild"):
            (tools / name).write_text(STAND_IN)
            (tools / name).chmod(0o755)
        # No wrangler on this PATH, so a run that reaches the link stops before it archives.
        self.env = {"PATH": f"{tools}:/usr/bin:/bin", "HOME": os.environ["HOME"],
                    "CALLS": str(self.calls), "PLUSPLUS_OLDER_SCHEMA": "1",
                    # Its stand-in builds are in no real build's way.
                    "PLUSPLUS_NO_BUILD_SLOT": "1",
                    "NO_DEVICES": '{"result": {"devices": []}}',
                    "PLUSPLUS_BUILDS_WORKER": "builds", "PLUSPLUS_BUILDS_HOST": "builds.example"}

    def tearDown(self):
        self.dir.cleanup()

    def run_device(self, *args):
        return subprocess.run([str(self.device), *args], env=self.env, capture_output=True,
                              text=True, timeout=60)


class Arguments(StandIns):
    def test_an_unknown_argument_prints_usage_and_builds_nothing(self):
        for argument in ("--link", "--bogus"):
            result = self.run_device(argument)
            self.assertEqual(result.returncode, 64, argument)
            self.assertEqual(result.stdout, "", argument)
            self.assertIn("usage: scripts/device.sh [--list | --schema | [--from", result.stderr,
                          argument)
            # What to do next: run it with no flag, since the link needs no flag.
            self.assertIn("makes an install link itself when no iPhone is in reach", result.stderr,
                          argument)
            self.assertEqual(self.calls.read_text(), "", argument)

    def test_the_list_holds_the_phone_in_reach_and_never_its_watch(self):
        self.env["DEVICES"] = PHONE_AND_WATCH
        result = self.run_device("--list")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout, "PHONE-1\tTest iPhone\n")

    def test_with_no_iphone_in_reach_it_turns_to_a_link_unasked(self):
        result = self.run_device("Try it.")
        self.assertIn("no iPhone available, so making an install link", result.stdout)
        self.assertEqual(result.returncode, 69, result.stderr)
        self.assertIn("wrangler is not installed", result.stderr)
        self.assertNotIn("xcodebuild", self.calls.read_text())


MODEL = """import SwiftData

/// The newest shape.
enum StoreSchemaV2: VersionedSchema {
    static let versionIdentifier = Schema.Version(2, 0, 0)

    @Model
    final class StoredThing {
        var name = ""
    }
}
"""


class ScratchRepository(StandIns):
    """Runs a copy of the scripts in a repository whose store declares versions 1 and 2, so a
    build leaves this checkout's results alone."""

    def setUp(self):
        super().setUp()
        root = Path(self.dir.name) / "repo"
        (root / "scripts").mkdir(parents=True)
        (root / "App").mkdir()
        for name in ("device.sh", "common.sh", "build-slots.py", "phone-data.py"):
            shutil.copy2(DEVICE.parent / name, root / "scripts" / name)
        subprocess.run(["git", "init", "-q", str(root)], check=True)
        self.store = root / "Packages/Sources/WorkoutStore"
        self.store.mkdir(parents=True)
        (self.store / "StoreSchemaV1.swift").write_text(
            "enum StoreSchemaV1 { static let v = Schema.Version(1, 0, 0) }\n")
        (self.store / "StoreSchemaV2.swift").write_text(MODEL)
        self.device = root / "scripts/device.sh"
        self.record = root / ".build/phone-schema"
        self.root = root

    def git(self, *args):
        subprocess.run(["git", "-C", str(self.root), "-c", "user.name=T", "-c", "user.email=t@t",
                        *args], check=True, capture_output=True)

    def run_device(self, *args):
        return super().run_device(*(args or ("Try it.",)))


class Build(ScratchRepository):
    def test_with_an_iphone_in_reach_it_builds_for_an_iphone_and_no_simulator(self):
        self.env["DEVICES"] = PHONE_AND_WATCH
        # No signing key there, so none is read.
        self.env["HOME"] = self.dir.name
        self.run_device()
        builds = [c for c in self.calls.read_text().splitlines() if c.startswith("xcodebuild ")]
        self.assertEqual(len(builds), 1, builds)
        self.assertIn(" -destination generic/platform=iOS ", builds[0])


class BuildNote(ScratchRepository):
    """What the build says about itself, read from App/ as xcodebuild runs."""

    def setUp(self):
        super().setUp()
        self.env["DEVICES"] = PHONE_AND_WATCH
        self.env["HOME"] = self.dir.name
        self.seen = Path(self.dir.name) / "seen.json"
        self.env["SEEN"] = str(self.seen)
        self.env["NOTE"] = str(self.root / "App/BuildNote.json")
        (Path(self.dir.name) / "bin/xcodebuild").write_text(
            '#!/bin/bash\ncp "$NOTE" "$SEEN"\nexit 1\n')
        (self.root / ".gitignore").write_text(".build/\nApp/BuildNote.json\n")
        self.git("add", ".")
        self.git("commit", "-qm", "Start")
        self.git("update-ref", "refs/remotes/origin/main", "HEAD")
        self.git("checkout", "-qb", "new-rest")

    def note(self, *args):
        result = self.run_device(*args)
        self.assertTrue(self.seen.exists(), result.stderr)
        self.assertFalse((self.root / "App/BuildNote.json").exists())
        return json.loads(self.seen.read_text())

    def bare(self):
        return StandIns.run_device(self)

    def session(self, **fields):
        sessions = Path(self.dir.name) / ".claude/sessions"
        sessions.mkdir(parents=True)
        self.env["CLAUDE_CODE_SESSION_ID"] = "local-1"
        (sessions / "1.json").write_text(json.dumps({"sessionId": "local-1", **fields}))
        (sessions / "2.json").write_text(json.dumps({"sessionId": "other", "name": "Other"}))
        (sessions / "3.json").write_text("not json")

    def test_it_holds_each_line_the_branch_and_what_main_has_that_it_lacks(self):
        self.git("checkout", "-q", "--detach")
        self.git("commit", "-q", "--allow-empty", "-m", "Fix the ruler")
        self.git("update-ref", "refs/remotes/origin/main", "HEAD")
        self.git("checkout", "-q", "new-rest")
        # main's commit changes no file, so this one keeps the trees apart.
        (self.root / "App/Rest.swift").write_text("")
        self.git("add", ".")
        self.git("commit", "-qm", "Rest")
        note = self.note("Rests count up.", 'Try "End" mid-rest.')
        self.assertEqual(note["title"], "new-rest")
        self.assertNotIn("session", note)
        self.assertTrue(note["message"].startswith(
            '• Rests count up.\n• Try "End" mid-rest.\n\n'
            "Main has, and this build lacks:\n• Fix the ruler\n\nnew-rest, built "), note)

    def test_only_a_build_that_is_main_goes_without_a_line(self):
        result = self.bare()
        self.assertTrue(json.loads(self.seen.read_text())["message"]
                        .startswith("The same as main."), result.stderr)
        self.seen.unlink()
        (self.root / "App/New.swift").write_text("")
        result = self.bare()
        self.assertEqual(result.returncode, 64)
        self.assertIn("say what this build is", result.stderr)
        self.assertFalse(self.seen.exists())

    def test_it_names_and_links_the_session_running_it(self):
        self.session(name="Fix rests", bridgeSessionId="cse_abc")
        note = self.note("Try it.")
        self.assertEqual(note["title"], "Fix rests")
        self.assertEqual(note["session"], "https://claude.ai/code/session_abc")

    def test_a_session_off_remote_control_is_named_with_no_link(self):
        self.session(name="Fix rests")
        note = self.note("Try it.")
        self.assertEqual(note["title"], "Fix rests")
        self.assertNotIn("session", note)

    def test_a_session_with_a_made_up_name_must_pass_the_threads(self):
        self.session(name="plusplus-1", nameSource="derived", bridgeSessionId="cse_abc")
        result = self.run_device("Try it.")
        self.assertEqual(result.returncode, 64)
        self.assertIn("--from ", result.stderr)
        self.assertFalse(self.seen.exists())
        thread = "https://claude.ai/code/project/p?thread=t"
        note = self.note("--from", "Fix rests", thread, "Try it.")
        self.assertEqual(note["title"], "Fix rests")
        self.assertEqual(note["session"], thread)


class SchemaGuard(ScratchRepository):
    """The guard against a build that can't read the phone's store."""

    def setUp(self):
        super().setUp()
        del self.env["PLUSPLUS_OLDER_SCHEMA"]

    def record_this_build(self):
        models = self.run_device("--schema").stdout.split()
        borrowed = [m for m in models if m.startswith("Store")]
        versions = [m for m in models if m not in borrowed]
        self.assertEqual(versions[-1].split("=")[0], "2.0.0")
        self.record.parent.mkdir(exist_ok=True)
        self.record.write_text(
            f"2.0.0\tother-branch\t{','.join(versions)}\n{','.join(borrowed)}\n")

    def change_the_model(self):
        (self.store / "StoreSchemaV2.swift").write_text(
            MODEL.replace('var name = ""', 'var name = ""\n        var note: String?'))

    def assert_refused(self, result, reason):
        self.assertEqual(result.returncode, 65, result.stderr)
        self.assertIn(reason, result.stderr)
        self.assertEqual(self.calls.read_text(), "")

    def assert_passed(self, result):
        self.assertIn("no iPhone available", result.stdout, result.stderr)

    def test_the_same_version_with_another_model_is_refused(self):
        self.record_this_build()
        self.change_the_model()
        self.assert_refused(self.run_device(),
                            "lacks its 2.0.0 or declares another model under that number")
        self.env["PLUSPLUS_OLDER_SCHEMA"] = "1"
        self.assert_passed(self.run_device())

    def test_a_newer_version_over_another_model_of_the_phones_is_refused(self):
        self.record_this_build()
        self.change_the_model()
        (self.store / "StoreSchemaV3.swift").write_text(
            "enum StoreSchemaV3 { static let v = Schema.Version(3, 0, 0) }\n")
        self.assert_refused(self.run_device(), "lacks its 2.0.0")

    def test_the_same_model_passes_whatever_its_comments_and_extensions(self):
        self.record_this_build()
        (self.store / "StoreSchemaV2.swift").write_text(
            MODEL.replace("    @Model", "\n    // Why it is shaped so.\n    @Model")
            + "\nextension StoreSchemaV2.StoredThing {\n    var shown: String { name }\n}\n")
        self.assert_passed(self.run_device())

    def test_a_build_without_the_oldest_versions_passes_while_the_newest_matches(self):
        self.record_this_build()
        (self.store / "StoreSchemaV1.swift").unlink()
        self.assert_passed(self.run_device())
        self.calls.write_text("")
        self.change_the_model()
        self.assert_refused(self.run_device(), "lacks its 2.0.0")

    def test_a_build_whose_oldest_version_is_past_the_phones_is_refused(self):
        self.record_this_build()
        for name in ("StoreSchemaV1.swift", "StoreSchemaV2.swift"):
            (self.store / name).unlink()
        (self.store / "StoreSchemaV3.swift").write_text(
            "enum StoreSchemaV3 { static let v = Schema.Version(3, 0, 0) }\n")
        self.assert_refused(self.run_device(), "lacks its 2.0.0")

    def test_a_changed_model_borrowed_from_a_removed_version_is_refused(self):
        holder = self.store / "StoreSchemaV1.swift"
        holder.write_text("enum StoreSchemaV1 {\n    class StoredThing {}\n}\n")
        self.record_this_build()
        self.assert_passed(self.run_device())
        self.calls.write_text("")
        holder.write_text("enum StoreSchemaV1 {\n    class StoredThing { var note = 1 }\n}\n")
        self.assert_refused(self.run_device(), "lacks its StoreSchemaV1")
        # Gone from this build: the version that borrowed it is checked instead.
        holder.unlink()
        self.assert_passed(self.run_device())

    def test_a_record_without_models_is_checked_by_its_version_alone(self):
        self.record.parent.mkdir()
        self.record.write_text("2.0.0\tmain\n")
        self.assert_passed(self.run_device())
        self.record.write_text("3.0.0\tmain\n")
        self.calls.write_text("")
        self.assert_refused(self.run_device(), "has schema 3.0.0 from main, and this build lacks")


# A phone whose app has one store, at $STORE. An install runs $ON_INSTALL on it.
PHONE = """#!/bin/bash
echo "$(basename "$0") $*" >> "$CALLS"
case "$*" in
    "devicectl list devices"*) echo "$DEVICES" ;;
    "devicectl device info apps"*) echo "{\\"result\\": {\\"apps\\": [${HAS_APP-1}]}}" ;;
    "devicectl device info processes"*)
        echo '{"result": {"runningProcesses": [{"executable": "'"${RUNNING-/x/PlusPlus.app/PlusPlus}"'"}]}}' ;;
    "devicectl device info files"*)
        echo '{"result": {"files": [{"relativePath": "'"${KEPT_AT:-Application Support}"'/PlusPlus.store"}]}}' ;;
    "devicectl device copy from"*)
        [ -z "${COPY_FAILS:-}" ] || exit 1
        [ -z "${KEEPS_WRITING:-}" ] || sqlite3 "$STORE" "UPDATE ZSTOREDWORKOUT SET ZNAME = ZNAME || '.'"
        while [ "$1" != --destination ]; do shift; done
        cp "$STORE" "$2" && echo '{"result": {}}' ;;
    "devicectl device install app"*) eval "${ON_INSTALL:-}" ;;
    "devicectl device process launch"*) [ -z "${LOCKED:-}" ] || exit 1; eval "${ON_LAUNCH:-}" ;;
    *) exit 1 ;;
esac
"""
BUILD = """#!/bin/bash
mkdir -p "$BUILT/Watch" && touch "$BUILT/Info.plist"
"""
# The PR check runs these on Linux, which has no plutil and may have no sqlite3.
PLUTIL = """#!/bin/bash
echo com.example.app
"""
SQLITE = """#!/usr/bin/env python3
import sqlite3, sys
store = sqlite3.connect(sys.argv[1])
store.executescript(sys.argv[2])
store.close()
"""


class PhonesData(ScratchRepository):
    """The store is copied off the phone before an install, and compared after it."""

    def setUp(self):
        super().setUp()
        tools = Path(self.dir.name) / "bin"
        (tools / "xcrun").write_text(PHONE)
        (tools / "xcodebuild").write_text(BUILD)
        for name, script in (("plutil", PLUTIL), ("sqlite3", SQLITE)):
            (tools / name).write_text(script)
            (tools / name).chmod(0o755)
        self.phone = Path(self.dir.name) / "phone.store"
        self.backups = Path(self.dir.name) / "phone-backups"
        self.env.update(DEVICES=PHONE_AND_WATCH, HOME=self.dir.name, STORE=str(self.phone),
                        BUILT=str(self.root / ".build/device/Build/Products/Debug-iphoneos/PlusPlus.app"))
        self.env["PLUSPLUS_SETTLE_SECONDS"] = "0.5"
        self.sql("""
            CREATE TABLE Z_METADATA (Z_PLIST);
            CREATE TABLE ZSTOREDWORKOUT (Z_PK, Z_OPT, ZID, ZNAME);
            INSERT INTO ZSTOREDWORKOUT VALUES (1, 1, 'w', 'Secret');
            CREATE TABLE ZSTOREDWORKOUTSESSION (Z_PK, Z_OPT, ZID, ZENDEDAT, ZWORKOUT);
            INSERT INTO ZSTOREDWORKOUTSESSION VALUES (1, 1, 'a', 9, 1), (2, 1, 'b', 9, 1);
            """)
        self.set_version("2.0.0")

    def set_version(self, version):
        with closing(sqlite3.connect(self.phone)) as store, store:
            store.execute("DELETE FROM Z_METADATA")
            store.execute("INSERT INTO Z_METADATA VALUES (?)",
                          [plistlib.dumps({"NSStoreModelVersionIdentifiers": [version]})])

    def sql(self, script):
        with closing(sqlite3.connect(self.phone)) as store:
            store.executescript(script)

    def on_install(self, statement):
        self.env["ON_INSTALL"] = f'sqlite3 "$STORE" "{statement}"'

    def installs(self):
        return self.calls.read_text().count("device install app --quiet --device PHONE-1")

    def assert_refused(self, result, status, reason):
        self.assertEqual(result.returncode, status, result.stdout + result.stderr)
        self.assertIn(reason, result.stderr)
        self.assertIn("not installed: ", result.stderr)
        self.assertEqual(self.installs(), 0)

    def test_it_backs_up_installs_and_says_the_data_is_as_it_was(self):
        result = self.run_device()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.installs(), 1)
        self.assertIn("the phone's data is as it was: 3 rows in 2 tables", result.stdout)
        [backup] = self.backups.iterdir()
        self.assertEqual((backup / "PlusPlus.store").read_bytes(), self.phone.read_bytes())
        self.assertEqual(backup.stat().st_mode & 0o077, 0)

    def test_it_says_whose_build_it_replaced_unless_it_has_that_branchs_commits(self):
        (self.root / ".gitignore").write_text(".build/\nApp/BuildNote.json\n")
        self.git("add", ".")
        self.git("commit", "-qm", "Start")
        self.git("branch", "swap")
        self.git("checkout", "-qb", "practice")
        versions = "1.0.0=a,2.0.0=b"
        self.record.parent.mkdir(exist_ok=True)
        self.record.write_text(f"2.0.0\tswap\t{versions}\n\n")
        said = "this build replaced the one from swap, and lacks its commits"
        # Swap's commits are all here.
        self.assertNotIn(said, self.run_device().stdout)
        self.assertEqual(self.record.read_text().split("\t")[1], "practice")
        self.git("checkout", "-q", "swap")
        (self.root / "Swap.swift").write_text("")
        self.git("add", ".")
        self.git("commit", "-qm", "Swap an exercise")
        self.git("checkout", "-q", "practice")

        def says(theirs):
            self.record.write_text(f"2.0.0\t{theirs}\t{versions}\n\n")
            # A backup is named for its second, and these installs come faster.
            shutil.rmtree(self.backups)
            result = self.run_device()
            self.assertEqual(result.returncode, 0, result.stderr)
            return said in result.stdout

        self.assertTrue(says("swap"))
        self.assertFalse(says("practice"))
        # Swap is squashed onto main: its work is main's, whose absence has a line of its own.
        self.git("checkout", "-q", "--detach", "practice")
        (self.root / "Swap.swift").write_text("")
        self.git("add", ".")
        self.git("commit", "-qm", "Swap an exercise (#1)")
        self.git("update-ref", "refs/remotes/origin/main", "HEAD")
        self.git("checkout", "-q", "practice")
        self.assertFalse(says("swap"))

    def test_it_names_what_changed_and_never_a_value(self):
        # Renumbered too, as a migration may: a row, and a link to one, is known by its own id.
        self.on_install("UPDATE ZSTOREDWORKOUT SET Z_PK = 11, Z_OPT = 2, ZNAME = 'Hush'; "
                        "UPDATE ZSTOREDWORKOUTSESSION SET ZWORKOUT = 11")
        result = self.run_device()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("3 rows before:\n  ZSTOREDWORKOUT: 1 changed (ZNAME)\n", result.stdout)
        self.assertNotIn("SESSION", result.stdout)
        self.assertNotRegex(result.stdout + result.stderr, "Secret|Hush")

    def test_a_row_or_a_column_gone_after_the_install_fails_the_run(self):
        self.on_install("DELETE FROM ZSTOREDWORKOUTSESSION WHERE Z_PK = 1; "
                        "ALTER TABLE ZSTOREDWORKOUT RENAME COLUMN ZNAME TO ZTITLE")
        result = self.run_device()
        self.assertEqual(result.returncode, 1)
        self.assertIn("ZSTOREDWORKOUTSESSION: 1 gone", result.stdout)
        self.assertIn("ZSTOREDWORKOUT: values gone (ZNAME)", result.stdout)
        self.assertIn("something has gone from the phone", result.stderr)

    def test_a_link_emptied_by_the_install_fails_the_run(self):
        self.on_install("UPDATE ZSTOREDWORKOUTSESSION SET ZWORKOUT = NULL")
        result = self.run_device()
        self.assertEqual(result.returncode, 1)
        self.assertIn("ZSTOREDWORKOUTSESSION: values gone (ZWORKOUT)", result.stdout)

    def test_a_build_that_crashes_as_it_opens_is_no_pass(self):
        self.env["RUNNING"] = "/x/Other.app/Other"
        result = self.run_device()
        self.assertEqual(result.returncode, 1)
        self.assertIn("PlusPlus is not running", result.stderr)
        self.assertNotIn("as it was:", result.stdout)

    def test_a_row_twice_under_one_id_is_counted(self):
        self.on_install("INSERT INTO ZSTOREDWORKOUTSESSION VALUES (3, 1, 'b', 9, 1)")
        self.assertIn("ZSTOREDWORKOUTSESSION: 1 new", self.run_device().stdout)

    def test_a_locked_phone_is_never_called_checked(self):
        self.env["LOCKED"] = "1"
        result = self.run_device()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("NOT CHECKED", result.stdout)
        self.assertNotIn("as it was", result.stdout)

    def test_a_store_the_app_never_brought_to_the_builds_version_is_no_pass(self):
        self.set_version("1.0.0")
        result = self.run_device()
        self.assertEqual(result.returncode, 1)
        self.assertIn("it may not have opened it", result.stderr)

    def test_a_store_being_written_is_not_taken_for_a_backup(self):
        self.env["KEEPS_WRITING"] = "1"
        self.assert_refused(self.run_device(), 65, "the app kept writing to it")
        self.assertEqual(list(self.backups.iterdir()), [])

    def test_only_the_store_the_app_uses_is_backed_up(self):
        self.env["KEPT_AT"] = "Application Support/Elsewhere"
        self.assert_refused(self.run_device(), 65, "there is no PlusPlus.store where it keeps one")

    def test_a_store_it_cannot_read_after_the_install_is_no_pass(self):
        self.env["ON_INSTALL"] = 'echo broken > "$STORE"'
        result = self.run_device()
        self.assertEqual(result.returncode, 1)
        self.assertIn("could not read the store", result.stderr)
        self.assertNotIn("as it was", result.stdout)

    def test_a_workout_in_progress_stops_the_install(self):
        self.sql("UPDATE ZSTOREDWORKOUTSESSION SET ZENDEDAT = NULL WHERE Z_PK = 2")
        self.assert_refused(self.run_device(), 65, "a workout is in progress on the phone")

    def test_a_backup_that_fails_stops_the_install_and_leaves_no_half(self):
        self.env["COPY_FAILS"] = "1"
        self.assert_refused(self.run_device(), 65, "devicectl could not read the phone")
        self.assertEqual(list(self.backups.iterdir()), [])

    def test_a_phone_without_the_app_has_nothing_to_back_up(self):
        self.env["HAS_APP"] = ""
        result = self.run_device()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.installs(), 1)
        self.assertFalse(self.backups.exists())
        self.assertIn("nothing to back up", result.stderr)
        self.assertIn("--include-all-apps", self.calls.read_text())

    def test_a_second_install_at_once_is_refused(self):
        (self.root / ".build").mkdir(exist_ok=True)
        with open(self.root / ".build/phone-install.lock", "w") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            self.assert_refused(self.run_device(), 75, "another install onto the phone is running")

    def test_an_install_that_fails_is_never_a_success_even_with_a_link(self):
        self.env["ON_INSTALL"] = "exit 1"
        # The link itself, made: what needs the network is another test's.
        script = self.device.read_text()
        self.device.write_text(script.replace("SESSION_TITLE= SESSION_LINK=",
                                              "install_link() { echo made a link; }\nSESSION_TITLE= SESSION_LINK=", 1))
        result = self.run_device()
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertIn("made a link", result.stdout)
        self.assertIn("NOT INSTALLED on Test iPhone", result.stderr)


if __name__ == "__main__":
    unittest.main()
