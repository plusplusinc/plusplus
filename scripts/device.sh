#!/bin/bash
# Builds the app for a physical iPhone, installs it, and launches it, and installs its Watch app
# on the paired Apple Watch when one is in reach; with no iPhone in reach, makes an install link
# instead.
#
#   scripts/device.sh "<line>"...                      # the one available iPhone, else a link
#   scripts/device.sh --from "<title>" <link> "<line>"...  # named for a project's thread
#   PLUSPLUS_DEVICE="<name or UDID>" scripts/device.sh "<line>"...
#   scripts/device.sh --list                           # the iPhone it would use, and why others not
#   scripts/device.sh --schema                         # this build's store versions and model hashes
#   PLUSPLUS_OLDER_SCHEMA=1 scripts/device.sh          # install over the phone's store schema anyway
#
# No flag forces a link: a direct install needs no step from the maintainer.
#
# Each line is a sentence for the maintainer, in plain words about the app: how this build differs
# from main, then what to try. The build shows them once, on its first launch, and again from
# Settings > About > This build, with the session it came from and a button that opens it
# (App/BuildNote.swift). They run several sessions at once, and can't tell otherwise whose build is
# on the phone. A build that differs from main is refused without a line.
#
# The phone is looked up each time, never stored, since the repo is public. It must be paired
# with this Mac and reachable: devicectl marks it unavailable when it is away or off the Mac's
# Wi-Fi, and then the script makes a link. The build targets any iPhone, not this one, since
# xcodebuild refuses a locked phone as a destination while devicectl installs on it: a locked
# phone that is reachable takes the install but not the launch, and the script says to open the
# app there. When the install itself fails, devicectl's reason is printed, it makes a link, and it
# exits 1, since the build is not on the phone. The build is incremental in the worktree's
# .build/device, apart from the simulator's derived data so both can build at once.
#
# The workouts on the phone must survive every install, so scripts/phone-data.py copies the app's
# store off it just before each one, into phone-backups beside the main checkout, outside the
# public repo, and compares the store after. No backup, or a workout in progress, stops the
# install; anything gone after it fails the run. Two installs at once would compare each other's
# work, so the second is refused. An install by link gets none of this: the phone is out of reach.
#
# The link is a development-signed .ipa, an install manifest, and a one-button page, deployed
# under a fresh random path as static assets of a Cloudflare Worker on workers.dev. Opened in
# Safari on a phone in the team's provisioning profile, Install installs the build. Every
# worktree stages its builds in the main checkout's .build/phone-link/site, and a deploy serves
# only the latest two there, so older links stop working. The Worker's name and host come from
# the environment or Config/Local.xcconfig (this worktree's, else the main checkout's), never
# from the repo:
#
#   PLUSPLUS_BUILDS_WORKER = <worker name>
#   PLUSPLUS_BUILDS_HOST = <worker name>.<account subdomain>.workers.dev
#
# A host, not a URL, because xcconfig reads // as the start of a comment. Deploying needs
# wrangler, logged in to the account.
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

DERIVED_DATA="$ROOT/.build/device"
# The archive and export are this worktree's; the site deployed from is shared by all of them.
MAIN=$(dirname "$(git -C "$ROOT" rev-parse --path-format=absolute --git-common-dir)")
# Automatic signing needs someone to sign as when a build adds a capability the cached profile
# lacks. No Apple account is signed in to Xcode on the maintainer's Mac, so xcodebuild signs
# with the App Store Connect key `asc` already uses (~/.asc/config.json), when there is one.
# Read just before a build, so `--list` and a usage error start no Python.
SIGNING_KEY=()
read_signing_key() {
    SIGNING_KEY=()
    [ -f "$HOME/.asc/config.json" ] || return 0
    while IFS= read -r arg; do SIGNING_KEY+=("$arg"); done < <(python3 -c '
import json, os, sys
c = json.load(open(os.path.expanduser("~/.asc/config.json")))
k, i, p = c.get("key_id"), c.get("issuer_id"), c.get("private_key_path")
if k and i and p and os.path.exists(os.path.expanduser(p)):
    print("-authenticationKeyPath", os.path.expanduser(p), "-authenticationKeyID", k,
          "-authenticationKeyIssuerID", i, sep="\n")
')
}

# In App/, whose files ship with the app, only while this script builds: left behind, the note
# would show in the worktree's simulator builds too.
BUILD_NOTE="$ROOT/App/BuildNote.json"
cleanup() {
    rm -f "$BUILD_NOTE"
    # A build that never deploys is removed, so it can't take one of the two places.
    [ -z "${UNDEPLOYED:-}" ] || rm -rf "$UNDEPLOYED"
    # Builds set aside for the deploy go back if the run stops before it succeeds.
    if [ -n "${HELD:-}" ]; then
        for held in "$HELD"/*/; do [ ! -d "$held" ] || mv "$held" "$SITE/site/"; done
        rmdir "$HELD"
    fi
}

STAGING="$ROOT/.build/phone-link"
SITE="$MAIN/.build/phone-link"
mkdir -p "$STAGING"

# Every worktree installs on the same phone, and a build that can't read the phone's store opens
# with no workouts: staged migration refuses a store whose shape matches none of its versions.
# A build from main over another session's newer schema did, 2026-11-02, and so would two
# branches that each add the same version with different models, a branch that changes an
# unshipped version between rounds, or one that adds a version over another branch's. The main
# checkout's .build/phone-schema records what was installed or linked last: its newest version,
# its branch, and every version with a hash of its model. A build that doesn't declare each of
# those versions with the same model is refused, before building, unless PLUSPLUS_OLDER_SCHEMA=1,
# for when that work was dropped. Versions older than the build's oldest are left out: they were
# removed once no phone held them, and the newest, the one the phone's store is in, still has to
# match. A removed version whose models a newer one still borrows stays as an enum that declares no
# version; the record's second line has a hash of each, and one this build declares too must match.
# They have a line of their own because a branch from before it reads only the first, and would
# refuse an entry it doesn't declare. A record with no hashes, written before they were kept, is
# checked by its version alone.
SCHEMA_RECORD="$MAIN/.build/phone-schema"

# Every Schema.Version the store declares, oldest first, each with a hash of its model, as
# "1.0.0=hash,2.0.0=hash". A version borrows its predecessors' models, so a changed one shows in
# theirs, or in `borrowed` once their version is removed.
schema() {
    local version file
    grep -Ho 'Schema\.Version([0-9, ]*)' "$PACKAGE"/Sources/WorkoutStore/*.swift |
        sed -E 's/^(.*):Schema\.Version\(([0-9]+), *([0-9]+), *([0-9]+)\)$/\2.\3.\4	\1/' |
        sort -V | while IFS=$'\t' read -r version file; do
        echo "$version=$(model_hash "$file")"
    done | paste -sd , -
}

# Every enum that only holds models a newer version borrows, as "StoreSchemaV1=hash,...".
borrowed() {
    local file
    for file in "$PACKAGE"/Sources/WorkoutStore/StoreSchemaV*.swift; do
        if grep -q '^enum ' "$file" && ! grep -q 'Schema\.Version(' "$file"; then
            echo "$(basename "$file" .swift)=$(model_hash "$file")"
        fi
    done | paste -sd , -
}

# A hash of a file's top-level `enum`, up to its closing brace, without comments or blank lines,
# so an edit to a comment or to the file's extensions changes nothing.
model_hash() {
    awk '/^enum /{on=1} on && !/^[[:space:]]*(\/\/.*)?$/{print}
        on && /^}/{exit}' "$1" | shasum -a 256 | cut -c1-16
}

# Read before the build, so the record names what was built even if a file changes meanwhile.
read_schema() {
    SCHEMA=$(schema)
    BORROWED=$(borrowed)
    NEWEST=${SCHEMA##*,}
    NEWEST=${NEWEST%%=*}
}

schema_guard() {
    [ -f "$SCHEMA_RECORD" ] && [ "${PLUSPLUS_OLDER_SCHEMA:-}" != 1 ] || return 0
    local theirs branch models held="" model version oldest=${SCHEMA%%=*} missing=""
    {
        IFS=$'\t' read -r theirs branch models
        read -r held || true
    } < "$SCHEMA_RECORD"
    if [ -n "$models" ]; then
        for model in ${models//,/ }; do
            version=${model%%=*}
            if [ "$version" != "$theirs" ] && [ "$version" != "$oldest" ] &&
                [ "$(printf '%s\n%s\n' "$version" "$oldest" | sort -V | head -n 1)" = "$version" ]
            then
                continue
            fi
            [[ ",$SCHEMA," == *",$model,"* ]] || missing=${missing:-${model%%=*}}
        done
    elif [ "$(printf '%s\n%s\n' "$NEWEST" "$theirs" | sort -V | tail -n 1)" != "$NEWEST" ]; then
        missing=$theirs
    fi
    for model in ${held//,/ }; do
        if [[ ",$BORROWED," == *",${model%%=*}="* && ",$BORROWED," != *",$model,"* ]]; then
            missing=${missing:-${model%%=*}}
        fi
    done
    [ -z "$missing" ] && return 0
    echo "refusing: the phone's store has schema $theirs from $branch, and this build lacks" \
        "its $missing or declares another model under that number, so it can't read that store" \
        "and the app would open with no workouts. Merge $branch in (a version of this build's" \
        "own goes after its versions), or, if that work was dropped, run again with" \
        "PLUSPLUS_OLDER_SCHEMA=1." >&2
    exit 65
}

# Every session installs on the one phone, so an install takes off it what another branch put
# there: one session's build went over another's, which went on telling the maintainer to try
# what was gone (2027-01-01). Says whose build this one replaced, unless this build has that
# branch's commits or main has its work (a squash merge: merging the branch into main changes
# nothing, and behind_main says what of main this build lacks); it refuses nothing. Read before
# record_schema writes this build's own record.
replaced() {
    [ -f "$SCHEMA_RECORD" ] || return 0
    local theirs mine merged
    IFS=$'\t' read -r _ theirs _ < "$SCHEMA_RECORD" || true
    mine=$(git -C "$ROOT" branch --show-current)
    [ -n "$theirs" ] && [ "$theirs" != main ] && [ "$theirs" != "$mine" ] || return 0
    theirs=${theirs#commit }
    ! git -C "$ROOT" merge-base --is-ancestor "$theirs" HEAD 2> /dev/null || return 0
    if merged=$(git -C "$ROOT" merge-tree --write-tree origin/main "$theirs" 2> /dev/null) &&
        [ "$merged" = "$(git -C "$ROOT" rev-parse 'origin/main^{tree}')" ]; then
        return 0
    fi
    echo "this build replaced the one from $theirs, and lacks its commits: what only that build" \
        "had is off the phone. Say so with the build, and tell that branch's session"
}

record_schema() {
    local branch
    branch=$(git -C "$ROOT" branch --show-current)
    [ -n "$branch" ] || branch="commit $(git -C "$ROOT" rev-parse --short HEAD)"
    mkdir -p "$(dirname "$SCHEMA_RECORD")"
    printf '%s\t%s\t%s\n%s\n' "$NEWEST" "$branch" "$SCHEMA" "$BORROWED" > "$SCHEMA_RECORD"
}

# A branch cut before a fix merged puts the bug that fix removed back on the phone, where it gets
# reported and diagnosed a second time (a build cut minutes before its fix merged did,
# 2026-11-13). The build's note and the end of the run name what main has that the build lacks;
# it refuses nothing, and with no network it reads the last fetch.
read_missing() {
    MISSING=
    git -C "$ROOT" fetch --quiet origin main 2> /dev/null || true
    # A branch whose own PR was just squashed onto main is behind by that one commit and lacks
    # nothing: its files are main's (the build of #239's branch was called behind, 2026-11-20).
    if git -C "$ROOT" diff --quiet HEAD origin/main 2> /dev/null; then return 0; fi
    MISSING=$(git -C "$ROOT" log --format=%s HEAD..origin/main 2> /dev/null) || true
}

behind_main() {
    [ -n "$MISSING" ] || return 0
    echo "this build lacks what merged to main after its branch was cut; say so with the build," \
        "or merge origin/main and install again:"
    sed 's/^/  /' <<< "$MISSING"
}

# Whether the files are main's, at the commit the branch was cut from.
is_main() {
    local base
    base=$(git -C "$ROOT" merge-base HEAD origin/main 2> /dev/null) || return 1
    [ -z "$(git -C "$ROOT" status --porcelain)" ] && git -C "$ROOT" diff --quiet "$base" HEAD
}

# The Claude Code session running this, as the maintainer knows it: its title, and its claude.ai
# link while Remote Control is on, from the file Claude Code keeps for each running session. That
# file is undocumented, so one that can't be read leaves both empty, and the note names the branch.
# A session a project's thread started has only a made-up name there and is not where the
# maintainer talks, so it has to pass the thread's title and link.
read_session() {
    local found
    [ -z "$SESSION_TITLE" ] && [ -n "${CLAUDE_CODE_SESSION_ID:-}" ] || return 0
    found=$(python3 -c '
import glob, json, os
session = {}
for path in glob.glob(os.path.expanduser("~/.claude/sessions/*.json")):
    try:
        with open(path) as file:
            other = json.load(file)
        if (other["sessionId"] == os.environ["CLAUDE_CODE_SESSION_ID"]
                and other.get("updatedAt", 0) >= session.get("updatedAt", 0)):
            session = other
    except (OSError, ValueError, KeyError, TypeError):
        continue
remote = (session.get("bridgeSessionId") or "").partition("_")[2]
named = session.get("nameSource") != "derived"
print("derived" if session and not named else "",
      f"https://claude.ai/code/session_{remote}" if remote else "",
      session.get("name") or "" if named else "", sep="|")
' 2> /dev/null) || return 0
    if [ "${found%%|*}" = derived ]; then
        echo "this session has no title the maintainer knows, so run again with" \
            "--from \"<title of the thread they asked in>\" <its claude.ai link> before the" \
            "lines" >&2
        exit 64
    fi
    found=${found#*|}
    SESSION_LINK=${found%%|*}
    SESSION_TITLE=${found#*|}
}

# Writes what the build says about itself, from the lines given.
write_build_note() {
    local branch
    branch=$(git -C "$ROOT" branch --show-current)
    python3 - "$BUILD_NOTE" "${branch:-no branch}" "$SESSION_TITLE" "$SESSION_LINK" "$MISSING" \
        "$(date '+%a %b %-d, %-I:%M %p')" "$@" << 'PYTHON'
import json, sys, uuid

path, branch, session, link, missing, built, *lines = sys.argv[1:]
missing = missing.splitlines()
same = "An older main." if missing else "The same as main."
parts = ["\n".join(f"• {line}" for line in lines) or same]
if missing:
    shown = missing[:3] + ([f"{len(missing) - 3} more"] if len(missing) > 3 else [])
    parts.append("Main has, and this build lacks:\n" + "\n".join(f"• {line}" for line in shown))
parts.append(f"{branch}, built {built}")
note = {"id": str(uuid.uuid4()), "title": session or branch, "message": "\n\n".join(parts)}
if link:
    note["session"] = link
with open(path, "w") as file:
    json.dump(note, file)
PYTHON
}

# One line per available iPhone, UDID then name, tab-separated, narrowed to PLUSPLUS_DEVICE
# when it is set; each paired iPhone out of reach goes to stderr with why.
available_iphones() {
    available_devices iPhone "${PLUSPLUS_DEVICE:-}"
}

# The same for a paired Apple Watch, found by its device type, never stored, as the phone is.
available_watches() {
    available_devices appleWatch ""
}

# One line per available device of a devicectl device type, UDID then name, tab-separated,
# narrowed to a name or UDID when one is given; each paired one out of reach goes to stderr
# with why. devicectl also lists simulators and devices it cannot reach. It reads devicectl's
# `properties`, which replaces the deprecated hardwareProperties, connectionProperties, and
# deviceProperties, and fails, rather than falling back to a link, when the devices it lists
# lack the fields it reads: a silent fallback once hid a broken filter for nine installs. Names
# are compared with typographic apostrophes and spaces made plain, so a typed name matches.
available_devices() {
    xcrun devicectl list devices --quiet --json-output - | python3 -c '
import json, sys

def plain(text):
    return text.replace("\u2019", "\x27").replace("\u00a0", " ").casefold()

kind, wanted = sys.argv[1], plain(sys.argv[2])
devices = json.load(sys.stdin)["result"]["devices"]
if devices and not any(d.get("properties", {}).get("hardware", {}).get("deviceType")
                       for d in devices):
    sys.exit("devicectl lists devices without properties.hardware.deviceType; its JSON has "
             "changed, so update the filter in scripts/device.sh (xcrun devicectl list devices "
             "--json-output - shows the fields)")
for device in devices:
    properties = device.get("properties", {})
    hardware = properties.get("hardware", {})
    connection = properties.get("connection", {})
    name = properties.get("state", {}).get("name", "")
    if (
        hardware.get("reality") == "simulated"
        or hardware.get("deviceType") != kind
        or connection.get("pairingState") != "paired"
        or wanted not in ("", plain(hardware.get("udid", "")), plain(name))
    ):
        continue
    # A phone in reach is on a cable or the local network; one away from the Mac has no
    # transport and its state reads "unavailable". The tunnel opens on demand, so
    # "disconnected" still means reachable. A Watch is reached through its phone, so only its
    # state says whether it is: "unavailable" while asleep, on its charger, or away.
    transport, state = connection.get("transportType"), connection.get("state")
    in_reach = state != "unavailable" and (
        kind != "iPhone" or transport in ("wired", "localNetwork"))
    if in_reach:
        print(hardware["udid"], name, sep="\t")
    else:
        print(f"{name}: out of reach (transport {transport}, state {state})", file=sys.stderr)
' "$1" "$2"
}

# Installs the Watch app from inside the phone app's build on the paired Watch in reach. A
# Watch asleep, on its charger, or away is no failure: the line printed says to wake it and
# run again, and the phone's Watch app installs it by itself once the two are together.
install_watch() {
    local watch_app watches udid name
    watch_app=$(find "$1/Watch" -maxdepth 1 -name '*.app' -print -quit 2> /dev/null)
    [ -n "$watch_app" ] || return 0
    watches=$(available_watches 2> /dev/null) || true
    if [ -z "$watches" ]; then
        echo "no Apple Watch in reach, so the Watch app is not installed: wake and unlock the" \
            "Watch, keep it near the phone, and run scripts/device.sh again"
        return 0
    fi
    IFS=$'\t' read -r udid name <<< "$(head -n 1 <<< "$watches")"
    if xcrun devicectl device install app --quiet --device "$udid" "$watch_app"; then
        echo "installed the Watch app on $name"
    else
        echo "could not install the Watch app on $name (devicectl says why above): wake and" \
            "unlock it, and run scripts/device.sh again"
    fi
}

# Backs up or compares the store on the phone being installed on.
#
#   phone_data back-up <folder>
#   phone_data compare <backup> <version>
phone_data() {
    local command=$1
    shift
    python3 -I "$ROOT/scripts/phone-data.py" "$command" "$UDID" "$BUNDLE_ID" "$@"
}

# Prints a link setting from the environment, else from the last line setting it in a
# Config/Local.xcconfig, or fails naming what to set.
link_setting() {
    if [ -n "${!1:-}" ]; then
        echo "${!1}"
        return
    fi
    local file value
    for file in "$ROOT/Config/Local.xcconfig" "$MAIN/Config/Local.xcconfig"; do
        value=$(sed -n "s/^[[:space:]]*$1[[:space:]]*=[[:space:]]*\([^[:space:]]*\).*/\1/p" \
            "$file" 2> /dev/null | tail -n 1)
        if [ -n "$value" ]; then
            echo "$value"
            return
        fi
    done
    echo "no $1 for the install link: set it in the environment or Config/Local.xcconfig," \
        "as the top of scripts/device.sh says" >&2
    return 78
}

# Archives and exports a development-signed .ipa, stages it with its manifest and page under a
# fresh random path, deploys the latest two staged builds, and prints the page's URL once the
# manifest is served.
install_link() {
    local worker host
    worker=$(link_setting PLUSPLUS_BUILDS_WORKER)
    host=$(link_setting PLUSPLUS_BUILDS_HOST)
    if ! command -v wrangler > /dev/null; then
        echo "wrangler is not installed; the install link deploys with it" >&2
        return 69
    fi

    local archive="$STAGING/$SCHEME.xcarchive" exported="$STAGING/export"
    DESTINATION="generic/platform=iOS"
    read_signing_key
    run_xcodebuild device-archive archive -configuration Debug -archivePath "$archive" \
        -allowProvisioningUpdates ${SIGNING_KEY[@]+"${SIGNING_KEY[@]}"}

    cat > "$STAGING/ExportOptions.plist" << 'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>method</key><string>debugging</string></dict></plist>
PLIST
    rm -rf "$exported"
    xcodebuild -exportArchive -archivePath "$archive" -exportPath "$exported" \
        -exportOptionsPlist "$STAGING/ExportOptions.plist" -allowProvisioningUpdates 2>&1 |
        beautify

    local token build note=""
    token=$(openssl rand -hex 16)
    build="$SITE/site/$token"
    mkdir -p "$build"
    UNDEPLOYED="$build"
    mv "$exported/$SCHEME.ipa" "$build/"
    if [ -n "$(git -C "$ROOT" status --porcelain)" ]; then
        note="Includes uncommitted changes."
    fi
    python3 - "$archive/Products/Applications/$SCHEME.app/Info.plist" "https://$host/$token" \
        "$build" "$SCHEME.ipa" "$(git -C "$ROOT" log -1 --format=%s)" \
        "$(date '+%a %b %-d, %-I:%M %p')" "$note" << 'PYTHON'
import html, plistlib, sys

info_path, base, build, ipa, subject, built, note = sys.argv[1:]
with open(info_path, "rb") as file:
    info = plistlib.load(file)
name = info.get("CFBundleDisplayName") or info["CFBundleName"]

with open(f"{build}/manifest.plist", "wb") as file:
    plistlib.dump({"items": [{
        "assets": [{"kind": "software-package", "url": f"{base}/{ipa}"}],
        "metadata": {
            "bundle-identifier": info["CFBundleIdentifier"],
            "bundle-version": info["CFBundleShortVersionString"],
            "kind": "software",
            "title": name,
        },
    }]}, file)

lines = [subject, f"Built {built}"] + ([note] if note else [])
paragraphs = "\n".join(f"<p>{html.escape(line)}</p>" for line in lines)
install = html.escape(f"itms-services://?action=download-manifest&url={base}/manifest.plist")
with open(f"{build}/index.html", "w") as file:
    file.write(f"""<!doctype html>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="robots" content="noindex">
<title>{html.escape(name)}</title>
<style>
body {{ font: 17px -apple-system, system-ui; background: #1f1e1c; color: #f0ede6;
  margin: 0; padding: 48px 24px; }}
p {{ color: #9b978e; }}
a {{ display: block; margin-top: 32px; padding: 16px; border-radius: 11px; background: #f0ede6;
  color: #161616; font-weight: 600; text-align: center; text-decoration: none; }}
</style>
<h1>{html.escape(name)}</h1>
{paragraphs}
<a href="{install}">Install</a>
""")
PYTHON

    # Keep the newest two builds; the deploy replaces every asset, so the rest stop being served.
    # The older ones are set aside, not deleted, until the deploy succeeds, so a failed deploy
    # leaves the staged builds as they were.
    local old
    HELD=$(mktemp -d "$SITE/held.XXXXXX")
    ls -dt "$SITE"/site/*/ | tail -n +3 | while IFS= read -r old; do mv "$old" "$HELD/"; done

    # Static assets get no content type for extensions the Worker doesn't know; these are the
    # ones Apple's over-the-air install expects.
    cat > "$SITE/site/_headers" << 'HEADERS'
/:build/manifest.plist
  Content-Type: text/xml
/:build/*.ipa
  Content-Type: application/octet-stream
HEADERS

    # Assets only: no script, no root page, a 404 for any path that isn't a file, and no
    # per-version preview URLs that would keep serving old builds.
    cat > "$SITE/wrangler.jsonc" << JSON
{
  "name": "$worker",
  "compatibility_date": "2026-10-01",
  "assets": { "directory": "./site", "not_found_handling": "none" },
  "workers_dev": true,
  "preview_urls": false
}
JSON
    if ! (cd "$SITE" && wrangler deploy > "$SITE/deploy.log" 2>&1); then
        cat "$SITE/deploy.log" >&2
        echo "wrangler deploy failed" >&2
        return 1
    fi
    UNDEPLOYED=""
    rm -rf "$HELD"
    HELD=""
    record_schema

    # New assets can take about a minute to reach every edge.
    local manifest="https://$host/$token/manifest.plist" deadline=$((SECONDS + 120))
    until curl --silent --fail --output /dev/null "$manifest"; do
        if [ "$SECONDS" -ge "$deadline" ]; then
            echo "deployed, but not yet served after two minutes; it may still come up at" \
                "https://$host/$token/" >&2
            return 1
        fi
        sleep 5
    done
    echo "install link: https://$host/$token/"
    behind_main
}

SESSION_TITLE= SESSION_LINK=
if [ "${1:-}" = --from ] && [ "$#" -ge 3 ] && [[ "$3" == https://claude.ai/* ]]; then
    SESSION_TITLE=$2 SESSION_LINK=$3
    shift 3
fi
case "${1:-}" in
    "" | [!-]*) ;;
    --list)
        available_iphones
        exit
        ;;
    --schema)
        { schema && borrowed; } | tr , '\n'
        exit
        ;;
    *)
        echo "usage: scripts/device.sh [--list | --schema | [--from \"<title>\" <link>]" \
            "\"<line>\"...]; it makes an install link itself when no iPhone is in reach" >&2
        exit 64
        ;;
esac

if [ -z "${1:-}" ]; then
    set --
    if ! is_main; then
        echo "say what this build is: scripts/device.sh \"<how it differs from main>\"" \
            "\"<what to try>\". The app shows each line to the maintainer when it opens, so write" \
            "plain words about the app" >&2
        exit 64
    fi
fi
read_session
read_schema
schema_guard
read_missing
trap cleanup EXIT
write_build_note "$@"
IPHONES=$(available_iphones)
COUNT=$(grep -c . <<< "$IPHONES" || true)

if [ "$COUNT" -eq 0 ]; then
    echo "no iPhone available${PLUSPLUS_DEVICE:+ matching PLUSPLUS_DEVICE=$PLUSPLUS_DEVICE}," \
        "so making an install link"
    install_link
    exit
fi
if [ "$COUNT" -gt 1 ]; then
    echo "more than one iPhone available; choose one with PLUSPLUS_DEVICE=\"<name or UDID>\":" >&2
    cut -f2 <<< "$IPHONES" | sed 's/^/  /' >&2
    exit 64
fi
IFS=$'\t' read -r UDID NAME <<< "$IPHONES"

DESTINATION="generic/platform=iOS"
read_signing_key
run_xcodebuild device build -configuration Debug \
    -allowProvisioningUpdates -allowProvisioningDeviceRegistration \
    ${SIGNING_KEY[@]+"${SIGNING_KEY[@]}"}

# Held from the backup to the comparison, and dropped by the kernel if this run dies.
mkdir -p "$MAIN/.build"
exec 9> "$MAIN/.build/phone-install.lock"
if ! python3 -c 'import fcntl; fcntl.flock(9, fcntl.LOCK_EX | fcntl.LOCK_NB)' 2> /dev/null; then
    echo "not installed: another install onto the phone is running; run again once it is done" >&2
    exit 75
fi

APP="$DERIVED_DATA/Build/Products/Debug-iphoneos/$SCHEME.app"
BUNDLE_ID=$(app_bundle_id "$APP")
if ! BACKUP=$(phone_data back-up "$(dirname "$MAIN")/phone-backups"); then
    echo "not installed: the app on $NAME is as it was, for the reason above" >&2
    exit 65
fi
[ -z "$BACKUP" ] || echo "backed up the phone's data to $BACKUP"
if ! xcrun devicectl device install app --quiet --device "$UDID" "$APP"; then
    echo "built, but could not install on $NAME (devicectl says why above; tell the maintainer" \
        "that, not a guess at its cause), so making an install link"
    # Nothing is installing now, and the archive can leave a process running that would hold it.
    exec 9>&-
    install_link
    echo "NOT INSTALLED on $NAME: there is only the link above" >&2
    exit 1
fi
replaced
record_schema
install_watch "$APP"
# A locked phone takes the install but refuses the launch. The build is on the phone either way.
if ! xcrun devicectl device process launch --quiet --terminate-existing --device "$UDID" \
    "$BUNDLE_ID"; then
    echo "installed on $NAME, but not launched (devicectl says why above; usually it is locked):" \
        "open PlusPlus there"
    behind_main
    # The build opens the phone's data on its first launch, so there is nothing to compare yet.
    [ -z "$BACKUP" ] || echo "the phone's data is NOT CHECKED: once PlusPlus has been opened, run" \
        "python3 -I scripts/phone-data.py compare \"$UDID\" $BUNDLE_ID \"$BACKUP\" $NEWEST"
    exit 0
fi
echo "launched on $NAME"
behind_main
if [ -n "$BACKUP" ] && ! phone_data compare "$BACKUP" "$NEWEST"; then
    echo "installed on $NAME, but its data is not as it was, or could not be checked, for the" \
        "reason above: look before anything else is installed" >&2
    exit 1
fi
