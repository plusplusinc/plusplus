#!/bin/bash
# Formatting, lint, and spelling, the same way CI runs them.
#
#   scripts/lint.sh                  # whole tree, and each agent's model, check only; non-zero on any finding
#   scripts/lint.sh --fix            # apply SwiftFormat and SwiftLint autocorrections first
#   scripts/lint.sh --fix <paths>    # only these files; what the edit hook runs
#
# Scope lives in the tools' own configs (.swiftformat, .swiftlint.yml), not here.
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
cd "$ROOT"

fix=false
if [ "${1:-}" = "--fix" ]; then
    fix=true
    shift
fi

swift_files=()
for path in "$@"; do
    case "$path" in *.swift) [ -f "$path" ] && swift_files+=("$path") ;; esac
done
whole_tree=$([ "$#" -eq 0 ] && echo true || echo false)

status=0
if $whole_tree || [ "${#swift_files[@]}" -gt 0 ]; then
    # Required only for Swift. A docs-only path list gets only the checks below.
    # The pinned versions (scripts/lint-tools.sh), never whatever is on PATH, so a new release
    # changes nothing here or on Xcode Cloud until a PR raises the pin.
    swiftformat=$(scripts/lint-tools.sh path swiftformat) || exit 1
    swiftlint=$(scripts/lint-tools.sh path swiftlint) || exit 1
    targets=("${swift_files[@]+"${swift_files[@]}"}")
    if $fix; then
        "$swiftformat" --quiet ${targets[@]+"${targets[@]}"} $($whole_tree && echo .)
        "$swiftlint" lint --fix --quiet --force-exclude ${targets[@]+"${targets[@]}"} > /dev/null || true
    fi
    # Not --quiet: it drops the lines that say which file and rule, leaving only "did not pass".
    if ! format=$("$swiftformat" --lint ${targets[@]+"${targets[@]}"} $($whole_tree && echo .) 2>&1); then
        grep -E ': (error|warning): ' <<< "$format" >&2 || printf '%s\n' "$format" >&2
        echo "SwiftFormat: scripts/lint.sh --fix formats these." >&2
        status=1
    fi
    "$swiftlint" lint --strict --quiet --force-exclude ${targets[@]+"${targets[@]}"} || status=1
fi

scripts/check-us-english.sh "$@" || status=1

# Every shell and Python script parses: most route as docs, so nothing else in CI reads them.
# As the Mac runs them: /bin/bash, where there is one, and the grammar of macOS's Python 3.9. On
# Ubuntu's newer bash, a construct only bash 3.2 rejects still passes. ast.parse writes no
# __pycache__.
shells=() pythons=()
while IFS= read -r path; do
    [ -f "$path" ] || continue
    case "$path" in *.sh) shells+=("$path") ;; *.py) pythons+=("$path") ;; esac
done < <(if $whole_tree; then git ls-files '*.sh' '*.py'; else printf '%s\n' "$@"; fi)
shell=$([ -x /bin/bash ] && echo /bin/bash || echo bash)
for path in ${shells[@]+"${shells[@]}"}; do
    "$shell" -n "$path" || status=1
done
if [ "${#pythons[@]}" -gt 0 ]; then
    python3 -I -c '
import ast, sys
failed = False
for path in sys.argv[1:]:
    try:
        ast.parse(open(path, "rb").read(), path, feature_version=(3, 9))
    except SyntaxError as error:
        print(f"{path}:{error.lineno}: {error.msg}", file=sys.stderr)
        failed = True
sys.exit(failed)
' "${pythons[@]}" || status=1
fi

if $whole_tree; then
    # Every build setting lives in Config/*.xcconfig; the project file carries none. Xcode's
    # wizards sometimes write one in (the Xcode Cloud setup wrote PRODUCT_NAME).
    pbxproj="PlusPlus.xcodeproj/project.pbxproj"
    if grep -qE '^\s*[A-Z_]+ = .*;$' "$pbxproj"; then
        echo "$pbxproj: build settings belong in Config/*.xcconfig; scripts/project-settings.py strip takes these out and prints them:" >&2
        grep -nE '^\s*[A-Z_]+ = .*;$' "$pbxproj" >&2
        status=1
    fi

    # The @State vars .swiftlint.yml's baseline lets stay not private: writing it again can't let
    # in a new one. Lower the number with the list.
    SHARED_STATE=103
    listed=$(grep -o '"ruleIdentifier"' .swiftlint-baseline.json | grep -c '' || true)
    if [ "$listed" -gt "$SHARED_STATE" ]; then
        echo ".swiftlint-baseline.json lists $listed findings, over its $SHARED_STATE: make the new @State private, or move what another file needs into a type of its own that the view holds." >&2
        status=1
    fi
fi

# Each agent's model matches docs/agent-tooling.md's "Models by task": on the whole tree, and on a
# path list holding what sets a model, as a docs-only PR's lint is.
models=$whole_tree
for path in "$@"; do
    case "$path" in docs/agent-tooling.md | .claude/agents/* | .claude/skills/* | scripts/nightly-*) models=true ;; esac
done
if $models; then
    python3 -I scripts/models.py check || status=1
fi

# The agent docs' word budget: what every session reads (CLAUDE.md) and what agents load with
# their work. Adherence falls as instructions grow, so adding a line means cutting one. Lower a
# number when a cut leaves room; raise one only in a PR that says what the added words earn.
CLAUDE_MD_WORDS=1695
AGENT_DOCS_WORDS=24589
budget=$whole_tree
for path in "$@"; do
    case "$path" in */CLAUDE.md | CLAUDE.md | *.claude/agents/* | *.claude/skills/* | *.claude/rules/* | *docs/agent-tooling.md) budget=true ;; esac
done
if $budget; then
    # Counted with awk, not `wc -w`: on Linux in the C locale `wc` leaves out a word made only of
    # non-ASCII characters (an arrow, a dash), so a count that passed there failed on the Mac.
    count_words() { awk '{ n += NF } END { print n + 0 }'; }
    claude_md=$(count_words < CLAUDE.md)
    agent_docs=$(cat CLAUDE.md .claude/agents/*.md .claude/skills/*/SKILL.md .claude/rules/*.md docs/agent-tooling.md | count_words)
    if [ "$claude_md" -gt "$CLAUDE_MD_WORDS" ]; then
        echo "CLAUDE.md: $((claude_md)) words, over its budget of $CLAUDE_MD_WORDS. Cut as many as were added, or move them to the rules file or skill that needs them." >&2
        status=1
    fi
    if [ "$agent_docs" -gt "$AGENT_DOCS_WORDS" ]; then
        echo "agent docs (CLAUDE.md, .claude/agents, skills, rules, docs/agent-tooling.md): $((agent_docs)) words, $((agent_docs - AGENT_DOCS_WORDS)) over their budget of $AGENT_DOCS_WORDS. Cut as many as were added: a rule a script or check now holds, one said in another file, or one the ledger shows unused." >&2
        status=1
    fi
fi

# The last line says how it went either way: piped into `tail`, the exit status is `tail`'s.
[ "$status" -eq 0 ] && echo "lint ok" || echo "lint FAILED: see above"
exit "$status"
