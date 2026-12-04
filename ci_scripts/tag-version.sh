#!/bin/bash
# Gives a build from a release tag the tag's version: for CI_TAG `vX.Y.Z`, writes
# `MARKETING_VERSION = X.Y.Z` to Config/TagVersion.xcconfig, which Config/Base.xcconfig includes
# when present and git ignores. With no CI_TAG (a PR build) it writes nothing, so the version in
# Base.xcconfig stands. Any other tag fails, so no build reaches TestFlight under a version it
# wasn't tagged with. ci_post_clone.sh runs it; scripts/tag-version-test.py tests it.
#
#   CI_TAG=v0.3.0 ci_scripts/tag-version.sh [output xcconfig]
set -euo pipefail

out=${1:-"$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/Config/TagVersion.xcconfig"}
tag=${CI_TAG:-}
number='(0|[1-9][0-9]*)'

[ -n "$tag" ] || exit 0

if [[ ! "$tag" =~ ^v($number\.$number\.$number)$ ]]; then
    echo "tag $tag is not vX.Y.Z, the form a release's version is read from: tag again as, say, v0.3.0." >&2
    exit 1
fi

echo "MARKETING_VERSION = ${BASH_REMATCH[1]}" > "$out"
echo "MARKETING_VERSION = ${BASH_REMATCH[1]}, from tag $tag"
