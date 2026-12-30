#!/usr/bin/env python3
"""Tests for scripts/work-pace.py, on made-up transcripts in a temporary folder, with no network."""
import doctest
import importlib.util
import json
import tempfile
import unittest
from datetime import date, datetime, timedelta, timezone
from pathlib import Path

spec = importlib.util.spec_from_file_location("work_pace", Path(__file__).resolve().parent / "work-pace.py")
pace = importlib.util.module_from_spec(spec)
spec.loader.exec_module(pace)
talk = pace.conversations()

NOON = datetime(2026, 12, 24, 12).astimezone()  # local, as the days are
TODAY = "2026-12-24"


def at(minutes):
    return (NOON + timedelta(minutes=minutes)).astimezone(timezone.utc).strftime("%Y-%m-%dT%H:%M:%S.000Z")


def moment(minutes):
    return pace.seconds(at(minutes))


def typed(minutes, text):
    return {"type": "user", "timestamp": at(minutes), "origin": {"kind": "human"}, "message": {"content": text}}


def queued(minutes, text, kind="human"):
    return {"type": "attachment", "timestamp": at(minutes),
            "attachment": {"type": "queued_command", "prompt": text, "commandMode": "prompt", "origin": {"kind": kind}}}


def said(minutes):
    return {"type": "assistant", "timestamp": at(minutes), "message": {"content": [{"type": "text", "text": "Done."}]}}


def ran(start, end, command, name="Bash"):
    call = f"toolu_{start}"
    return [{"type": "assistant", "timestamp": at(start),
             "message": {"content": [{"type": "tool_use", "id": call, "name": name, "input": {"command": command}}]}},
            {"type": "user", "timestamp": at(end), "message": {"content": [{"type": "tool_result", "tool_use_id": call}]}}]


def pr(number, merged, app=True, branch="topic"):
    return {"number": number, "title": f"Change {number}", "branch": branch, "merged": moment(merged), "app": app}


class WorkPaceTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.folder = Path(folder.name)
        self.since = talk.Since(NOON.astimezone(timezone.utc) - timedelta(days=1))

    def write(self, path, entries):
        path = self.folder / path
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text("".join(json.dumps(entry) + "\n" for entry in entries))
        return path

    def session(self, *entries):
        return pace.read_session(self.write("one.jsonl", entries), self.since, talk)

    def today(self, messages, agents=(), prs=()):
        return pace.measure(messages, agents, prs, [TODAY])[TODAY]

    def test_messages_are_what_was_typed(self):
        messages = self.session(
            typed(0, "<system-reminder>\nA notice\n</system-reminder>\nMake it taller"), said(1),
            queued(2, "And wider"), said(5), queued(6, "An agent's report", kind="peer"), said(7),
            {"type": "user", "timestamp": at(8), "message": {"content": "Not marked as typed"}})
        self.assertEqual([m["text"] for m in messages], ["Make it taller", "And wider"])
        self.assertEqual([m["end"] - m["start"] for m in messages], [60, 6 * 60])

    def test_a_long_silence_ends_a_message(self):
        messages = self.session(typed(0, "I don't know"), said(40), said(40 + 181), said(40 + 182))
        self.assertEqual(messages[0]["end"], moment(40))
        row = self.today(messages)
        self.assertEqual((row["messages"], row["over_30_min"], row["slow"][0]["minutes"]), (1, 1, 40))

    def test_a_round_ends_with_the_first_real_install(self):
        messages = self.session(typed(0, "Try blue"), *ran(1, 2, "cat scripts/device.sh"),
                                *ran(3, 9, "cd app && scripts/device.sh | tail"), typed(20, "Now red"), said(21))
        agent = {"session": "one", "start": moment(20), "active": 5400, "runs": [moment(26)], "night": True, "kind": "rounds"}
        row = self.today(messages, [agent])
        self.assertEqual(row["rounds"], [9, 6])
        self.assertEqual((row["hours_rounds"], row["night_hours"]), (1.5, 1.5))

    def test_an_agents_time_leaves_out_its_waits_for_a_prompt(self):
        path = self.write("two/subagents/agent-1.jsonl", [
            {"type": "user", "timestamp": at(0), "message": {"content": "Build it"}}, *ran(2, 10, "scripts/device.sh"),
            {"type": "user", "timestamp": at(60), "message": {"content": "One more"}}, said(61)])
        path.with_name("agent-1.meta.json").write_text(json.dumps({"agentType": "builder", "description": "Full pass: x"}))
        agent = pace.read_agent(path, talk, night=False)
        self.assertEqual((agent["session"], agent["active"], agent["kind"]), ("two", 11 * 60, "full_pass"))
        self.assertEqual(agent["runs"], [moment(10)])
        self.assertEqual(pace.agent_kind("builder", "Fix the verifier's findings", 1), "fix_findings")
        self.assertEqual(pace.agent_kind("general-purpose", "", 2), "review")

    def test_a_merge_counts_from_the_last_go_ahead(self):
        messages = self.session(typed(0, "looks good"), said(1), typed(5, "ship it"), said(6), typed(8, "what's next?"),
                                *ran(9, 10, "gh pr merge 41 --squash --auto"), *ran(11, 12, "gh pr merge topic-b"),
                                *ran(13, 14, "gh pr merge 43"))
        row = self.today(messages, prs=[pr(41, 35), pr(42, 65, branch="topic-b"), pr(43, 15, app=False)])
        self.assertEqual(row["ships"], [{"day": TODAY, "work": "Change 41", "pr": 41, "minutes_to_merge": 30}])
        self.assertEqual((row["prs_product"], row["prs_process"]), (2, 1))

    def test_a_merge_call_finds_its_pr(self):
        prs = [pr(7, 10, branch="topic-a"), pr(1041, 20, branch="topic-b")]
        nowhere, auto = ("", ""), " --squash --auto"
        for arguments, number, start, where, expected in (
                (" 1041 --squash", None, 9, nowhere, 1041), (' "topic-b"', None, 9, nowhere, 1041), ("", "7", 9, nowhere, 7),
                (" --squash", None, 9, nowhere, 7), (" 99", None, 9, ("topic-b", ""), None),
                (auto, None, 0, ("topic-b", ""), 1041), (auto, None, 0, ("", "topic-b"), 1041), (auto, None, 0, nowhere, None),
                (auto, None, 30, ("topic-b", ""), None)):
            found = pace.merged_by(arguments, number, moment(start), moment(start + 1), where, prs)
            self.assertEqual(found and found["number"], expected, (arguments, start, where))

    def test_a_call_says_where_it_ran(self):
        call, result = ran(0, 1, "gh pr merge --auto")
        call.update(gitBranch="topic", cwd="/code/.claude/worktrees/tree")
        calls = pace.Calls()
        self.assertEqual(calls.read(call, 0) + calls.read(result, 60), [("Bash", 0, 60, "gh pr merge --auto", ("topic", "tree"))])

    def test_a_span_joins_once_enough_merges_are_timed(self):
        ship = {"work": "x", "pr": 1, "minutes_to_merge": 50}
        history = {d: {**self.today([]), "messages": 1, "rounds": [2.0], "ships": [ship] * count}
                   for d, count in (("2026-11-25", 5), ("2026-12-01", 3), ("2026-12-22", 2), ("2026-12-23", 4))}
        files = pace.data_files(history)
        self.assertEqual([r["period"] for r in files["totals"]], ["Dec 1 to Dec 22", "Nov 25"])
        self.assertEqual((files["totals"][0]["merge_median_min"], files["totals"][0]["slow_period"]), (50, "Nov 25 to Dec 23"))
        self.assertEqual(files["days"][-1]["day"], "2026-12-23")
        self.assertNotIn("rounds", files["days"][-1])

    def test_which_days_are_worked_out_again(self):
        today = date(2026, 12, 24)
        self.assertEqual(pace.first_day({}, today), date(2026, 11, 20))
        self.assertEqual(pace.first_day({"2026-12-23": {}}, today), date(2026, 12, 17))
        self.assertEqual(pace.first_day({"2026-12-10": {}}, today), date(2026, 12, 11))


if __name__ == "__main__":
    failed = doctest.testmod(pace).failed
    unittest.main(exit=True) if not failed else exit(1)
