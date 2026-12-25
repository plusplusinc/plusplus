# Agent tooling

How Claude Code (and Xcode's own agent, which reads the same `AGENTS.md`) is wired into this
repo. Everything here is committed and shared; per-developer overrides go in
`.claude/settings.local.json`, which is gitignored.

## Scripts and skills

`scripts/` is the single source of truth for building, testing, linting, and running. The
project skills in `.claude/skills/` wrap them with the judgment an agent needs (what to check in
a screenshot). Xcode Cloud runs `scripts/lint.sh` too, so the agent, a
human, and CI cannot disagree about what "clean" means.

## CLI, script, or MCP

Reach an external service through its own CLI by default: `gh`, `asc`, `xcrun`, `wrangler`.
Agents already know these, the commands show in the transcript, and there is nothing to
maintain. A script in `scripts/` has to earn its place by holding something the CLI doesn't
know:
- A rule of this repo. `board.sh` knows that board order is the queue, what the State section
  is, that cards stay drafts until `/brief` publishes them, and that an empty body must not
  blank a card (#49).
- A sequence that has to run the same for an agent, a human, and CI (`lint.sh`, `test.sh`).
- A permission boundary: one allowlisted script instead of a broad grant like `gh api`.

Before adding a wrapper, and whenever one breaks, ask whether an agent working from the CLI
alone would get it right every time. If it would, don't write the wrapper, or delete it.

A script that agents call is a tool for agents, so it follows [Anthropic's guidance on writing
tools](https://www.anthropic.com/engineering/writing-tools-for-agents):
- Few commands, each named for one job (`board.sh show`, `board.sh state`), not one per API
  endpoint.
- Each command costs what its name suggests: `board.sh show <id>` reads that one card, not
  the whole board (see Quotas, below).
- Output is short plain text holding what the agent needs next (title, status, the ids it
  will pass back), with a flag for more when more is needed.
- An error says what went wrong and what to do next. "No item" from `board.sh` says where to
  find the right id, and a spent quota names the time it resets.
- Usage with examples, printed when the script runs bare.

Use an MCP server only when there is no workable CLI, when the tool keeps state between
calls, or when it has to run where there is no shell. `xcode` (live diagnostics and previews)
and `sosumi` (Apple's docs render client-side) qualify. Don't wrap a CLI the agent can already
run: every server's tool definitions take up context in every session. That cost is why
XcodeBuildMCP was rejected (below). Mario Zechner [measured an MCP server against an
equivalent CLI](https://mariozechner.at/posts/2025-08-15-mcp-vs-cli/) and found little
difference in success or cost. He recommends a good CLI over an MCP server that wraps one.

## Quotas

GitHub's GraphQL API allows 5,000 points an hour, shared by every session and every `gh` call
on the account; spending it locks them all out until the reset. Check what is left with
`gh api graphql -f query='{rateLimit{remaining resetAt}}'`, which costs nothing. It sometimes
answers from a second counter with another `resetAt`, so compare only readings that share one.
`gh api rate_limit` disagrees with it: its top-level figures are the REST quota, and on
2026-10-13 its `resources.graphql` showed 0 used while the GraphQL query showed 1,202.

A `board.sh` command costs a point or two (2026-10-13): `list` and `find` (per 100 items),
`show`, and reading `readme` one each, and `show` with every id on the board is still one
(up to 100 ids); `body`, `title`, `state`, `status`, `move`, and `feature` two,
a lookup and a mutation; `add` three, with its list. Writing `readme` and `publish` make the same two and are not
run to measure them, since one rewrites the README and the other makes a public issue. When the
quota is spent, `board.sh` prints the reset time and exits; a retry would spend whatever comes
back.

The `/pr` skill and `docs/xcode-cloud.md` wait on CI by polling once a minute: a run takes about
twenty minutes, so polling faster spends quota and gains nothing.

## Hooks

One `PostToolUse` hook, `.claude/hooks/on-edit.sh`, runs `scripts/lint.sh --fix` on every file
an agent changes with Edit or Write and returns remaining findings to the agent. Because it is
the same script CI runs, nothing the hook accepts can fail later.

A `SessionStart` hook runs `scripts/tidy.sh` in the background, logging
to `.build/tidy.log`; from a worktree it runs the main checkout's copy. It removes worktrees and branches whose work has landed: their tip is
in `main` or in a merged PR; an idle agent worktree, not its branch, goes once its lines reach `main`.
Agents' worktrees with commits outlive the agent, and nothing else removes them; after an idle
day, unlocked and unused, tidy deletes the build folders in its `.build/`. It keeps one that
a running process (a Claude session, a shell) has as its working directory. It also keeps the
simulator runtimes on the newest iOS, the one Xcode's SDK targets: it downloads that runtime when
it is missing (the download runs on after the hook's two minutes, logging to
`.build/runtime-download.log`) and, once it is installed, deletes the older ones and the
simulators left on them, after moving the shared ones no one holds onto it.

`.claude/hooks/night-guard.sh` is the night's guard (see "The nightly retro").
`.claude/settings.json` runs the main checkout's copy, in every session, as a `PreToolUse` hook
on Bash, Agent, file-editing, and MCP calls, and as a `Stop` hook; only a night session's calls
are judged.

`.claude/hooks/pre-push` is git's, not Claude Code's: it reminds an agent that pushes to watch the
checks. `scripts/tidy.sh` turns it on.

Before writing a hook or a script that makes Claude Code behave a certain way, check whether its
own configuration does it: an agent definition's `model:`, `tools:`, and `hooks:` (a hook for
one kind of agent, which an agent can add; a `Stop` there runs as that agent stops), a
permission rule, a setting. Built in, it needs no edit to `.claude/settings.json`, which agents
are denied.

## Models by task

Each role's model is set here and nowhere else decides it. `scripts/models.py check`, which
`scripts/lint.sh` runs, fails when an agent definition in `.claude/agents/` or a nightly script
disagrees with this table, when a definition or a script's `<NAME>_MODEL` has no row, when a
row's definition or script doesn't exist, when two definitions share a name, when a row names a
version rather than an alias, when a script in `scripts/`
starts `claude -p` without passing a `--model` the table sets, and when the verifier shares the
builder's model. "Set in" says where each is set: a definition's `model:` and `effort:`, or a
nightly script's `<NAME>_MODEL` and `<NAME>_EFFORT`, which it passes as `--model` and
`--effort`. The model is always an alias (`fable`, `opus`, `sonnet`, `haiku`), which follows its
family's newest release, as the maintainer decided on 2026-12-22. Two things hold one back: an
out-of-date Claude Code, and a caller on an older version of the same family, whose version the
agent takes ([subagents](https://code.claude.com/docs/en/sub-agents#choose-a-model)).

A one-off task goes to the agent defined for its kind: `lookup`, `repro`, `edit`, or `reviewer`,
started with no `model`, since a call's `model` overrides the definition's. Nothing enforces
that at the call, and the instruction is to use the four kinds; the check fails a skill or a
definition whose text passes a `model:` to one of this repo's agents. A built-in started with no `model` runs, by
[the subagents doc](https://code.claude.com/docs/en/sub-agents#built-in-subagents):
general-purpose on `CLAUDE_CODE_SUBAGENT_MODEL` when it is set, else the caller's model; Plan on
the caller's model and Explore on the caller's (or the `opus` alias's when the caller runs
Fable), since that variable alone doesn't change either; claude-code-guide on Haiku and
statusline-setup on Sonnet. `/code-review` and `/simplify` start their own reviewers, on models
this table doesn't set. The retro and setup review rows are general-purpose agents their skills
start: the Agent tool takes no effort, so the check finds `model: fable` in the
skill and the effort is the night session's. That session, on the model its scheduled task sets
in the app, leads the night's cards itself. `lookup` and `reviewer` keep Bash, which could write or commit;
only their instructions keep them from changing anything.

| Role | Set in | Model | Effort | Why | Set | Evidence |
|---|---|---|---|---|---|---|
| lead | user settings | `opus[1m]`, or the app's choice | medium | The maintainer's setting, not the repo's; a change there is a question for them | — | Fable 5.2 on 2026-11-11, in a session started from the phone, while the settings name `opus[1m]` |
| planner | `.claude/agents/planner.md` | `fable` | high | A plan's mistakes cost every later phase | 2026-11-11 | The card's starting choice; no record yet |
| builder | `.claude/agents/builder.md` | `opus` | high | Builds from a written plan, the longest phase, so a mid-tier model | 2026-11-11 | The card's starting choice; Opus built every slice before this table |
| verifier | `.claude/agents/verifier.md` | `fable` | high | Finds what the builder missed, so the strongest, and not the builder's model | 2026-11-11 | The card's starting choice; no record yet |
| retro | `.claude/skills/retro/SKILL.md` | `fable` | — | Judges a day's work and edits the rules | 2026-11-11 | The card's starting choice; it ran on the interactive default before |
| setup review | `.claude/skills/night/SKILL.md` | `fable` | — | Weighs the whole setup once a month | 2026-11-11 | The card's starting choice; it ran on the interactive default before |
| lookup | `.claude/agents/lookup.md` | `haiku` | low | Finds a file, a symbol, or a fact, or reads documentation and quotes what it says | 2026-11-11 | The card's starting choice; no record yet |
| repro | `.claude/agents/repro.md` | `sonnet` | medium | Drives the simulator through `/run`'s steps, which the smallest model follows less surely | 2026-11-11 | A judgment, not measured; the first trial to run if repros come back right |
| edit | `.claude/agents/edit.md` | `sonnet` | medium | A rename or a move whose every step is given | 2026-11-11 | The card's starting choice; no record yet |
| reviewer | `.claude/agents/reviewer.md` | `fable` | high | A second opinion on a diff, a plan, or a decision; not `/simplify`'s or `/code-review`'s reviewers, which those skills start | 2026-11-11 | The card's starting choice; no record yet |

The table's efforts take no effect today. The maintainer's user settings set
`CLAUDE_CODE_EFFORT_LEVEL=medium`, which Claude Code puts ahead of a definition's `effort:` and
of `--effort` ([model configuration](https://code.claude.com/docs/en/model-config#adjust-effort-level),
[subagents](https://code.claude.com/docs/en/sub-agents)), so every agent runs at `medium` while it
is set. The definitions and scripts set theirs anyway, so they apply once it is gone.

Which setting wins for a subagent's model, by
[the subagents doc](https://code.claude.com/docs/en/sub-agents#choose-a-model): the Agent tool's
`model`, then the definition's `model:`, then `CLAUDE_CODE_SUBAGENT_MODEL`, then the caller's
model.

A session runs the agent definitions its own checkout had when it started, so after a merge that
changes `.claude/agents/`, the lead brings its checkout up to `main` and starts a fresh session
before the next agent whose model matters.

A row on trial says so in its Set column, `2026-12-01, trial for 5 PRs`, and its Evidence names
the model it replaced; `scripts/models.py check` takes either form. `/review-setup` runs the
trials and writes their result back here.

## Agent records

Each PR carries a record of its agents as comments that start `Agent record`, the way each
verifier run leaves one that starts `Verifier record`: a comment can be added after the merge
without touching the squash commit, and the tally reads both in the same request. One line per
agent run, written by `scripts/agent-record.py line` from the usage line of the run's task
notification, never by hand:

```
Agent record
- builder, claude-opus-5-5, round 1: 205129 tokens, 126 tool uses, 20.7 min
- builder, claude-opus-5-5, round 2: 30471 tokens, 33 tool uses, 3.9 min
```

The role is a row above, a one-off by its agent's name, and the model is the one that served the
run: `--transcript` reads it from `~/.claude/projects/*/*/subagents/agent-<id>.jsonl`, or
`--model` passes it. One outside the row's family is recorded with the row's, `claude-opus-5-5
(table fable)`, and the tally counts the mismatch; given neither, the row's alias is stored, with
no version, and the lead and `general-purpose` need one. Round 1 is the build, and each
fix round after a verifier is the next. A resumed agent's notification counts its earlier runs'
tokens but only this run's tool uses and time (measured 2026-11-11), so `--after <their token
total>` keeps only this run's tokens. `scripts/agent-record.py post <pr> <line>...` adds the lines
as one comment; the lead adds them as `/onward` says.

`scripts/agent-record.py tally <since>` reads the PRs merged since a date, once, and prints per
role and model the runs, tokens and minutes per PR, the builder's fix rounds and failed pushes
per PR (a run cancelled by the next push is no failure), and the verifier's problems caught (its
record's `new` lines but `test`) and tests added per PR. A PR with no record is named as having
none and left out of the numbers. It costs about 2 GraphQL points per 100 PRs, plus about 1 to
read the checks of recorded PRs' failed-looking commits, and prints what it cost. Only comments
by the repo's owner, members, or collaborators count, since the repo is public.

## Rules

`.claude/rules/*.md` carry the detail that would bloat `CLAUDE.md`. Each has a `paths:` list and
loads only when a matching file is read: Swift conventions, SwiftUI and the design system,
SwiftData and CloudKit constraints, testing.

## MCP servers (`.mcp.json`)

- **sosumi** (`https://sosumi.ai/mcp`): Apple documentation, HIG, and WWDC transcripts as
  Markdown. Works with Xcode closed. Apple's own docs site renders client-side and returns
  nothing to a plain fetch, which is why this exists.
- **xcode** (`xcrun mcpbridge`): Apple's MCP server. Live diagnostics, symbol lookup, build
  settings, and SwiftUI preview rendering without booting a simulator. On Xcode 27 it runs
  headless: with Xcode ▸ Settings ▸ Intelligence ▸ "Allow external agents to use Xcode tools"
  set to Always, a background Xcode Service answers with Xcode closed. A new agent session is
  not approved until it calls XcodeOpenWorkspace on `PlusPlus.xcodeproj`, which may ask the
  maintainer to approve it; pass the returned workspace identifier to the other tools.

Not configured: [XcodeBuildMCP](https://github.com/getsentry/XcodeBuildMCP). It was assessed
and rejected: it duplicates the scripts for the agent only, needs Node, and costs about sixty
tools of context. The tap-and-describe layer is [AXe](https://github.com/cameroncooke/AXe),
installed by hand on the maintainer's Mac; it is not in the `Brewfile`, so `brew bundle` does
not get it, and `/run` records what it is good for and where it is unreliable.

## Plugins

`swift-lsp` from the official marketplace is enabled in `.claude/settings.json`. SourceKit-LSP
indexes the Swift packages with no configuration, giving go-to-definition, references, and
diagnostics. It does not understand the `.xcodeproj`; nearly all code lives in packages.

## The nightly retro

A scheduled task in the Claude desktop app, `plusplus-night`, starts a session every midnight
in a worktree of its own, cut from `main`, whose stored prompt is one line that runs `/night`
(`.claude/skills/night/SKILL.md`), so what the night does lives in the repo. The maintainer sets its permission mode to Auto in the
app, since the default mode stops at its first command to ask. The task runs
only while the app is open.

The night fast-forwards the main checkout to `origin/main`, since it runs that checkout's
`scripts/nightly-tooling.py` and the next night's worktree is cut from its `main`. An Amphetamine
trigger on power, with closed-display mode, keeps the Mac awake with the lid closed.

The night merges its own retro PR once a fresh `reviewer` passes it and CI is green. One that touches the app, or could loosen the night's limits (its
scripts, guard, and skills, what an agent may use, CI, lint), waits for a day's lead
(`retro_holds`).

Then come the setup review when due, and cards with a `Nightly:` line (`/brief` says which
qualify), each built in the session's own worktree: Claude Code refuses a subagent's edits in any
other. Each step is a command of that script, whose header says what each does and which gates it holds. The
guard (see "Hooks") holds a card's and the review's calls to their limits, and neither starts
until it has judged one of the session's calls. Claude Code's own sandbox can't
hold a card's writes instead: under it `gh` fails TLS verification and SwiftPM's nested sandbox
fails. A new gate starts from such a check on what happened (a merge, a push,
a run started); denying a command's spellings only narrows it.

## The monthly setup review

This file records today's choices and why; the setup review (`.claude/skills/review-setup/`)
keeps it true. Once a month, and again once a newer major Xcode is installed, it weighs the whole
setup against what's new and the retros' friction since. It edits
nothing itself: it writes a private report for the main checkout's `.slices/review-setup/` and cards each change
worth doing, this file's corrections included, and what costs money, changes an account, widens
what agents may do, or touches the maintainer's own setup is a question in the report.
The night runs it when `scripts/nightly-tooling.py review` says it is due; a run by hand
counts for its month.

## Parallel work

`claude --worktree <name>` gives an agent its own checkout under `.claude/worktrees/`.
DerivedData is already isolated per worktree because `scripts/common.sh` keys it to the
checkout. The checkouts share two permanent iPhone simulators, and one of each other device type,
each held by one checkout at a time (`scripts/shared-simulators.py`): from the first script that
boots it until the worktree's `scripts/sim.sh shutdown`, which an agent runs when its task
reports, passed or failed. The next holder gets it with the last one's apps and settings gone. One unused for
30 minutes (`PLUSPLUS_SIM_IDLE_MINUTES`) goes to whoever waits, and only the scripts count as
use, so an agent driving it with raw commands asks `scripts/sim.sh udid` for its id in each. Past two a boot waits up to
five minutes, then exits 75 naming the holders. They are permanent because a new simulator is
slow to boot and needs the maintainer's approval. `PLUSPLUS_SIMULATOR` names another.
Builds take turns too, two at once, with the same wait and exit (`scripts/build-slots.py`).

The feature subagents in `.claude/agents/`, the planner, builder, and verifier, run one at a time on a slice's branch, because
each phase needs the last one's files. The planner and builder work in the slice's worktree. A
day session's lead starts the verifier with the Agent call's `isolation: "worktree"`, since a
verifier that shares the lead's checkout is refused writes in the builder's worktree; it then
works in one of its own, `.claude/worktrees/agent-<id>` in the main checkout, at the PR's commit
detached, as its definition says. The
night's lead starts it with no isolation in its own worktree, the card's. Claude
Code holds an isolation worktree locked while its agent runs, removes a clean one, gitignored
files included, when the agent ends, and leaves its `worktree-agent-<id>` branch, which `scripts/tidy.sh` deletes; tidy skips a
locked worktree, and removes one left detached at a commit not in `main` once a merged PR
contains that commit. Claude Code refuses a Write or Edit in a worktree other
than the one an agent's session sits in, a git command an isolated agent aims at another
checkout with `git -C`, and its `git worktree add` at a path in the main checkout; a checkout in someone
else's worktree moves their branch, so no agent writes in another's, a capture's temporary
change (a slowed animation) included. Agent teams, Claude Code's experimental parallel mode, stay off; the lead proposes one only for work that is genuinely
parallel: a review through several lenses, debugging with competing hypotheses, or slices that
touch disjoint files.

## When the simulator, not the app, fails a test

A simulator keeps its settings across sessions, so one agent's leftovers can fail the next
one's UI test with nothing wrong in the app. On a shared simulator, `scripts/test.sh sim` runs
`scripts/sim.sh reset` first: light appearance, large text, and a keyboard that is not
minimized. On any other simulator it leaves the settings alone, since that one is a person's. A reboot is
`xcrun simctl shutdown "$(scripts/sim.sh udid)"`, and the next `run.sh`, `reset`, or `relaunch` boots it again;
`scripts/sim.sh erase` is the last resort, and agents erase only through it.

- The software keyboard stays minimized after `axe type`, whose hardware key events turn
  keyboard minimization back on: `reset` turns it off, and the next launch has the keyboard.
- An "AutoFill" bubble over the title fails its pixel checks: it is UIKit's edit menu, shown
  when a tap lands in a focused field while it is empty or on its caret, as in Reminders; no
  AutoFill setting removes it. Find the tap that hit the focused title; a reboot cleared it once.
- A gray panel over the keys reading "Speed up your typing by sliding your finger" fails a check
  of the keyboard's edge on Xcode Cloud only: a freshly erased simulator, as each CI run's is,
  shows that one-time tip a second or so after the keyboard first rises. `scripts/sim.sh erase`
  reproduces it; `dismissKeyboardTip()` in the UI tests taps its Continue.
- A UI test hangs: the test plan fails it after three minutes ("exceeded execution time
  allowance") and the run moves on.
- "Failed to establish communication with the test runner (Channel disconnected)" within
  seconds of starting: reboot.

## Permissions

`.claude/settings.json` pre-approves these in `scripts/` and no other script there: `build.sh`,
`test.sh`, `lint.sh`, `run.sh`, `device.sh`, `sim.sh`, `tidy.sh`, `board.sh`,
`check-us-english.sh`, `xcresult.py`, `ci-times.py`, and `conversations.py`. It also
pre-approves `xcodebuild -list`, `-showBuildSettings`, and `-version`; `xcrun xcresulttool` and
`simctl`; `git status`, `diff`, `log`, `show`, `branch`, and `fetch`; `gh pr view`, `list`,
`checks`, and `diff`; `gh issue list` and `view`; and `asc xcode-cloud`'s reads, artifact
downloads, and `run` (see `docs/xcode-cloud.md`). It denies `simctl erase`, `delete`, and
`create`; `altool` and `notarytool`, so no uploads or notarization; `git push --force` and `-f`;
`gh api` calls that start with `-X` or `--method` and PUT, PATCH, or DELETE; `gh repo edit`;
`asc xcode-cloud workflows update`; and edits to `.claude/settings*.json`.

`simctl erase` and `delete` take any device, or `all`, so a wrong argument would wipe a
person's simulators; `scripts/sim.sh erase` erases only the one the worktree holds, and only
`scripts/tidy.sh` deletes one. `simctl create` is denied: `scripts/sim.sh borrow` lends one. The
scripts are the gate for building, testing, and linting, so raw `xcodebuild build`, `swiftlint`,
and friends prompt.
