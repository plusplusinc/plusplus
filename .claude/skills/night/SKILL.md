---
name: night
description: The night's whole job, run by the Claude app's scheduled task "plusplus-night" at midnight: read usage, catch up, tally, run the retro, the setup review when due, and the night's cards, then write the digest, whose first line says whether the night ran, and the recap. Never use it by hand or with the maintainer.
---

Nobody is here to ask, so never ask: a step that can't go on records why and goes to step 8.
This session sits in a worktree of its own, where a card is built, but the night's files are
the main checkout's: `scripts/nightly-tooling.py night` prints `<night>`, its
`.build/retro/<date>/`, then `<n>`, its `scripts/nightly-tooling.py`. Run each `<n>` command
alone, nothing piped or chained: past 7:45 the guard passes only such a call. In order:

1. **Begin.** Keep what `scripts/conversations.py --last-run` prints. `<n> begin <night>`.
   Load `mcp__ccd_session_mgmt__set_remote_control` (ToolSearch, `select:`) and call it with
   `self`, `true`, for the maintainer's phone; refused, go on.
2. **Read usage.** Load `mcp__ccd_session_mgmt__get_usage` with ToolSearch (`select:` it), call
   it with no arguments, and Write what it returned, as it is, or its error, to `.build/usage.json`
   in this session's folder. `<n> usage <night> <that file>`; on exit 1, `<n> outcome
   <night> failed usage "<its line>"` and go to step 8.
3. **Catch up.** `scripts/nightly-retro.sh catch-up <night>`, then
   `scripts/nightly-retro.sh release <night>` (timeout 600000).
4. **Tally.** `<n> tally <night>`. Then `scripts/work-pace.py`; do as it prints.
5. **Retro.** Run the Skill tool with `retro`, args `nightly`, and follow it to its end. When
   `--last-run` now prints other than at step 1, `<n> outcome <night> ran`; otherwise
   `outcome <night> failed retro "<why, one line>"`. When it opened a PR, start a `reviewer`
   in the foreground on its branch here, against `origin/main` and the retro skill: is each hunk
   true, needed, and safe to land unseen, and nothing private? It ends on `Verdict: merge` or
   `Verdict: wait: <why>`. Comment on the PR with two lines, never the rest, which may quote
   what is private: `Retro review at <the head it read>` and its verdict. Then `<n> retro
   <night>`, with a 600000 ms timeout, again while it exits 3. Otherwise go on.
6. **Review.** `<n> review <night>`. On exit 0, start a `general-purpose` agent in the
   foreground with `model: fable`, told to follow `.claude/skills/review-setup/SKILL.md` with
   `nightly` and to end with its report's one-line summary; Write that line to
   `.build/last-line.txt` in this session's folder, then `<n> review-end <night>`.
   On exit 2, `<n> outcome <night> failed review "<its line>"`.
7. **Cards.** Repeat: read usage again as in step 2, its exit 1 ending the repeat and recording
   nothing (the night ran); `<n> next <night>`.
   - Exit 0: run the Skill tool with `nightly-card`, args `<card> <worktree> <branch>` from its
     lines, to its last line; Write that line to the `last-line` file it printed, then `<n>
     decide <night> <card>` with a 600000 ms timeout, again while it exits 3 (armed,
     waiting for the merge).
   - Exit 1: stop repeating.
   - Exit 2 from `next` or `decide`: `<n> outcome <night> failed cards "<its line>"`, and stop.
8. **Digest.** `<n> digest <night>`.
9. **Recap.** Reply last, from the retro's report and the digest, in plain words
   about the app, never its runs, tests, or files. First line, under 180 characters: the
   digest's first, then what needs the maintainer, or "nothing needs you". Then, each where it has
   any: **Needs you** (each product call a card or PR waits on, linked), **Landed** (with its
   undo), **Retro** (found and fixed), **Stuck** (and what frees it), **Usage**. Load
   `PushNotification` with ToolSearch and send the first line after "PlusPlus: ".

Steps 3 and 4 never stop the night: a failed catch-up or build tops the digest, and the retro reports a
failed tally. Any other step that can't be done runs `outcome <night> failed <step> "<why>"`.
A call the guard denies says why: do as it says. After the retro's report, write no text
but the recap: `scripts/nightly-retro.sh show` prints that reply.
