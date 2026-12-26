#!/usr/bin/env python3
"""scripts/agent-record.py against a stand-in `gh` that answers from a fixture: no network.

The fixture's #171 and #159 carry those PRs' real agent runs (2026-11-11).

    python3 scripts/agent-record-test.py    # scripts/test.sh runs it
"""
import json
import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).resolve().parent / "agent-record.py"


def usage(tokens, tools, ms):
    return (f"<usage><subagent_tokens>{tokens}</subagent_tokens><tool_uses>{tools}</tool_uses>"
            f"<duration_ms>{ms}</duration_ms></usage>")


RECORD_171 = """Agent record
- builder, claude-opus-5-5, round 1: 117245 tokens, 23 tool uses, 3.1 min; stopped by a write guard, no change made
- builder, claude-opus-5-5, round 1: 205129 tokens, 126 tool uses, 20.7 min
- verifier, claude-fable-5-2, round 1: 132709 tokens, 42 tool uses, 5.2 min"""
FIX_171 = "Agent record\r\n- builder, claude-opus-5-5, round 2: 30471 tokens, 33 tool uses, 3.9 min"
VERIFIER_171 = "Verifier record, abc1234\n" + "\n".join(f"- criterion, new: finding {i}" for i in range(5)) + \
    "\n- passed, new: a criterion that held\n- test, new: a criterion no test held, fast, 2 s\n- design, known: named in the body"
RECORD_159 = "Agent record\n- lookup, claude-sonnet-5-5, round 1: 83926 tokens, 7 tool uses, 0.6 min"
NONE = "Agent record\n- none: no agent worked on this PR"
# The checks of #171's first commit, read again since its rollup reads FAILURE: a test failed.
CHECKS = {"C171-0": [{"__typename": "CheckRun", "conclusion": "FAILURE"},
                     {"__typename": "StatusContext", "state": "FAILURE", "description": "1 test failed"}]}


def pr(number, comments=(), states=("SUCCESS",)):
    return {"number": number,
            "comments": {"nodes": [{"body": body, "authorAssociation": who} for body, who in comments]},
            "commits": {"nodes": [{"commit": {"id": f"C{number}-{i}", "statusCheckRollup": {"state": s} if s else None}}
                                  for i, s in enumerate(states)]}}


PRS = [
    pr(171, [(RECORD_171, "OWNER"), (VERIFIER_171, "OWNER"), (FIX_171, "MEMBER")], ("FAILURE", "SUCCESS", None)),
    pr(159, [(RECORD_159, "OWNER")]),
    pr(160, [("Verifier record, def5678\n- test, new: a gap, fast, 2 s", "OWNER")]),
    pr(161, [("Agent record\n- builder, claude-haiku-5-5, round 9: 1 tokens, 1 tool uses, 0.1 min", "NONE")]),
]


class Script(unittest.TestCase):
    def setUp(self):
        self.folder = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.folder)
        # Each call's arguments and stdin go to calls.log. graphql answers a search from
        # pages.json, one page per call, in order, and a read of commits' checks from checks.json.
        gh = self.folder / "gh"
        gh.write_text("""#!/usr/bin/env python3
import json, sys
from pathlib import Path
here = Path(__file__).parent
args = sys.argv[1:]
stdin = sys.stdin.read() if "--body-file" in args else ""
with (here / "calls.log").open("a") as log:
    log.write(json.dumps({"args": args, "stdin": stdin}) + "\\n")
if args[:2] == ["api", "graphql"] and "nodes(ids" in " ".join(args):
    checks = json.loads((here / "checks.json").read_text())
    nodes = [{"id": i, "statusCheckRollup": {"contexts": {"nodes": c}}} for i, c in checks.items() if f'"{i}"' in " ".join(args)]
    print(json.dumps({"data": {"nodes": nodes, "rateLimit": {"cost": 1, "remaining": 4989}}}))
elif args[:2] == ["api", "graphql"]:
    pages = json.loads((here / "pages.json").read_text())
    count = sum(1 for line in (here / "calls.log").read_text().splitlines() if "search(type" in line)
    print(json.dumps(pages[count - 1]))
elif args[:2] == ["pr", "view"] and "number,comments" in args:
    print((here / "view.json").read_text())
elif args[:2] == ["pr", "view"]:
    print("true" if (here / "verified").exists() else "false")
""")
        gh.chmod(0o755)
        self.pages([PRS])
        (self.folder / "checks.json").write_text(json.dumps(CHECKS))

    def pages(self, pages):
        answers = []
        for i, nodes in enumerate(pages):
            last = i == len(pages) - 1
            answers.append({"data": {"search": {"pageInfo": {"hasNextPage": not last, "endCursor": None if last else f"c{i}"},
                                                "nodes": nodes},
                                     "rateLimit": {"cost": 2, "remaining": 4990}}})
        (self.folder / "pages.json").write_text(json.dumps(answers))

    def run_script(self, *args):
        env = dict(os.environ, PATH=f"{self.folder}:{os.environ['PATH']}")
        return subprocess.run([str(SCRIPT), *args], capture_output=True, text=True, env=env)

    def calls(self):
        log = self.folder / "calls.log"
        return [json.loads(line) for line in log.read_text().splitlines()] if log.exists() else []

    def test_a_line_takes_the_tables_model_and_the_usage(self):
        run = self.run_script("line", "builder", usage(205129, 126, 1244020))
        self.assertEqual(run.stdout, "- builder, opus, round 1: 205129 tokens, 126 tool uses, 20.7 min\n")

    def test_a_resumed_run_keeps_only_its_own_tokens(self):
        run = self.run_script("line", "builder", usage(235600, 33, 236542), "--round", "2", "--after", "205129")
        self.assertEqual(run.stdout, "- builder, opus, round 2: 30471 tokens, 33 tool uses, 3.9 min\n")

    def test_a_note_can_be_given(self):
        run = self.run_script("line", "builder", "done " + usage(117245, 23, 186554), "--note", "stopped,  no change")
        self.assertEqual(run.stdout, "- builder, opus, round 1: 117245 tokens, 23 tool uses, 3.1 min; "
                                     "stopped, no change\n")

    def transcript(self, *models, name="agent-a1.jsonl"):
        """A subagent's transcript as Claude Code writes it: a user entry, then assistant entries."""
        entries = [{"type": "user", "message": {"role": "user", "content": "the brief"}}]
        entries += [{"type": "assistant", "message": {"model": m, "role": "assistant", "content": []}} for m in models]
        path = self.folder / name
        path.write_text("\n".join(json.dumps(e) for e in entries) + "\nnot json\n")
        return str(path)

    def test_any_version_in_the_tables_family_is_no_mismatch(self):
        run = self.run_script("line", "builder", usage(1, 1, 1), "--model", "claude-opus-5-6")
        self.assertEqual(run.stdout, "- builder, claude-opus-5-6, round 1: 1 tokens, 1 tool uses, 0.0 min\n")

    def test_a_served_model_other_than_the_tables_names_both(self):
        # #172's verifier, served by its builder's model since the lead's checkout predated #171.
        run = self.run_script("line", "verifier", usage(98333, 25, 258000), "--model", "claude-opus-5-5",
                              "--note", "the lead's checkout predated #171")
        self.assertEqual(run.stdout, "- verifier, claude-opus-5-5 (table fable), round 1: 98333 tokens, "
                                     "25 tool uses, 4.3 min; the lead's checkout predated #171\n")

    def test_a_blank_note_is_left_off(self):
        run = self.run_script("line", "builder", usage(1, 1, 1), "--note", " ")
        self.assertEqual(run.stdout, "- builder, opus, round 1: 1 tokens, 1 tool uses, 0.0 min\n")

    def test_the_served_model_is_read_from_the_transcript(self):
        path = self.transcript("claude-opus-5-5", "<synthetic>", "claude-opus-5-5-20261001")
        run = self.run_script("line", "verifier", usage(1, 1, 1), "--transcript", path)
        self.assertEqual(run.returncode, 0, run.stderr)
        self.assertEqual(run.stdout, "- verifier, claude-opus-5-5 (table fable), round 1: 1 tokens, "
                                     "1 tool uses, 0.0 min\n")
        run = self.run_script("line", "lead", usage(1, 1, 1), "--transcript", self.transcript("claude-fable-5-2"))
        self.assertEqual(run.stdout, "- lead, claude-fable-5-2, round 1: 1 tokens, 1 tool uses, 0.0 min\n")

    def test_a_transcript_served_by_two_models_asks_for_model_and_note(self):
        path = self.transcript("claude-fable-5-2", "claude-opus-5-5", "claude-opus-5-5")
        run = self.run_script("line", "verifier", usage(1, 1, 1), "--transcript", path)
        self.assertEqual(run.returncode, 1)
        self.assertIn("claude-opus-5-5: 2 entries, claude-fable-5-2: 1 entries", run.stderr)
        self.assertIn("pass --model", run.stderr)

    def test_a_transcript_that_names_no_model_or_is_missing_says_what_to_pass(self):
        for path in (self.transcript("<synthetic>"), str(self.folder / "agent-none.jsonl")):
            run = self.run_script("line", "builder", usage(1, 1, 1), "--transcript", path)
            self.assertEqual(run.returncode, 1)
            self.assertIn(path, run.stderr)
        self.assertIn("subagents/agent-<id>.jsonl", self.run_script(
            "line", "builder", usage(1, 1, 1), "--transcript", self.transcript()).stderr)
        run = self.run_script("line", "builder", usage(1, 1, 1), "--transcript", self.transcript("claude-opus-5-5"),
                              "--model", "opus")
        self.assertEqual(run.returncode, 1)
        self.assertIn("not both", run.stderr)

    def test_a_model_that_is_no_claude_model_says_so(self):
        run = self.run_script("line", "general-purpose", usage(1, 1, 1), "--model", "gpt")
        self.assertEqual(run.returncode, 1)
        self.assertIn('"gpt" is not a Claude model', run.stderr)

    def test_a_general_purpose_agent_needs_the_model_it_fell_to(self):
        run = self.run_script("line", "general-purpose", usage(1, 1, 1))
        self.assertEqual(run.returncode, 1)
        self.assertIn("pass --transcript or --model", run.stderr)
        run = self.run_script("line", "general-purpose", usage(1, 1, 60000), "--model", "opus")
        self.assertEqual(run.stdout, "- general-purpose, opus, round 1: 1 tokens, 1 tool uses, 1.0 min\n")

    def test_a_role_with_no_row_says_what_to_pass(self):
        run = self.run_script("line", "mystery", usage(1, 1, 1))
        self.assertEqual(run.returncode, 1)
        self.assertIn('no role "mystery"', run.stderr)
        self.assertIn("builder", run.stderr)
        self.assertIn("or general-purpose with --transcript or --model", run.stderr)

    def test_a_foreground_agents_usage_lines_are_read_too(self):
        tagged = self.run_script("line", "builder", usage(147497, 77, 996539))
        for text in ("<usage>subagent_tokens: 147497\ntool_uses: 77\nduration_ms: 996539</usage>",
                     "subagent_tokens: 147497\\ntool_uses: 77\\nduration_ms: 996539"):
            run = self.run_script("line", "builder", text)
            self.assertEqual(run.returncode, 0, run.stderr)
            self.assertEqual(run.stdout, tagged.stdout)

    def test_no_usage_line_fails_saying_what_to_pass(self):
        run = self.run_script("line", "builder", "it went fine")
        self.assertEqual(run.returncode, 1)
        self.assertIn("subagent_tokens", run.stderr)

    def test_bare_prints_usage(self):
        run = self.run_script()
        self.assertEqual(run.returncode, 64)
        self.assertIn("tally <since", run.stderr)

    def test_post_adds_one_comment_with_the_header(self):
        lines = [RECORD_159.splitlines()[1], FIX_171.splitlines()[1].strip()]
        run = self.run_script("post", "159", *lines)
        self.assertEqual(run.returncode, 0, run.stderr)
        self.assertEqual(self.calls(), [{"args": ["pr", "comment", "159", "--body-file", "-"],
                                         "stdin": "Agent record\n" + "\n".join(lines)}])

    def test_post_names_a_pr_whose_verifier_left_no_record(self):
        run = self.run_script("post", "171", RECORD_171.splitlines()[3])
        self.assertEqual(run.returncode, 0, run.stderr)
        self.assertIn("PR #171 has no comment that starts `Verifier record`", run.stderr)
        self.assertEqual([call["args"][:2] for call in self.calls()], [["pr", "comment"], ["pr", "view"]])

    def test_post_is_quiet_when_the_verifiers_record_is_there(self):
        (self.folder / "verified").touch()
        run = self.run_script("post", "171", RECORD_171.splitlines()[3])
        self.assertEqual((run.returncode, run.stderr), (0, ""))

    def test_post_refuses_a_hand_written_line(self):
        run = self.run_script("post", "159", "- builder on opus, about 20 minutes")
        self.assertEqual(run.returncode, 1)
        self.assertEqual(self.calls(), [])

    def test_post_none_says_no_agent_worked_on_the_pr(self):
        run = self.run_script("post", "159", "none")
        self.assertEqual((run.returncode, run.stderr), (0, ""))
        self.assertEqual(self.calls(), [{"args": ["pr", "comment", "159", "--body-file", "-"], "stdin": NONE}])

    def test_check_fails_until_the_pr_has_a_record_or_says_no_agent_ran(self):
        verifier = PRS[2]["comments"]["nodes"][0]["body"]
        missing, unverified = "PR #160 has no agent record", "PR #160 has a verifier's record and no line for its run"
        for name, comments, owed in [
                ("nothing", [], missing),
                ("a stranger's record", [(RECORD_171, "NONE")], missing),
                ("the header with no line", [("Agent record\nto come", "OWNER")], missing),
                ("a verifier's record alone", [(verifier, "OWNER")], unverified),
                ("none, though a verifier ran", [(NONE, "OWNER"), (verifier, "OWNER")], unverified),
                ("the builder's line alone, though a verifier ran", [(FIX_171, "OWNER"), (verifier, "OWNER")], unverified),
                ("a record", [(RECORD_159, "OWNER")], None),
                ("a record with its verifier's line", [(RECORD_171, "MEMBER"), (verifier, "OWNER")], None),
                ("none", [(NONE.replace("\n", "\r\n") + "\n", "OWNER")], None)]:
            with self.subTest(name):
                self.view(comments)
                run = self.run_script("check")
                self.assertEqual(run.returncode, int(owed is not None), run.stderr)
                self.assertIn(owed, run.stderr) if owed else self.assertEqual(run.stderr, "")
                self.assertEqual("post 160 none" in run.stderr, owed == missing)

    def view(self, comments):
        """What the stand-in `gh pr view` answers for #160."""
        nodes = pr(160, comments)["comments"]["nodes"]
        (self.folder / "view.json").write_text(json.dumps({"number": 160, "comments": nodes}))

    def test_check_reads_the_branchs_pr_unless_given_a_number(self):
        self.view([(NONE, "OWNER")])
        for args, asked in (([], ["pr", "view", "--json"]), (["160"], ["pr", "view", "160"])):
            self.assertEqual(self.run_script("check", *args).returncode, 0)
            self.assertEqual(self.calls()[-1]["args"][:3], asked)

    def test_the_tally_names_a_pr_no_agent_worked_on_apart_from_one_with_no_record(self):
        self.pages([[pr(1), pr(2, [(NONE, "OWNER")]), pr(3, [(NONE, "OWNER"), ("Verifier record, abc1234", "OWNER")]),
                     pr(159, [(RECORD_159, "OWNER")])]])
        run = self.run_script("tally", "2026-11-01")
        self.assertIn("4 merged, 1 with an agent record (#159); 2 with none (#1, #3); 1 no agent worked on (#2).", run.stdout)

    def test_the_tally_counts_per_role_and_model_and_names_the_prs_with_none(self):
        run = self.run_script("tally", "2026-11-01")
        self.assertEqual(run.returncode, 0, run.stderr)
        out = run.stdout
        self.assertIn("4 merged, 2 with an agent record (#159, #171); 2 with none (#160, #161).", out)
        self.assertIn("Verifier records on PRs with no agent record, so no model to credit: #160 (0 problems, 1 tests).", out)
        self.assertIn("The PRs with none are left out of every number below.", out)
        rows = {line.split()[0] + " " + line.split()[1]: line for line in out.splitlines() if "  " in line}
        self.assertRegex(rows["builder claude-opus-5-5"], r"3\s+1\s+352845\s+27.7  fix rounds 1.0, failed pushes 1.0$")
        self.assertRegex(rows["verifier claude-fable-5-2"],
                         r"1\s+1\s+132709\s+5.2  problems caught 5.0, tests added 1.0$")
        self.assertRegex(rows["lookup claude-sonnet-5-5"], r"1\s+1\s+83926\s+0.6$")
        self.assertIn("#171: 4 runs, 485554 tokens, 32.9 min, fix rounds 1, problems caught 5, tests added 1, "
                      "failed pushes 1", out)
        self.assertIn("#159: 1 runs, 83926 tokens, 0.6 min, no verifier record, failed pushes 0", out)
        self.assertNotIn("claude-haiku-5-5", out)  # a record by someone outside the repo
        self.assertIn("This run cost 3 GraphQL points; 4989 left this hour.", out)

    def test_only_a_recorded_prs_failed_commits_are_read_again(self):
        self.run_script("tally", "2026-11-01")
        reads = [c for c in self.calls() if "nodes(ids" in " ".join(c["args"])]
        self.assertEqual(len(reads), 1)
        self.assertIn('"C171-0"', " ".join(reads[0]["args"]))
        self.assertNotIn('"C171-1"', " ".join(reads[0]["args"]))

    def test_the_tally_fetches_once_per_page_with_only_the_merged_prs(self):
        self.pages([PRS[:2], PRS[2:]])
        run = self.run_script("tally", "2026-11-01")
        self.assertEqual(run.returncode, 0, run.stderr)
        calls = self.calls()
        self.assertEqual(len(calls), 3)  # two pages, then one read of #171's failed commit
        self.assertIn("q=repo:plusplusinc/plusplus is:pr is:merged base:main merged:>=2026-11-01", calls[0]["args"])
        self.assertIn("after=c0", calls[1]["args"])
        self.assertIn("4 merged", run.stdout)
        self.assertIn("This run cost 5 GraphQL points", run.stdout)

    def test_the_tally_groups_by_the_served_model_and_counts_the_mismatch(self):
        # #172 to #174's verifiers, served by claude-opus-5-5 while the table set claude-fable-5-2.
        served = "- verifier, claude-opus-5-5 (table claude-fable-5-2), round 1: {} tokens, 25 tool uses, 4.0 min"
        self.pages([[pr(n, [(f"Agent record\n{served.format(n)}", "OWNER")]) for n in (172, 173, 174)]
                    + [pr(171, [(RECORD_171, "OWNER")])]])
        run = self.run_script("tally", "2026-11-01")
        self.assertEqual(run.returncode, 0, run.stderr)
        rows = {line.split()[0] + " " + line.split()[1]: line for line in run.stdout.splitlines() if "  " in line}
        self.assertRegex(rows["verifier claude-opus-5-5"], r"3\s+3\s+173\s+4.0")
        self.assertRegex(rows["verifier claude-fable-5-2"], r"1\s+1\s+132709\s+5.2")
        self.assertIn("Served by a model other than the table's: 3 runs.\n"
                      "verifier on claude-opus-5-5, table claude-fable-5-2: 3 runs (#172, #173, #174)\n", run.stdout)
        self.pages([PRS])
        (self.folder / "calls.log").unlink()
        self.assertNotIn("other than the table's", self.run_script("tally", "2026-11-01").stdout)

    def test_with_no_record_the_tally_says_so_and_shows_no_numbers(self):
        self.pages([[pr(1), pr(2)]])
        run = self.run_script("tally", "2026-11-01")
        self.assertEqual(run.stdout.splitlines()[:2],
                         ["Agent records, PRs merged since 2026-11-01: 2 merged, 0 with an agent record; 2 with none (#1, #2).",
                          "No PR has an agent record, so there is nothing to tally."])
        self.assertNotIn("tokens/PR", run.stdout)

    def test_a_run_cancelled_by_the_next_push_is_no_failed_push(self):
        # #171's merge commit, as GitHub returns it: its Xcode Cloud run was cancelled when the
        # next push started one, which the rollup reports as FAILURE, and nothing failed.
        cancelled = {"state": "FAILURE", "contexts": {"nodes": [
            {"__typename": "CheckRun", "name": "Route", "status": "COMPLETED", "conclusion": "SUCCESS"},
            {"__typename": "CheckRun", "name": "PR check", "status": "COMPLETED", "conclusion": "CANCELLED"},
            {"__typename": "StatusContext", "context": "PlusPlus Workout Tracker | PR", "state": "FAILURE",
             "description": "cancelled"},
            {"__typename": "CheckRun", "name": "PlusPlus Workout Tracker | PR | Test - iOS", "status": "COMPLETED",
             "conclusion": "CANCELLED"}]}}
        number = pr(171, [(RECORD_171, "OWNER")], ("SUCCESS",))
        number["commits"]["nodes"].insert(0, {"commit": {"statusCheckRollup": cancelled}})
        self.pages([[number]])
        run = self.run_script("tally", "2026-11-01")
        self.assertEqual(run.returncode, 0, run.stderr)
        self.assertIn("failed pushes 0", run.stdout)

    def test_a_bad_date_prints_usage(self):
        self.assertEqual(self.run_script("tally", "November").returncode, 64)


if __name__ == "__main__":
    unittest.main()
