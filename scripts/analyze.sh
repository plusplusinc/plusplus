#!/bin/bash
# Lists the declarations and imports nothing uses, SwiftLint's analyzer_rules (.swiftlint.yml), one
# a line, into the file given, which stays unwritten when the analyzer fails. It needs every file's
# compiler call, so it first builds the app for the simulator from nothing. Too slow for a PR's
# checks, so the night starts it (scripts/nightly-tooling.py tally) and the digest lists what it found.
#
#   scripts/analyze.sh <file>
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

out="${1:?usage: scripts/analyze.sh <file>}"
swiftlint=$("$ROOT/scripts/lint-tools.sh" path swiftlint)
cd "$ROOT"

# A folder of its own, so the build from nothing leaves the checkout's warm one alone.
DERIVED_DATA="$ROOT/.build/analyze"
rm -rf "$DERIVED_DATA"
trap 'rm -rf "$DERIVED_DATA"' EXIT
SIMULATOR_NAME=$(shared_simulators any)
run_xcodebuild analyze build -configuration Debug

found="$RESULTS/analyze.txt"
status=0
"$swiftlint" analyze --compiler-log-path "$RESULTS/analyze.log" > "$found" 2> "$RESULTS/analyze.err" || status=$?
# It exits 2 on findings, and 0 having read no file, as when it can't follow the build's log.
if [ "$status" -ne 0 ] && [ "$status" -ne 2 ] ||
    ! grep -qE 'Done analyzing! .* in [1-9][0-9]* files?\.' "$RESULTS/analyze.err"; then
    echo "swiftlint analyze failed (exit $status): $(tail -1 "$RESULTS/analyze.err")" >&2
    exit 1
fi
grep -E '\((unused_declaration|unused_import)\)$' "$found" | sed "s#^$ROOT/##" > "$out.part" || true
mv "$out.part" "$out"
echo "analyzer: $(grep -c '' "$out" || true) unused"
