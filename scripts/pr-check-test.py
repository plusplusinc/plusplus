#!/usr/bin/env python3
"""`scripts/pr-check.sh reverts` against branches built in a temporary repository, its `body`
check, what `wait` says of a run that never started (over a stand-in `gh`), and the no-code
list's coverage of scripts/: no network.

    python3 scripts/pr-check-test.py

The replay is #136's case: a branch cut from main, main gaining a commit meanwhile (#134, a line
of Swift and a snapshot), and the branch squashed with `git reset --soft` onto the newer main, so
its stale copies undo that commit.
"""
import json
import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

CHECK = Path(__file__).resolve().with_name("pr-check.sh")
LIST = CHECK.parent.parent / ".github" / "no-code-paths"
GIT_ENV = {"GIT_AUTHOR_NAME": "t", "GIT_AUTHOR_EMAIL": "t@example.com",
           "GIT_COMMITTER_NAME": "t", "GIT_COMMITTER_EMAIL": "t@example.com"}
ROW = "struct RailRow {\n    let dot = Dot()\n    var body: some View { dot }\n}\n"
LANDED = "struct RailRow {\n    let dot = Dot()\n    var body: some View { dot.fixed() }\n}\n"


class Reverts(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.TemporaryDirectory()
        self.repo = Path(self.dir.name)
        self.git("init", "-q", "-b", "main")
        self.write("RailRow.swift", ROW)
        self.write("row.png", b"\x89PNG old")
        self.write("common.sh", "boot() {\n    simctl boot\n}\n")
        self.commit("Start")
        # The branch's session starts here, as #136's did from #133.
        self.git("switch", "-q", "-c", "tooling")
        self.write("common.sh", "boot() {\n    cap_boots\n    simctl boot\n}\n")
        self.commit("Cap how many boot at once")
        # Meanwhile main gains #134.
        self.git("switch", "-q", "main")
        self.write("RailRow.swift", LANDED)
        self.write("row.png", b"\x89PNG new")
        self.commit("Keep the dot in place (#134)")
        self.landed = self.git("rev-parse", "HEAD")
        self.git("switch", "-q", "tooling")

    def tearDown(self):
        self.dir.cleanup()

    def git(self, *args):
        return subprocess.run(["git", *args], cwd=self.repo, env={**os.environ, **GIT_ENV}, capture_output=True, text=True,
                              check=True).stdout.strip()

    def write(self, name, content):
        path = self.repo / name
        path.write_bytes(content if isinstance(content, bytes) else content.encode())

    def commit(self, message):
        self.git("add", "-A")
        self.git("commit", "-q", "-m", message)

    def check(self):
        return subprocess.run(["bash", str(CHECK), "reverts", "main", "HEAD"], cwd=self.repo,
                              capture_output=True, text=True)

    def test_a_squash_onto_the_newer_main_fails_naming_what_it_undoes(self):
        self.git("reset", "--soft", "main")
        self.commit("Cap how many boot at once")
        result = self.check()
        self.assertEqual(result.returncode, 1, result.stdout)
        self.assertIn("Keep the dot in place (#134): undone in RailRow.swift, row.png", result.stderr)
        self.assertIn("merge origin/main", result.stderr)

    def test_a_branch_brought_up_to_date_by_a_merge_passes(self):
        self.git("merge", "-q", "--no-edit", "main")
        result = self.check()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("reverts nothing", result.stdout)

    def test_a_merged_branch_squashed_onto_its_merge_base_passes(self):
        self.git("merge", "-q", "--no-edit", "main")
        self.git("reset", "--soft", self.git("merge-base", "HEAD", "main"))
        self.commit("Cap how many boot at once")
        self.assertEqual(self.check().returncode, 0)

    def test_a_branch_behind_main_passes(self):
        # Its diff, from the merge base, leaves #134's lines alone; the ruleset makes it merge
        # main before it lands.
        self.assertEqual(self.check().returncode, 0)

    def test_a_follow_up_that_changes_some_of_the_commits_lines_passes(self):
        self.git("merge", "-q", "--no-edit", "main")
        self.write("RailRow.swift", LANDED.replace("let dot = Dot()", "let dot = Dot(size: 8)"))
        self.commit("Size the dot")
        self.assertEqual(self.check().returncode, 0)

    def test_a_revert_made_with_git_revert_passes(self):
        self.git("merge", "-q", "--no-edit", "main")
        self.git("revert", "--no-edit", self.landed)
        self.assertEqual(self.check().returncode, 0, self.check().stderr)

    def test_a_rename_of_every_line_the_commit_added_fails_until_it_says_it_rewrites_it(self):
        # #249's shape: #233 only added two lines to a file, and a rename changed both.
        asking = "    /// Whether the alert shows.\n    @State var isAskingToDeleteRoutine = false\n"
        self.land("Ask before deleting (#233)", {"RailRow.swift": LANDED[:-2] + asking + "}\n"})
        added = self.git("rev-parse", "main")
        self.git("merge", "-q", "--no-edit", "main")
        renamed = asking.replace("alert", "question").replace("Routine", "Workout")
        self.write("RailRow.swift", LANDED[:-2] + renamed + "}\n")
        self.commit("Call the plan a workout")
        result = self.check()
        self.assertEqual(result.returncode, 1)
        self.assertIn("This rewrites commit", result.stderr)
        self.git("commit", "-q", "--allow-empty", "-m", f"Note it\n\nThis rewrites commit {added[:9]}.")
        self.assertEqual(self.check().returncode, 0, self.check().stderr)

    def test_lines_the_commit_added_indented_anew_pass_and_a_stale_copy_still_fails(self):
        # #497's shape: the one line #496 added to a file moved into a helper, a level deeper.
        asking = "    @State var isAskingToDeleteRoutine = false\n"
        self.land("Ask before deleting (#233)", {"RailRow.swift": LANDED[:-2] + asking + "}\n"})
        self.git("merge", "-q", "--no-edit", "main")
        self.write("RailRow.swift", LANDED[:-2] + "    struct Asking {\n    " + asking + "    }\n}\n")
        self.commit("Hold the question in a type of its own")
        self.assertEqual(self.check().returncode, 0, self.check().stderr)
        self.write("RailRow.swift", LANDED.replace("\n    ", "\n        "))
        self.commit("Put the row from before the question back, indented anew")
        result = self.check()
        self.assertEqual(result.returncode, 1)
        self.assertIn("Ask before deleting (#233): undone in RailRow.swift", result.stderr)

    def test_a_revert_by_hand_fails(self):
        self.git("merge", "-q", "--no-edit", "main")
        self.write("RailRow.swift", ROW)
        self.commit("Put the old row back")
        result = self.check()
        self.assertEqual(result.returncode, 1)
        self.assertIn("undone in RailRow.swift", result.stderr)

    def land(self, message, files):
        """Commits files to main, as a later PR would, None deleting one, and leaves the branch
        checked out."""
        self.git("switch", "-q", "main")
        for name, content in files.items():
            if content is None:
                self.git("rm", "-q", name)
            else:
                self.write(name, content)
        self.commit(message)
        self.git("switch", "-q", "tooling")

    def land_playback(self):
        # #174's shape: a new type and its tests, and the screen that uses it.
        self.land("Give the workout one home (#174)", {
            "Playback.swift": "struct Playback {\n    var queue: [Int] = []\n}\n",
            "PlaybackTests.swift": "@Test func drains() {\n    #expect(Playback().queue.isEmpty)\n}\n",
            "Screen.swift": "struct Screen {\n    let playback = Playback()\n}\n",
        })

    def test_deleting_files_a_recent_commit_added_passes_while_the_rest_of_it_stands(self):
        # PR 194's case: a type #174 added is replaced, so its file and tests go.
        self.land_playback()
        self.git("merge", "-q", "--no-edit", "main")
        self.git("rm", "-q", "Playback.swift", "PlaybackTests.swift")
        self.write("Screen.swift", "struct Screen {\n    let playback = Playback()\n    let phase = Phase()\n}\n")
        self.write("Phase.swift", "enum Phase {\n    case resting, logging\n}\n")
        self.commit("Replace the playback with a phase")
        result = self.check()
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_a_squash_onto_a_main_that_only_added_files_fails(self):
        # A stale squash deletes every file main added meanwhile: all of that commit is undone.
        self.land("Add the playback", {"Playback.swift": "struct Playback {}\n", "playback.png": b"\x89PNG"})
        self.git("reset", "--soft", "main")
        self.commit("Cap how many boot at once")
        result = self.check()
        self.assertEqual(result.returncode, 1, result.stdout)
        self.assertIn("Add the playback: undone in Playback.swift, playback.png", result.stderr)

    def test_a_squash_still_fails_when_main_has_since_dropped_the_commits_other_file(self):
        # What a later commit took away no longer stands, so it can't excuse the deletion.
        self.land("Add the playback", {"Playback.swift": "struct Playback {}\n", "Notes.md": "playback\n"})
        self.land("Drop the notes", {"Notes.md": None})
        self.git("reset", "--soft", "main")
        self.commit("Cap how many boot at once")
        result = self.check()
        self.assertEqual(result.returncode, 1, result.stdout)
        self.assertIn("Add the playback: undone in Playback.swift\n", result.stderr)

    def test_deleting_one_file_does_not_excuse_undoing_another(self):
        # The deletion passes; RailRow.swift, back to before #134, is judged as ever.
        self.land_playback()
        self.git("merge", "-q", "--no-edit", "main")
        self.git("rm", "-q", "Playback.swift")
        self.write("RailRow.swift", ROW)
        self.commit("Drop the playback")
        result = self.check()
        self.assertEqual(result.returncode, 1, result.stdout)
        self.assertIn("Keep the dot in place (#134): undone in RailRow.swift\n", result.stderr)
        self.assertNotIn("#174", result.stderr)

    def test_an_old_copy_brought_back_under_a_new_name_fails(self):
        # A stale branch that moved the file would bring the old copy back so; a move that is
        # meant keeps the lines main added, as the next test does. The commit's other file
        # stands, so only following the move catches it. Git finds a move by half the content
        # alike, which a file this short barely misses with one line changed, hence the rows.
        rail = "".join(f"    let row{n} = RailRow()\n" for n in range(8))
        old = f"struct Rail {{\n{rail}    var gap = 4\n}}\n"
        self.land("Add the rail", {"Rail.swift": old})
        self.land("Space the rows (#140)", {"Rail.swift": old.replace("gap = 4", "gap = 8"),
                                            "rail.png": b"\x89PNG spaced"})
        self.git("merge", "-q", "--no-edit", "main")
        self.git("rm", "-q", "Rail.swift")
        (self.repo / "Rail").mkdir()
        self.write("Rail/Rail.swift", old)
        self.commit("Move the rail")
        result = self.check()
        self.assertEqual(result.returncode, 1, result.stdout)
        self.assertIn("Space the rows (#140): undone in Rail.swift (at Rail/Rail.swift)\n", result.stderr)

    def test_a_move_that_keeps_mains_lines_passes(self):
        self.git("merge", "-q", "--no-edit", "main")
        (self.repo / "Rail").mkdir()
        self.git("mv", "RailRow.swift", "Rail/RailRow.swift")
        self.commit("Move the row")
        result = self.check()
        self.assertEqual(result.returncode, 0, result.stderr)


class Push(unittest.TestCase):
    """`push` in Reverts's repository, its branch and main's #134 pushed to a temporary origin."""

    git, write, commit = Reverts.git, Reverts.write, Reverts.commit

    def setUp(self):
        Reverts.setUp(self)
        self.origin = tempfile.TemporaryDirectory()
        self.addCleanup(self.origin.cleanup)
        self.addCleanup(self.dir.cleanup)
        origin = self.origin.name
        subprocess.run(["git", "init", "-q", "--bare", origin], check=True)
        self.git("remote", "add", "origin", origin)
        self.git("push", "-q", "origin", "main", "tooling")
        self.git("fetch", "-q", "origin")

    def push_check(self, *branch):
        return subprocess.run(["bash", str(CHECK), "push", *branch], cwd=self.repo,
                              capture_output=True, text=True)

    def test_a_detached_head_names_its_branch_and_is_checked_against_it(self):
        self.git("checkout", "-q", "--detach", "origin/main")
        result = self.push_check()
        self.assertEqual(result.returncode, 1)
        self.assertIn("name the branch", result.stderr)
        result = self.push_check("tooling")
        self.assertEqual(result.returncode, 1)
        self.assertIn("lacks commits that are on origin/tooling", result.stderr)

    def test_a_branch_brought_up_to_date_by_a_merge_passes_listing_its_files(self):
        self.git("merge", "-q", "--no-edit", "origin/main")
        result = self.push_check()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("common.sh", result.stdout)
        self.assertNotIn("RailRow.swift", result.stdout)

    def test_a_rebase_of_the_pushed_branch_fails(self):
        self.git("rebase", "-q", "origin/main")
        result = self.push_check()
        self.assertEqual(result.returncode, 1)
        self.assertIn("lacks commits that are on origin/tooling", result.stderr)

    def test_a_commit_someone_else_pushed_fails_until_merged(self):
        self.git("switch", "-q", "-c", "verifier", "origin/tooling")
        self.write("test.swift", "func testIt() {}\n")
        self.commit("Add a test")
        self.git("push", "-q", "origin", "verifier:tooling")
        self.git("switch", "-q", "tooling")
        self.assertEqual(self.push_check().returncode, 1)
        self.git("merge", "-q", "--no-edit", "origin/tooling")
        self.assertEqual(self.push_check().returncode, 0)

    def test_a_squash_onto_the_newer_main_fails_before_the_push(self):
        self.git("switch", "-q", "-c", "fresh")
        self.git("reset", "-q", "--soft", "origin/main")
        self.commit("Cap how many boot at once")
        result = self.push_check()
        self.assertEqual(result.returncode, 1)
        self.assertIn("Keep the dot in place (#134)", result.stderr)

    def test_start_pushes_an_empty_commit_to_a_branch_that_is_not_checked_out(self):
        tip = self.git("rev-parse", "origin/tooling")
        self.git("checkout", "-q", "--detach", "origin/main")
        result = subprocess.run(["bash", str(CHECK), "start", "tooling"], cwd=self.repo,
                                env={**os.environ, **GIT_ENV}, capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.git("fetch", "-q", "origin")
        pushed = self.git("rev-parse", "origin/tooling")
        self.assertEqual(self.git("rev-parse", f"{pushed}^"), tip)
        self.assertEqual(self.git("rev-parse", f"{pushed}^{{tree}}"), self.git("rev-parse", f"{tip}^{{tree}}"))
        self.assertEqual(self.git("rev-parse", "HEAD"), self.git("rev-parse", "origin/main"))


class Body(unittest.TestCase):
    """`scripts/pr-check.sh body`: the Card, Verified, and Friction lines the retro reads."""

    def check(self, text, author="mrdavidjcole"):
        return subprocess.run(["bash", str(CHECK), "body"], input=text, capture_output=True, text=True,
                              cwd=CHECK.parent, env={**os.environ, "PR_AUTHOR": author})

    def test_lines_and_headings_pass_crlf_included(self):
        for text in ("Summary.\n\nCard: none, asked in the session\n\nVerified: lint\n\nFriction: none\n",
                     "Summary.\r\n\r\nCard: part of [t](https://x?itemId=1)\r\n## Verified\r\n- lint\r\n## Friction\r\n- none\r\n",
                     "**Card:** x\n**Verified**: y\nVerified, the rest (abc): z\nFriction: none\n"):
            self.assertEqual(self.check(text).returncode, 0, text)

    def test_a_body_without_them_fails_naming_each(self):
        result = self.check("Today X. With this change, Y.\n\nChecked locally:\n- lint\n")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Card Verified Friction", result.stderr)

    def test_a_linked_card_says_whether_the_pr_ends_it(self):
        rest = "\n\nVerified: x\n\nFriction: none\n"
        self.assertEqual(self.check("Card: finishes [t](https://x?itemId=1)" + rest).returncode, 0)
        result = self.check("Card: [t](https://x?itemId=1)" + rest)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("part of [title](link)", result.stderr)

    def test_dependabots_own_body_passes_and_no_one_elses(self):
        dependabot = "Bumps the swift group with 1 update: swift-snapshot-testing.\n\nUpdates `x` from 1.19.4 to 1.19.5\n"
        self.assertEqual(self.check(dependabot, author="dependabot[bot]").returncode, 0)
        for author in ("dependabot", "renovate[bot]", ""):
            self.assertNotEqual(self.check(dependabot, author=author).returncode, 0, author)


class NotStarted(unittest.TestCase):
    """`scripts/pr-check.sh wait` on a commit Xcode Cloud never ran on names an earlier commit's
    failed run, which GitHub's list of the newest commit's checks does not show."""

    def setUp(self):
        self.folder = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.folder)
        # A stand-in `gh api <path> --jq <filter>`: prints the file named for the path, if any.
        gh = self.folder / "gh"
        gh.write_text('#!/bin/bash\nfile="$(dirname "$0")/$(echo "$2" | tr / _)"\n'
                      '[ -f "$file" ] && cat "$file"\nexit 0\n')
        gh.chmod(0o755)

    def answer(self, path, text):
        (self.folder / path.replace("/", "_")).write_text(text + "\n")

    def wait(self):
        env = {**os.environ, "PATH": f"{self.folder}:{os.environ['PATH']}", "GITHUB_REPOSITORY": "o/r",
               "PR_CHECK_START_MINUTES": "0", "PR_CHECK_POLL_SECONDS": "0"}
        env.pop("GITHUB_ACTIONS", None)
        return subprocess.run(["bash", str(CHECK), "wait", "merge000"], cwd=CHECK.parent, env=env,
                              capture_output=True, text=True)

    def test_an_earlier_commits_failed_run_is_named(self):
        # An update from main and an empty commit, neither with a run, over a commit whose run failed.
        self.answer("repos/o/r/commits/merge000", "empty000")
        self.answer("repos/o/r/commits/empty000", "failed00")
        self.answer("repos/o/r/commits/failed00/status", "failure\x1fBuild failed\x1fhttps://example.com/713")
        result = self.wait()
        self.assertEqual(result.returncode, 1)
        self.assertIn("has not started on merge000", result.stderr)
        self.assertIn("last run on this branch, on failed00, failed", result.stderr)
        self.assertIn("https://example.com/713", result.stderr)

    def test_an_earlier_run_that_passed_or_no_run_adds_nothing(self):
        self.answer("repos/o/r/commits/merge000", "passed00")
        self.answer("repos/o/r/commits/passed00/status", "success\x1f\x1fhttps://example.com/712")
        for _ in range(2):
            result = self.wait()
            self.assertEqual(result.returncode, 1)
            self.assertIn("has not started on merge000", result.stderr)
            self.assertNotIn("last run", result.stderr)
            (self.folder / "repos_o_r_commits_merge000").unlink(missing_ok=True)


class NoCodeList(unittest.TestCase):
    """Every script is on .github/no-code-paths or named in its "Not listed" lines, so a new one
    no build runs never starts an Xcode Cloud run by being forgotten (#137's pr-media.sh did)."""

    def test_every_script_is_listed_or_named_as_not(self):
        lines = LIST.read_text().splitlines()
        entries = {line.strip() for line in lines if line.strip() and not line.startswith("#")}
        comments = " ".join(line for line in lines if line.startswith("#"))
        for script in sorted(path for path in CHECK.parent.iterdir() if path.is_file()):
            listed = {"scripts/", "scripts/" + script.name, script.name} & entries
            named = "scripts/" + script.name in comments
            self.assertTrue(listed or named, f"scripts/{script.name} is neither on .github/no-code-paths "
                            "nor named there as not listed: list it if no build or test reads it")

    def test_a_pr_touching_only_the_script_tests_routes_as_docs(self):
        # The list as this checkout has it, committed where `classify` and `xcode-cloud` read it.
        with tempfile.TemporaryDirectory() as folder:
            repo = Path(folder)
            (repo / ".github").mkdir()
            shutil.copy(LIST, repo / ".github")
            env = {**os.environ, **GIT_ENV, "PR_CHECK_BASE": "HEAD"}
            for args in (["init", "-q"], ["add", "-A"], ["commit", "-q", "-m", "List"]):
                subprocess.run(["git", *args], cwd=repo, env=env, check=True, capture_output=True)

            def check(*args, paths=""):
                result = subprocess.run(["bash", str(CHECK), *args], cwd=repo, env=env, input=paths,
                                        capture_output=True, text=True)
                self.assertEqual(result.returncode, 0, result.stderr)
                return result.stdout.strip()

            tests = "scripts/models-test.py\nscripts/board-test.py\nscripts/agent-record-test.py\n"
            self.assertEqual(check("classify", paths=tests), "docs")
            # The check's own script is app code whatever the list says.
            self.assertEqual(check("classify", paths=tests + "scripts/pr-check.sh\n"), "app: scripts/pr-check.sh")
            matchers = json.loads(check("xcode-cloud"))["matchers"]
            for path in tests.split():
                self.assertIn({"directory": "scripts", "fileName": path.removeprefix("scripts/")}, matchers)


if __name__ == "__main__":
    unittest.main()
