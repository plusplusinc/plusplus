#!/usr/bin/env python3
"""scripts/build-slots.py, run whole against a scratch clone, so no real build waits on it.

    python3 scripts/build-slots-test.py    # scripts/test.sh runs it
"""
import os
import shutil
import signal
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).resolve().parent / "build-slots.py"
# Says it started, then holds its slot until its input closes.
HOLD = "echo started; read -r _; echo done"
# Runs the script with a pause just after each command it starts, for a stop to land in.
SLOW_START = """
import runpy, subprocess, sys, time
class Popen(subprocess.Popen):
    def __init__(self, *args, **options):
        super().__init__(*args, **options)
        time.sleep(0.3)
subprocess.Popen = Popen
del sys.argv[0]
runpy.run_path(sys.argv[0], run_name="__main__")
"""


class Slots(unittest.TestCase):
    def setUp(self):
        self.clone = Path(os.path.realpath(tempfile.mkdtemp()))
        self.addCleanup(shutil.rmtree, self.clone)
        self.env = {k: v for k, v in os.environ.items() if not k.startswith(("PLUSPLUS_", "GIT_"))}
        self.env["PLUSPLUS_MAX_BUILDS"] = "1"
        subprocess.run(["git", "init", "--quiet", self.clone], check=True, env=self.env)

    def start(self, command, *python, **env):
        process = subprocess.Popen([sys.executable, "-I", *python, SCRIPT, self.clone, "sh", "-c", command],
                                   env={**self.env, **env}, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                                   stderr=subprocess.PIPE, text=True)
        self.addCleanup(process.communicate, timeout=20)
        self.addCleanup(process.kill)
        return process

    def holding(self, **env):
        process = self.start(HOLD, **env)
        self.assertEqual(process.stdout.readline(), "started\n")
        return process

    def waiting(self, command):
        process = self.start(command)
        self.assertIn("waiting for a build slot", process.stderr.readline())
        self.assertIn(str(self.clone), process.stderr.readline())
        return process

    def test_two_run_at_once_and_a_third_waits_for_one_to_end(self):
        self.env["PLUSPLUS_MAX_BUILDS"] = "2"
        first, _ = self.holding(), self.holding()
        third = self.start("echo third")
        self.assertIn("all 2 in use", third.stderr.readline())
        self.assertIsNone(third.poll())
        first.communicate("\n", timeout=20)
        self.assertEqual(third.communicate(timeout=20)[0], "third\n")

    def test_the_line_moves_in_the_order_it_formed(self):
        order = self.clone / "order"
        first = self.holding()
        line = [self.waiting(f"echo {n} >> '{order}'") for n in range(4)]
        first.communicate("\n", timeout=20)
        for process in line:
            process.communicate(timeout=20)
        self.assertEqual(order.read_text().split(), ["0", "1", "2", "3"])

    def test_a_wait_past_the_limit_runs_nothing_and_exits_75_naming_the_holder(self):
        self.holding()
        late = self.start("echo ran", PLUSPLUS_BUILD_WAIT_SECONDS="0.2")
        out, err = late.communicate(timeout=20)
        self.assertEqual((late.returncode, out), (75, ""))
        self.assertIn(f"so nothing ran:\n  {self.clone}, since ", err)

    def test_a_killed_holder_leaves_its_slot_free(self):
        self.holding().kill()
        self.assertEqual(self.start("echo next").communicate(timeout=20)[0], "next\n")

    def test_a_build_stopped_as_it_starts_stops_its_command(self):
        # The command ends by itself in time, so a failure leaves nothing running.
        holder = self.start("trap 'echo stopped; exit 3' TERM; echo started; "
                            "for _ in $(seq 50); do sleep 0.1; done", "-c", SLOW_START)
        holder.stdout.readline()
        holder.send_signal(signal.SIGTERM)
        self.assertEqual(holder.communicate(timeout=20)[0], "stopped\n")
        self.assertEqual(holder.returncode, 3)

    def test_a_command_inside_a_slot_needs_no_other(self):
        nested = self.start(f"'{sys.executable}' -I '{SCRIPT}' '{self.clone}' echo inner")
        self.assertEqual(nested.communicate(timeout=20), ("inner\n", ""))

    def test_the_commands_status_and_errors_come_through(self):
        failed = self.start("echo broke >&2; exit 65")
        self.assertEqual(failed.communicate(timeout=20), ("broke\n", ""))
        self.assertEqual(failed.returncode, 65)


if __name__ == "__main__":
    unittest.main()
