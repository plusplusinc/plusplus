#!/bin/bash
# Lists the declarations and imports nothing uses, SwiftLint's analyzer_rules (.swiftlint.yml), in
# .build/unused.txt: the commit it read, then a finding a line. A run that fails leaves the last
# list, and one with no Swift changed since only touches it. It builds the app from nothing, for
# every file's compiler call, then reads the files one at a time, about 15 minutes in all, so no
# PR waits on it: the night starts it (scripts/nightly-tooling.py tally) and the digest has the list.
#
#   scripts/analyze.sh
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
cd "$ROOT"

out=.build/unused.txt
head=$(git rev-parse HEAD)
exec 9> .build/unused.lock
lockf -s -t 0 9 || { echo "another run has not finished" >&2; exit 1; }
if [ -f "$out" ] && git diff --quiet "$(head -1 "$out")" "$head" -- '*.swift' .swiftlint.yml 2> /dev/null; then
    touch "$out"
    exit
fi

swiftlint=$(scripts/lint-tools.sh path swiftlint)
# A folder of its own, so building from nothing leaves the checkout's warm one alone. SwiftLint
# reads the modules in it, so it goes only at the end.
DERIVED_DATA="$ROOT/.build/analyze"
rm -rf "$DERIVED_DATA"
trap 'rm -rf "$DERIVED_DATA"' EXIT
SIMULATOR_NAME=$(shared_simulators any)
run_xcodebuild analyze build -configuration Debug

# SwiftLint takes a file's first call. The package builds for the iPhone and the Watch, and read as
# the Watch's, code under `#if os(iOS)` uses nothing.
calls="$RESULTS/analyze-calls.log" err="$RESULTS/analyze.err"
grep -E -- '-target [a-z0-9_]+-apple-ios' "$RESULTS/analyze.log" > "$calls"
grep -E -- '-target [a-z0-9_]+-apple-watchos' "$RESULTS/analyze.log" >> "$calls"
found="$RESULTS/analyze.txt" status=0
"$swiftlint" analyze --compiler-log-path "$calls" > "$found" 2> "$err" || status=$?
# It exits 2 on findings, and 0 when it could read no file or not follow one's imports.
if [ "$status" -ne 0 ] && [ "$status" -ne 2 ] || grep -m 1 'no such module' "$err" ||
    ! grep -qE 'Done analyzing! .* in [1-9][0-9]* files?\.' "$err"; then
    echo "swiftlint analyze failed (exit $status): $(tail -1 "$err")" >&2
    exit 1
fi

{
    echo "$head"
    while IFS= read -r row; do
        row=${row#"$ROOT/"}
        IFS=: read -r file line _ <<< "$row"
        # SwiftLint doesn't count `$name` as a use of an @State var.
        name=$(sed -nE "${line}s/.*@State (private )?var ([A-Za-z0-9_]+).*/\2/p" "$file")
        [ -n "$name" ] && git grep -qF "\$$name" -- '*.swift' || echo "$row"
    done < "$found"
} > "$out.part"
mv "$out.part" "$out"
