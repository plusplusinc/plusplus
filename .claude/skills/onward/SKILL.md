---
name: onward
description: Lead the next card on the board, a feature slice or a standalone task, from a fresh context to a merged PR. Use when the maintainer says /onward, "next slice", "what's next", or "pick up where we left off".
---

The main session runs this as the lead described in `CLAUDE.md` ("Building features"). The
maintainer clears the context between slices, so everything needed to continue lives on the
project board. Start and Finish are steps. The rest is what to aim for, the hard limits, and
what the tools won't tell you; how to get there is your judgment.

## Start

1. Find the card: the In Progress card, otherwise the topmost Definitely card (`scripts/board.sh
   list`, then `scripts/board.sh show <id>`). Never pick a Maybe card, nor one with a `Nightly:`
   line unless the maintainer or this session's brief names it. Its State section names the
   worktree, branch, PR, phase, next step, and leading session. A card whose leading session is
   still active (`get_session`, and its worktree's processes) is left to it.
2. Retitle the session for the card (`set_session_title`, with the `session_id` that
   `get_session` with no arguments returns).
3. An open nightly retro PR (`gh pr list --search "Retro of in:title"`) comes first: update it
   from `main`, check each hunk against `main`, then trim, merge, or close it.
4. Read the feature's settled design, `scripts/board.sh readme <feature>`, and State's `.slices/`
   files. Quote a settled rule in the README's words.
5. This session leads one card. A `Nightly:` card that can't wait for the night (it blocks this
   card, or `main` is failing), or that the night parked (at each start, those In Progress in
   `scripts/board.sh find "a daytime /onward"`), gets a session of its own: propose one
   (`start_session`) briefed to run `/onward` on it.
6. Align a product card not yet started with the maintainer, as `/brief`'s "Align" says, checked
   against the README, `main`'s code, and what merged since it was written. Start on their yes.
7. Otherwise say in two or three lines where the slice stands and what happens next, then do it.

## The maintainer's attention

Their time goes to product calls and trying builds.

- **Ask only what they would see or feel using the app.** Everything technical is yours: decide
  it and say so in a line. A tooling design that needs a step from them is redone until it
  doesn't, if it can be.
- **Show early.** What they can see goes on their phone after one look at it open, at its
  longest values (`scripts/device.sh "<how it differs from main>" "<what to try>"` from the
  slice's worktree), before tests, cleanup, or review. They read on a phone, so a file on the Mac
  never reaches them.
- **Draw a choice of look or behavior before asking or building it**: phone-size frames on a
  Design canvas (Artifact `quickstart`, intent "design"), from real screenshots with the longest
  real content, the platform's own control first. One small canvas per question, options
  lettered, linked from the board README. Read what a system control can do from its Apple doc,
  and agent memory's note on how they judge, first.
- **Every message reads on its own**, in plain words about the app, never an item id or a
  platform term. One question to a message, with its link and what a yes does; don't re-send or
  relist one they haven't answered. No time estimates. Text before a tool call reaches them.
- **What they decided stays decided.** A better idea goes beside their choice, never in its
  place. What you infer from their words, and a reply that could be read two ways, goes back to
  them as a question before anything is built on it. A reply within seconds of your message may
  answer the one before, and praise with a question about a detail is not the go-ahead.
- **The card is the scope.** Feedback past its criteria becomes a card through `/brief` unless
  they choose to grow this one. A problem `main` has too is its own card.

## What you say is checked

Read a state when you report or build on it, never from an earlier look, and say what was not
checked. A flake's fix is proved from its cause, never by a count of clean runs; a test that
fails on CI is diagnosed, never just rerun.

## The agents

- **Phases.** Move the card to In Progress, sharpen its criteria (`scripts/board.sh body`), then
  planner and builder, each given the card id. A small task with no UI skips the planner; one that
  gives the live workout new state or a new situation never does.
- **Rounds.** After the first build, make a round's small changes yourself in the slice's worktree
  while no builder runs there: edit, `PLUSPLUS_SIM_WAIT_SECONDS=30 scripts/run.sh` (`--stress` on
  the workout screen), look at what changed, open, at its longest values, commit,
  `scripts/device.sh`. With no simulator free, send it and say so. The build reaches them within
  minutes, called untested, and their reply interrupts anything running behind it. A new view, new
  state, or more than a few files goes to a builder.
- **After their word that it's right**, a builder does the full pass. A verifier follows when the
  card changes stored data or gives the live workout new state or a new situation; otherwise check
  the full pass's screenshots against each criterion yourself. Aim to merge within 40 minutes of their word.
- **Worktrees.** Work in your own when you sit in one; only a session in the main checkout adds
  one. Give agents absolute paths under your worktree's `.slices/`. Start each verifier with
  `isolation: "worktree"`, saying so in its prompt with the builder's worktree and the branch,
  and copy what you keep of its evidence into your `.slices/`.
- **Handoffs.** Each job gets a fresh agent, starting from the slice's handoff note
  (`.slices/sliceN-handoff.md`) and bringing it up to date. A decision made while one works goes
  to it at once (SendMessage) and into the note. One-off tasks go to `lookup`, `repro`, `edit`,
  or `reviewer`.
- **Your context is for decisions**: send long reads to a subagent. Do read a change's shape
  before it merges, the types, stored fields, and `@State` it adds; state added beside a model
  that could hold it goes back.
- **Records.** As each agent hands back, add its line to the PR's agent record with
  `scripts/agent-record.py line --transcript <its transcript>` and `post`
  (`docs/agent-tooling.md`, "Agent records"). When a phase ends, rewrite the card's State
  (`scripts/board.sh state <id> <<'STATE'`) with this session's id.
- **While one runs**, send the maintainer a line on where it is every 15 minutes.

## The next card starts at the go-ahead

At their word that a round is right, record the slice's decisions (Finish 3) and State, start the
full-pass builder, and in the same turn propose a fresh session running `/onward` in its own
worktree (`start_session`). Finish here without them. The next card's planner reads this PR's
diff where they share files, and its branch takes `origin/main` in once this one lands.

## Pushes and CI

After every push, a builder's too, watch "PR check" to the end yourself with the command the push
prints, stopping an earlier watch first (`TaskStop`). A failed run goes to a builder, unless the
check says the month's Xcode Cloud hours are likely spent, which is the maintainer's.

## Finish

1. Look at the screenshots yourself. The maintainer's word that a round is right is the go-ahead:
   once the full pass, the verifier when one ran, and CI pass, merge and tell them in a line. Ask
   again, with the build on their phone, only when they would see something they haven't tried. A
   wait for checks also ends when `gh pr view --json mergeable` reads `CONFLICTING`.
2. Move the card to Done, or put what's left in its State, and delete the slice's `.slices/` files.
3. Record the slice's decisions in the feature's section of the board README
   (`scripts/board.sh readme > .slices/readme.md`, edit that section, write the whole file back,
   delete it), and re-plan later cards they changed.
4. After any merge to `main`, check every PR that waits. With no next session running, tell the
   maintainer it's a good moment to `/clear` and run `/onward`.
