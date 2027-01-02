#!/bin/bash
# Fails when the app or the tests hold more lines of copied Swift than the number below, naming
# the copies origin/main doesn't have. GitHub's "Script tests" job runs it on every PR; it isn't
# part of scripts/lint.sh because it needs Node, which Xcode Cloud doesn't have.
#
#   scripts/dup.sh
#
# Lines, not jscpd's own percentage, which lets a copy in as the code grows and fails a PR that
# only deletes. Each number is less than one copy (6 lines) above what was there when it was set.
# It may only go down: after a clean-up, lower it to just above what a passing run prints.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

APP_LINES=270
TEST_LINES=925

# The shipped schemas are left out: a shipped version never changes, and each repeats the last.
IGNORE='**/__Snapshots__/**,**/.build/**,**/*SchemaV*.swift,**/*Schema+Shipped.swift'

status=0
#   check <name> <most lines> <folder>...
check() {
    local name=$1 most=$2 report lines
    shift 2
    report=$(npx --yes jscpd@5.4.3 --format swift --min-lines 6 --min-tokens 50 --ignore "$IGNORE" \
        --no-colors --baseline-from-ref origin/main "$@" 2>&1) || { printf '%s\n' "$report" >&2; exit 1; }
    # The Total row's one "<lines> (<percent>%)" that comes first is the duplicated lines.
    lines=$(sed -nE '/Total:/s/^[^(]*[^0-9(]([0-9]+) \(.*/\1/p' <<< "$report")
    [ -n "$lines" ] || { printf '%s\n' "$report" >&2; echo "dup.sh found no total in jscpd's report" >&2; exit 1; }
    echo "$name: $lines copied lines, at most $most"
    [ "$lines" -gt "$most" ] || return 0
    status=1
    {
        grep -A 2 -F '[NEW]' <<< "$report" || echo "No copy is new since origin/main: one it has grew."
        echo "Share the block between its two places. Raise the number in scripts/dup.sh only for a copy that has to stay, and say why in the PR."
    } >&2
}

check App "$APP_LINES" App Packages/Sources "PlusPlusWatch Watch App" WorkoutActivity
check Tests "$TEST_LINES" Packages/Tests PlusPlusUITests
exit "$status"
