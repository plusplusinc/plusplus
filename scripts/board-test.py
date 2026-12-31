#!/usr/bin/env python3
"""scripts/board.sh against a stand-in `gh` that answers from a fixture: no network, no board.

    python3 scripts/board-test.py    # scripts/test.sh runs it
"""
import json
import os
import shutil
import subprocess
import tempfile
import unittest
from datetime import datetime, timedelta, timezone
from pathlib import Path

BOARD = Path(__file__).resolve().parent / "board.sh"
README = """# Board

Intro.

## Feature: Routine screen
Design: a link.

### Decided
- One.

## Feature:  Drawer\r
The drawer.\r

## Voice
Plain words.
"""


class Readme(unittest.TestCase):
    def setUp(self):
        self.folder = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.folder)
        response = {"data": {"organization": {"projectV2": {"id": "PVT_1", "readme": README}}}}
        (self.folder / "response.json").write_text(json.dumps(response))
        # gh api graphql --include: headers, a blank line, then the body. Each call's arguments
        # go to calls.log, so a test can see whether anything wrote.
        gh = self.folder / "gh"
        gh.write_text('#!/bin/bash\necho "$*" >> "$(dirname "$0")/calls.log"\n'
                      'printf \'HTTP/2.0 200 OK\\r\\n\\r\\n\'\ncat "$(dirname "$0")/response.json"\n')
        gh.chmod(0o755)

    def board(self, *args, stdin=""):
        env = dict(os.environ, PATH=f"{self.folder}:{os.environ['PATH']}")
        return subprocess.run([str(BOARD), "readme", *args], input=stdin, capture_output=True, text=True, env=env)

    def calls(self):
        log = self.folder / "calls.log"
        return log.read_text() if log.exists() else ""

    def test_a_feature_prints_its_section_to_the_next_heading(self):
        run = self.board("Routine screen")
        self.assertEqual(run.returncode, 0, run.stderr)
        self.assertEqual(run.stdout, "## Feature: Routine screen\nDesign: a link.\n\n### Decided\n- One.\n")

    def test_a_section_saved_with_crlf_and_a_double_space_still_matches(self):
        run = self.board("Drawer")
        self.assertEqual(run.returncode, 0, run.stderr)
        self.assertEqual(run.stdout, "## Feature:  Drawer\nThe drawer.\n")

    def test_an_unknown_feature_fails_naming_the_features(self):
        run = self.board("Routines")
        self.assertEqual(run.returncode, 1)
        self.assertEqual(run.stdout, "")
        self.assertIn("its features: Routine screen, Drawer", run.stderr)

    def test_a_heading_that_is_no_feature_is_not_one(self):
        self.assertEqual(self.board("Voice").returncode, 1)

    def test_with_a_feature_stdin_never_writes(self):
        run = self.board("Drawer", stdin="# A whole new README\n")
        self.assertEqual(run.returncode, 0, run.stderr)
        self.assertNotIn("mutation", self.calls())

    def test_with_no_feature_it_still_writes_stdin(self):
        run = self.board(stdin="# A whole new README\n")
        self.assertEqual(run.returncode, 0, run.stderr)
        self.assertIn("updateProjectV2", self.calls())

    def test_with_no_feature_and_no_stdin_it_prints_the_whole_readme(self):
        run = self.board()
        self.assertEqual(run.returncode, 0, run.stderr)
        self.assertIn("## Voice\nPlain words.", run.stdout)
        self.assertIn("## Feature: Routine screen", run.stdout)

    def test_two_features_print_usage(self):
        self.assertEqual(self.board("Drawer", "Voice").returncode, 64)


CARD = "## Problem\nToday nothing.\n\n## State\nLed by session session_0A1b, since 2026-11-20.\nWorktree w.\n"


class Card(unittest.TestCase):
    """`state` and `body` against one draft card, which a write must not take from its session
    or strip to its State."""

    def setUp(self):
        self.folder = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.folder)
        gh = self.folder / "gh"
        gh.write_text('#!/bin/bash\necho "$*" >> "$(dirname "$0")/calls.log"\n'
                      'printf \'HTTP/2.0 200 OK\\r\\n\\r\\n\'\ncat "$(dirname "$0")/response.json"\n')
        gh.chmod(0o755)
        self.card(status="In Progress")

    def card(self, status, body=CARD):
        item = {"id": "PVTI_1", "fullDatabaseId": 1, "status": {"name": status}, "feature": None,
                "project": {"number": 2, "owner": {"login": "plusplusinc"}},
                "content": {"id": "DI_1", "title": "A card", "body": body}}
        (self.folder / "response.json").write_text(json.dumps({"data": {"nodes": [item]}}))

    def board(self, *args, stdin):
        env = dict(os.environ, PATH=f"{self.folder}:{os.environ['PATH']}")
        return subprocess.run([str(BOARD), *args], input=stdin, capture_output=True, text=True, env=env)

    def wrote(self):
        log = self.folder / "calls.log"
        return log.exists() and "updateProjectV2DraftIssue" in log.read_text()

    def test_another_session_cannot_replace_the_state_of_a_card_in_progress(self):
        run = self.board("state", "PVTI_1", stdin="Led by session session_9Zz8, since 2026-11-21.\n")
        self.assertEqual(run.returncode, 1)
        self.assertIn("names session_0A1b as leading it", run.stderr)
        self.assertIn("--take", run.stderr)
        self.assertFalse(self.wrote())

    def test_with_take_it_can(self):
        run = self.board("state", "PVTI_1", "--take", stdin="Led by session session_9Zz8.\n")
        self.assertEqual(run.returncode, 0, run.stderr)
        self.assertTrue(self.wrote())

    def test_the_leading_session_rewrites_its_own_state(self):
        run = self.board("state", "PVTI_1", stdin="Phase: built. Led by session session_0A1b.\n")
        self.assertEqual(run.returncode, 0, run.stderr)
        self.assertTrue(self.wrote())

    def test_a_state_that_names_no_session_is_written(self):
        run = self.board("state", "PVTI_1", stdin="Seen again on run 12.\n")
        self.assertEqual(run.returncode, 0, run.stderr)
        self.assertTrue(self.wrote())

    def test_a_card_not_in_progress_is_free_to_take(self):
        for status in ("Definitely", "Done"):
            self.card(status=status)
            run = self.board("state", "PVTI_1", stdin="Led by session session_9Zz8.\n")
            self.assertEqual(run.returncode, 0, run.stderr)
        self.assertTrue(self.wrote())

    def test_a_card_in_progress_with_no_state_is_free_to_take(self):
        self.card(status="In Progress", body="## Problem\nToday nothing.\n")
        run = self.board("state", "PVTI_1", stdin="Led by session session_9Zz8.\n")
        self.assertEqual(run.returncode, 0, run.stderr)
        self.assertTrue(self.wrote())

    def test_a_body_that_is_only_a_state_section_is_refused(self):
        run = self.board("body", "PVTI_1", stdin="\n## State\nLed by session session_0A1b.\n")
        self.assertEqual(run.returncode, 1)
        self.assertIn("only a State section", run.stderr)
        self.assertFalse((self.folder / "calls.log").exists())

    def test_a_whole_body_is_written(self):
        run = self.board("body", "PVTI_1", stdin=CARD.replace("session_0A1b", "session_9Zz8"))
        self.assertEqual(run.returncode, 0, run.stderr)
        self.assertNotIn("kept", run.stderr)
        written = (self.folder / "calls.log").read_text()
        self.assertIn("session_9Zz8", written)
        self.assertNotIn("session_0A1b", written)

    def test_a_body_with_no_state_keeps_the_cards(self):
        run = self.board("body", "PVTI_1", stdin="## Problem\nToday something.\n")
        self.assertEqual(run.returncode, 0, run.stderr)
        self.assertIn("kept PVTI_1's State", run.stderr)
        written = (self.folder / "calls.log").read_text()
        self.assertIn("body=## Problem\nToday something.\n\n## State\nLed by session session_0A1b, since 2026-11-20.\nWorktree w.",
                      written)

    def test_a_body_with_no_state_on_a_card_with_none_is_written_as_it_is(self):
        self.card(status="Definitely", body="## Problem\nToday nothing.\n")
        run = self.board("body", "PVTI_1", stdin="## Problem\nToday something.\n")
        self.assertEqual(run.returncode, 0, run.stderr)
        self.assertEqual(run.stderr, "")
        self.assertIn("body=## Problem\nToday something.\n", (self.folder / "calls.log").read_text())
        self.assertNotIn("## State", (self.folder / "calls.log").read_text())


class Find(unittest.TestCase):
    """`find` reads titles and bodies, so a decision inside a card titled for something else is found."""

    def setUp(self):
        self.folder = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.folder)
        project = {"number": 2, "owner": {"login": "plusplusinc"}}
        nodes = [{"id": f"PVTI_{n}", "fullDatabaseId": n, "status": {"name": status}, "feature": None,
                  "project": project, "content": {"id": f"DI_{n}", "title": title, "body": body}}
                 for n, (status, title, body) in enumerate([
                     ("Definitely", "Show a length", "## Plan\n- Decided: Tags in gray words.\n- a\n"
                      "- tags b\n- tags c\n- tags d\n"),
                     ("Definitely", "Tags you own", "## Plan\n- A list of tags.\n"),
                     ("Definitely", "Sync", "## Plan\n- iCloud.\n"),
                     ("Done", "Pick a row", "## Plan\n- Under the tags.\n"),
                     ("Done", "Filter by tags", "## Plan\n- Chips.\n"),
                     ("Maybe", "Color the tags", "## Plan\n- Tints.\n")], start=1)]
        items = {"pageInfo": {"hasNextPage": False, "endCursor": None}, "nodes": nodes}
        response = {"data": {"organization": {"projectV2": {"items": items}}}}
        (self.folder / "response.json").write_text(json.dumps(response))
        gh = self.folder / "gh"
        gh.write_text('#!/bin/bash\necho "$*" >> "$(dirname "$0")/calls.log"\n'
                      'printf \'HTTP/2.0 200 OK\\r\\n\\r\\n\'\ncat "$(dirname "$0")/response.json"\n')
        gh.chmod(0o755)

    def board(self, *args):
        env = dict(os.environ, PATH=f"{self.folder}:{os.environ['PATH']}")
        return subprocess.run([str(BOARD), *args], capture_output=True, text=True, env=env)

    def test_a_word_in_a_body_finds_the_card_with_its_first_three_lines(self):
        run = self.board("find", "tags")
        self.assertEqual(run.returncode, 0, run.stderr)
        self.assertEqual(run.stdout.splitlines()[3:], [
            "PVTI_1  Definitely\t-\tShow a length",
            "    - Decided: Tags in gray words.", "    - tags b", "    - tags c",
            "    (1 more lines: show the item)",
            "PVTI_4  Done\t-\tPick a row", "    - Under the tags."])
        self.assertIn("bodies=true", (self.folder / "calls.log").read_text())

    def test_cards_titled_with_the_words_come_first_one_line_each_done_ones_last(self):
        # A read cut short still shows every card that may be the same idea: an open card
        # titled "heart rate" once sat under other cards' body lines, past a `head -8`.
        found = self.board("find", "tags").stdout.splitlines()
        self.assertEqual(found[:3], ["PVTI_2  Definitely\t-\tTags you own",
                                     "PVTI_6  Maybe\t-\tColor the tags",
                                     "PVTI_5  Done\t-\tFilter by tags"])

    def test_every_word_has_to_be_there(self):
        found = self.board("find", "tags", "Gray Words").stdout.splitlines()
        self.assertEqual([line for line in found if line.startswith("PVTI_")],
                         ["PVTI_1  Definitely\t-\tShow a length"])

    def test_nothing_found_says_what_to_try(self):
        run = self.board("find", "barbell")
        self.assertEqual(run.returncode, 0, run.stderr)
        self.assertIn("Try fewer words", run.stdout)

    def test_list_prints_titles_without_asking_for_bodies(self):
        run = self.board("list")
        self.assertEqual(len(run.stdout.splitlines()), 6)
        self.assertIn("bodies=false", (self.folder / "calls.log").read_text())


class Add(unittest.TestCase):
    """`add` looks before it writes: a title close to an open card's is not added until --new."""

    def setUp(self):
        self.folder = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.folder)
        nodes = [{"id": f"PVTI_{n}", "status": {"name": status}, "feature": None, "content": {"title": title}}
                 for n, (status, title) in enumerate([
                     ("Definitely", "Make the relaunch UI test's title typing pass on the Mac's simulator again"),
                     ("Done", "Save a finished workout to Apple Health"),
                     ("Maybe", "Keep more than one routine, with one active at a time")], start=1)]
        items = {"pageInfo": {"hasNextPage": False, "endCursor": None}, "nodes": nodes}
        # One answer serves all three requests: the list, the project's id, and the mutation.
        response = {"data": {"organization": {"projectV2": {"id": "PVT_1", "items": items}},
                             "addProjectV2DraftIssue": {"projectItem": {"id": "PVTI_new"}}}}
        (self.folder / "response.json").write_text(json.dumps(response))
        gh = self.folder / "gh"
        gh.write_text('#!/bin/bash\necho "$*" >> "$(dirname "$0")/calls.log"\n'
                      'printf \'HTTP/2.0 200 OK\\r\\n\\r\\n\'\ncat "$(dirname "$0")/response.json"\n')
        gh.chmod(0o755)

    def board(self, *args):
        env = dict(os.environ, PATH=f"{self.folder}:{os.environ['PATH']}")
        return subprocess.run([str(BOARD), "add", *args], input="## Problem\n", capture_output=True, text=True,
                              env=env)

    def wrote(self):
        return "addProjectV2DraftIssue" in (self.folder / "calls.log").read_text()

    def test_a_title_close_to_an_open_cards_is_not_added_and_names_that_card(self):
        # The second card this once let through: the same failing test, in other words.
        run = self.board("Make the title-typing relaunch test pass on this Mac's simulator, or find the letter")
        self.assertEqual(run.returncode, 1)
        self.assertEqual(run.stdout, "")
        self.assertIn("PVTI_1  Definitely", run.stderr)
        self.assertIn("add --new", run.stderr)
        self.assertFalse(self.wrote())

    def test_new_adds_it_anyway_without_reading_the_list(self):
        run = self.board("--new", "Make the title-typing relaunch test pass on this Mac's simulator")
        self.assertEqual((run.returncode, run.stdout), (0, "PVTI_new\n"), run.stderr)
        self.assertNotIn("bodies=false", (self.folder / "calls.log").read_text())

    def test_a_title_that_shares_a_few_common_words_is_added(self):
        run = self.board("Keep more than one kit, and switch which one is active")
        self.assertEqual((run.returncode, run.stdout), (0, "PVTI_new\n"), run.stderr)
        self.assertTrue(self.wrote())

    def test_a_title_close_to_a_done_cards_is_added(self):
        run = self.board("Save a finished workout to Apple Health again")
        self.assertEqual((run.returncode, run.stdout), (0, "PVTI_new\n"), run.stderr)


class Status(unittest.TestCase):
    """`status` points a session that takes a card at /onward, and says nothing otherwise."""

    def setUp(self):
        self.folder = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.folder)
        options = [{"id": "O_1", "name": "In Progress"}, {"id": "O_2", "name": "Done"}]
        project = {"id": "PVT_1", "field": {"id": "F_1", "options": options}}
        response = {"data": {"organization": {"projectV2": project}}}
        (self.folder / "response.json").write_text(json.dumps(response))
        gh = self.folder / "gh"
        gh.write_text('#!/bin/bash\necho "$*" >> "$(dirname "$0")/calls.log"\n'
                      'printf \'HTTP/2.0 200 OK\\r\\n\\r\\n\'\ncat "$(dirname "$0")/response.json"\n')
        gh.chmod(0o755)

    def board(self, *args):
        env = dict(os.environ, PATH=f"{self.folder}:{os.environ['PATH']}")
        return subprocess.run([str(BOARD), "status", "PVTI_1", *args], capture_output=True, text=True, env=env)

    def test_in_progress_points_at_onward(self):
        run = self.board("In Progress")
        self.assertEqual(run.returncode, 0, run.stderr)
        self.assertIn("/onward", run.stdout)
        self.assertIn("agent-record.py", run.stdout)
        self.assertIn("updateProjectV2ItemFieldValue", (self.folder / "calls.log").read_text())

    def test_any_other_status_prints_nothing(self):
        run = self.board("Done")
        self.assertEqual(run.returncode, 0, run.stderr)
        self.assertEqual(run.stdout, "")


class Move(unittest.TestCase):
    """`move` says where it placed the card, so its caller has no cause to ask anyone to check."""

    def setUp(self):
        self.folder = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.folder)
        response = {"data": {"organization": {"projectV2": {"id": "PVT_1"}}}}
        (self.folder / "response.json").write_text(json.dumps(response))
        gh = self.folder / "gh"
        gh.write_text('#!/bin/bash\necho "$*" >> "$(dirname "$0")/calls.log"\n'
                      'printf \'HTTP/2.0 200 OK\\r\\n\\r\\n\'\ncat "$(dirname "$0")/response.json"\n')
        gh.chmod(0o755)

    def board(self, *args):
        env = dict(os.environ, PATH=f"{self.folder}:{os.environ['PATH']}")
        return subprocess.run([str(BOARD), "move", "PVTI_1", *args], capture_output=True, text=True, env=env)

    def moved(self):
        log = self.folder / "calls.log"
        return log.exists() and "updateProjectV2ItemPosition" in log.read_text()

    def test_it_says_which_card_it_placed_the_card_after(self):
        run = self.board("PVTI_2")
        self.assertEqual(run.returncode, 0, run.stderr)
        self.assertIn("placed after PVTI_2", run.stdout)
        self.assertTrue(self.moved())

    def test_top_says_the_top(self):
        run = self.board("top")
        self.assertEqual(run.returncode, 0, run.stderr)
        self.assertIn("placed at the top", run.stdout)
        self.assertTrue(self.moved())

    def test_a_column_s_name_is_refused_with_the_status_command(self):
        run = self.board("Done")
        self.assertEqual(run.returncode, 64)
        self.assertIn('scripts/board.sh status PVTI_1 "Done"', run.stderr)
        self.assertFalse(self.moved())


def ago(hours):
    return (datetime.now(timezone.utc) - timedelta(hours=hours)).strftime("%Y-%m-%dT%H:%M:%SZ")


class Settle(unittest.TestCase):
    """`settle` against one card taken five days ago and untouched since, and the PRs that name it."""

    def setUp(self):
        self.folder = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.folder)
        gh = self.folder / "gh"
        # A REST read of pulls runs the script's own --jq (the last argument) over the fixture.
        gh.write_text('#!/bin/bash\ncd "$(dirname "$0")"\necho "$*" >> calls.log\ncase "$2" in\n'
                      'graphql) printf \'HTTP/2.0 200 OK\\r\\n\\r\\n\'; cat response.json ;;\n'
                      '*state=open*) jq "${@: -1}" open.json ;;\n*) jq "${@: -1}" closed.json ;;\nesac\n')
        gh.chmod(0o755)
        self.card()
        self.prs()

    def card(self, touched=120, body="## Problem\nx\n"):
        item = {"id": "PVTI_1", "fullDatabaseId": "77", "updatedAt": ago(120),
                "status": {"name": "In Progress", "updatedAt": ago(120)},
                "content": {"title": "A card", "body": body, "updatedAt": ago(touched)}}
        field = {"id": "F_1", "options": [{"id": "O_done", "name": "Done"}, {"id": "O_def", "name": "Definitely"}]}
        project = {"id": "PVT_1", "field": field, "items": {"nodes": [item]}}
        (self.folder / "response.json").write_text(json.dumps({"data": {"organization": {"projectV2": project}}}))

    def prs(self, *prs):
        """Each (Card line, state, hours since it merged or None)."""
        rows = [{"number": n, "state": state, "merged_at": merged and ago(merged), "updated_at": ago(merged or 1),
                 "body": f"Summary.\r\n\r\n{line}\r\n\r\nVerified: x\r\n"}
                for n, (line, state, merged) in enumerate(prs, 1)]
        for state in ("open", "closed"):
            (self.folder / f"{state}.json").write_text(json.dumps([r for r in rows if r["state"] == state]))

    def settle(self, *args):
        env = dict(os.environ, PATH=f"{self.folder}:{os.environ['PATH']}")
        run = subprocess.run([str(BOARD), "settle", *args], capture_output=True, text=True, env=env)
        self.assertEqual(run.returncode, 0, run.stderr)
        log = (self.folder / "calls.log").read_text()
        moved = [o for o in ("O_done", "O_def") if f"option={o}" in log]
        return run.stdout, moved

    FINISHES = "Card: finishes [A [b] card](https://x?pane=issue&itemId=77)"
    PART = "Card: part of [A card](https://x?pane=issue&itemId=77)"

    def test_a_merged_pr_that_finishes_it_moves_it_to_done(self):
        self.prs((self.FINISHES, "closed", 1))
        self.assertEqual(self.settle(), ("Done: A card (#1 finished it)\n", ["O_done"]))

    def test_a_dry_run_prints_the_move_and_makes_none(self):
        self.prs((self.FINISHES, "closed", 1))
        self.assertEqual(self.settle("--dry-run"), ("Done: A card (#1 finished it)\n", []))

    def test_a_merged_pr_that_is_part_of_it_or_says_neither_never_makes_it_done(self):
        self.card(touched=1)
        self.prs((self.PART, "closed", 1), (self.PART.replace("part of ", ""), "closed", 1))
        self.assertEqual(self.settle(), ("", []))

    def test_one_word_holds_for_the_links_after_it(self):
        self.prs(("Card: part of [B](https://x?itemId=7), finishes [C](https://x?itemId=8), [A](https://x?itemId=77)",
                  "closed", 1))
        self.assertEqual(self.settle()[1], ["O_done"])

    def test_a_pr_merged_before_the_card_was_taken_again_finishes_nothing(self):
        self.card(touched=1)
        self.prs((self.FINISHES, "closed", 130))
        self.assertEqual(self.settle(), ("", []))

    def test_a_card_an_open_pr_names_stays(self):
        self.prs((self.FINISHES, "closed", 1), (self.PART, "open", None))
        self.assertEqual(self.settle(), ("", []))

    def test_a_link_off_the_card_line_or_to_another_card_names_nothing(self):
        self.card(touched=1)
        self.prs(("Card: finishes [B](https://x?itemId=770)\r\n- Carded: finishes [A](https://x?itemId=77)", "closed", 1))
        self.assertEqual(self.settle(), ("", []))

    def test_a_card_nobody_touched_goes_back_to_the_queue(self):
        self.assertEqual(self.settle(), (
            "Definitely: A card (no open PR, and nobody has touched it in 5 days)\n", ["O_def"]))

    def test_a_card_touched_today_stays(self):
        self.card(touched=20)
        self.assertEqual(self.settle(), ("", []))

    def test_a_card_whose_branch_has_a_new_commit_stays(self):
        repo = self.folder / "repo"
        (repo / "scripts").mkdir(parents=True)
        shutil.copy(BOARD, repo / "scripts")
        git = ["git", "-C", str(repo), "-c", "user.name=t", "-c", "user.email=t@example.com"]
        subprocess.run([*git, "init", "-q", "-b", "the-work"], check=True)
        subprocess.run([*git, "commit", "-q", "--allow-empty", "-m", "x"], check=True)
        self.card(body="## State\nOn branch `the-work`, unpushed.\n")
        env = dict(os.environ, PATH=f"{self.folder}:{os.environ['PATH']}")
        run = subprocess.run([str(repo / "scripts/board.sh"), "settle"], capture_output=True, text=True, env=env)
        self.assertEqual((run.returncode, run.stdout), (0, ""), run.stderr)


if __name__ == "__main__":
    unittest.main()
