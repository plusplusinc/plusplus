#!/bin/bash
# The private project board, where briefs live. See the /brief skill.
#
#   scripts/board.sh list                              # every item, in board order: id, status, feature, title
#   scripts/board.sh find <word>...                    # the items whose title or body holds every word: titles first, then bodies with the first lines that do
#   scripts/board.sh show <item-id>...                 # title, status, link, and body of each, in one request
#   scripts/board.sh readme                            # the board's README: the design per feature
#   scripts/board.sh readme <feature>                  # one feature's section, "## Feature: <feature>"
#   scripts/board.sh readme <<'README'                 # replace the README with stdin
#   scripts/board.sh add [--new] <title> <<'CARD'      # a draft item in Definitely; prints its id
#   scripts/board.sh body <item-id> <<'CARD'           # replace a draft item's body
#   scripts/board.sh title <item-id> <title>           # rename a draft item
#   scripts/board.sh state <item-id> [--take] <<'STATE'  # replace or append its ## State section
#   scripts/board.sh status <item-id> Maybe|Definitely|"In Progress"|Done
#   scripts/board.sh settle [--dry-run]               # move out of In Progress each card whose work ended; prints each
#   scripts/board.sh move <item-id> top|<after-item-id>  # place it in the queue /onward works through
#   scripts/board.sh feature <item-id> <name>|-        # group it under a feature's design; - for a standalone task
#   scripts/board.sh publish <item-id>                # convert the draft to a repo issue, in place
#
# `add`, `body`, and `state` read from stdin, usually a quoted heredoc (quoted, so backticks stay
# text), so no draft file exists to drift from the card or go missing. `add` with no body makes
# an empty-bodied card, and refuses a title that shares most of its words with an open card's,
# naming that card, until `--new` says it is a different thing (one more request). `body` and
# `state` refuse empty input rather than blank the card. `state`
# takes the section's content without its heading and replaces everything from `## State` to
# the end of the body, State being the last section, or appends the section when there is none.
# `body` refuses a body that is only a State section, which would drop the rest of the card, and
# a body with no State section keeps the card's, saying so: `state` is what replaces it.
# `state` refuses to replace the State of an In Progress card that names one session
# (`session_...`) with a State that names another: two sessions would lead one card. `--take`
# says the first session has ended and this one takes the card over. `status` to In Progress
# prints one line pointing the session at /onward, for one that took the card without it.
# `settle` moves a card out of In Progress once nobody is working on it. To Done when a PR whose
# Card line says it `finishes` the card merged after the card was taken; a merged PR that says
# `part of`, or neither, finishes nothing, since many cards take several PRs. Back to Definitely,
# its State kept, when nobody has touched the card or committed to a branch it names in two days.
# A card an open PR names stays. scripts/tidy.sh runs it as every session starts, and the night
# before it picks a card, because a session that ends, or arms a PR and leaves, moves nothing.
# `readme` with no feature writes the README when stdin has text and reads it otherwise; with a
# feature it only reads, printing that section to the next `## ` heading (the whole README runs
# to hundreds of lines), and fails with the features' names when none matches. GitHub's item list
# lags its writes: an item `add` just made, or a place `move` just set, can take minutes to
# show in `list`, while `show <item-id>` reads the item at once. Neither is lost, and `move`
# says where it placed the card; check the order again later rather than looking for a fault.
#
# Draft items keep the board private while the repo is public; `publish` converts one to an
# issue when the /brief skill says so, keeping its place and status on the board. Trim the
# body first: the issue is public. The Status field's option ids are looked up each run
# rather than committed, so the board can be reshaped without a code change. The board's own
# order (what dragging a card changes) is the queue: /onward takes the In Progress card, else
# the topmost Definitely card, feature or not. Maybe is parked; nothing picks it up.
#
# Each command makes one or two GraphQL requests (while the board holds at most 100 items)
# against the hourly quota every session on the account shares; "Quotas" in
# docs/agent-tooling.md has what each costs. When the quota is spent, a command says when it
# resets and exits rather than retrying. `gh` needs the `project` scope:
# `gh auth refresh -s project`.
set -euo pipefail

OWNER="plusplusinc"
REPO="plusplus"
NUMBER=2
IDLE_HOURS=48  # an In Progress card nobody has touched for this long goes back to the queue

# One GraphQL request; prints the response's JSON. Every call goes through here, so a spent
# quota stops the script with its reset time wherever it happens. With --missing-ok, ids that
# resolve to nothing come back as nulls for the caller to report, rather than as an error.
# Its exit ends the script when called directly; inside $(...) it ends only the subshell, so
# those callers add `|| exit`.
gql() {
    local missing_ok=false response status=0 err stderr body errors headers after remaining reset
    if [ "$1" = --missing-ok ]; then
        missing_ok=true
        shift
    fi
    err=$(mktemp)
    response=$(gh api graphql --include "$@" 2> "$err") || status=$?
    stderr=$(cat "$err")
    rm -f "$err"
    body=$(sed $'1,/^\r*$/d' <<< "$response")
    if [ "$status" -eq 0 ]; then
        echo "$body"
        return
    fi
    # The messages in the response, else what gh said, as when the request never reached GitHub.
    errors=$(jq -r '.errors[]?.message, .message? // empty' <<< "$body" 2> /dev/null || true)
    [ -n "$errors" ] || errors=$stderr
    if grep -qi 'rate limit' <<< "$errors"; then
        headers=$(sed $'/^\r*$/q' <<< "$response")
        # GitHub's order: wait Retry-After when given; when nothing remains, wait for the hourly
        # reset; otherwise it is a secondary limit, on requests made too close together, and a
        # minute is enough.
        after=$(grep -i '^retry-after:' <<< "$headers" | tr -dc 0-9 || true)
        remaining=$(grep -i '^x-ratelimit-remaining:' <<< "$headers" | tr -dc 0-9 || true)
        reset=$(grep -i '^x-ratelimit-reset:' <<< "$headers" | tr -dc 0-9 || true)
        if [ -z "$after" ] && [ "${remaining:-0}" != 0 ] || grep -qi 'secondary rate limit' <<< "$errors"; then
            after=${after:-60}
        fi
        if [ -n "$after" ]; then
            echo "GitHub is limiting requests made close together: wait $after seconds before the" \
                "next one, rather than retrying at once." >&2
        elif [ -n "$reset" ]; then
            reset=$(date -r "$reset" '+%H:%M %Z' 2> /dev/null || date -d "@$reset" '+%H:%M %Z')
            echo "GitHub's API quota is spent until $reset. Every session on this account shares it:" \
                "wait for the reset rather than retrying, which spends whatever comes back." >&2
        else
            echo "GitHub's API quota is spent. Every session on this account shares it: check when" \
                "it resets with gh api graphql -f query='{rateLimit{resetAt}}' and wait, not retry." >&2
        fi
        exit 1
    fi
    if $missing_ok && jq -e '.data and all(.errors[]; .type == "NOT_FOUND")' <<< "$body" > /dev/null 2>&1; then
        echo "$body"
        return
    fi
    echo "${errors:-gh api graphql failed}" >&2
    exit 1
}

# The fields `list` and `show` read from an item, so the two cannot drift: id, status, feature,
# the project it is on, and content (title, the body when $bodies is true, and the draft
# issue's own id).
ITEM='
    fragment Item on ProjectV2Item {
        id
        fullDatabaseId
        project { number owner { ... on Organization { login } } }
        status: fieldValueByName(name: "Status") { ... on ProjectV2ItemFieldSingleSelectValue { name } }
        feature: fieldValueByName(name: "Feature") { ... on ProjectV2ItemFieldSingleSelectValue { name } }
        content {
            ... on DraftIssue { id title body @include(if: $bodies) }
            ... on Issue { title body @include(if: $bodies) }
            ... on PullRequest { title body @include(if: $bodies) }
        }
    }'

# One line of `list` for the item jq is on: id, status, feature, title.
LINE='"\(.id)  \(.status.name // "-")\t\(.feature.name // "-")\t\(.content.title // "")"'

# Every item on the board in board order, one JSON object a line, with its body when $1 is
# true: one request per 100 items.
pages() {
    local cursor=null page items
    while :; do
        page=$(gql -f query='
            query($owner: String!, $number: Int!, $cursor: String, $bodies: Boolean!) {
                organization(login: $owner) {
                    projectV2(number: $number) {
                        items(first: 100, after: $cursor) {
                            pageInfo { hasNextPage endCursor }
                            nodes { ...Item }
                        }
                    }
                }
            }'"$ITEM" -f owner="$OWNER" -F number="$NUMBER" -F bodies="$1" -F cursor="$cursor") || exit
        items=$(jq '.data.organization.projectV2.items' <<< "$page")
        jq -c '.nodes[]' <<< "$items"
        cursor=$(jq -r '.pageInfo | select(.hasNextPage) | .endCursor' <<< "$items")
        [ -n "$cursor" ] || break
    done
}

# The project's id. Looked up each run rather than committed, like the fields' option ids.
project_id() {
    local response
    response=$(gql -f query='
        query($owner: String!, $number: Int!) { organization(login: $owner) { projectV2(number: $number) { id } } }' \
        -f owner="$OWNER" -F number="$NUMBER") || exit
    jq -r '.data.organization.projectV2.id' <<< "$response"
}

# The body on stdin, from a heredoc, a pipe, or a file. A terminal, or the socket an agent's
# shell holds open, gives nothing rather than waiting for input that never ends.
stdin_body() {
    if [ -p /dev/stdin ] || [ -f /dev/stdin ]; then cat; fi
}

usage() {
    sed -n '2,/^[^#]/{/^#/p;}' "$0" | sed 's/^# \{0,1\}//' >&2
    exit 64
}

no_item() {
    echo "no item $1 on this board; list prints each item's id (PVTI_...)" >&2
    exit 1
}

# The items with these ids, as a JSON array in the same order, each with its body. One request
# for up to 100 ids, GitHub's limit for nodes(ids:), so reading every card costs what reading
# one does.
cards() {
    local ids=("$@") args=() id response missing
    for id in "$@"; do
        args+=(-f "ids[]=$id")
    done
    response=$(gql --missing-ok -f query='
        query($ids: [ID!]!, $bodies: Boolean!) { nodes(ids: $ids) { ...Item } }'"$ITEM" \
        -F bodies=true "${args[@]}") || exit
    # An id that names nothing comes back null, one that names something else, empty, and an
    # item on another board, with that board's owner and number.
    missing=$(jq --arg owner "$OWNER" --argjson number "$NUMBER" '.data.nodes
        | map(.id == null or .project.owner.login != $owner or .project.number != $number)
        | index(true) // empty' <<< "$response")
    [ -z "$missing" ] || no_item "${ids[missing]}"
    jq '.data.nodes' <<< "$response"
}

# Sets $card to the item's JSON and $draft to its draft issue's own id (DI_...), which
# updateProjectV2DraftIssue takes in place of the item id (PVTI_...) every subcommand takes.
# Called directly, not inside $(...), so its exit ends the script.
draft_card() {
    card=$(cards "$1") || exit
    draft=$(jq -r '.[0].content.id // empty' <<< "$card")
    if [ -z "$draft" ]; then
        echo "$1 is not a draft; edit its issue with gh issue edit" >&2
        exit 1
    fi
}

edit_draft() {
    gql -f query='
        mutation($draft: ID!, $title: String, $body: String) {
            updateProjectV2DraftIssue(input: {draftIssueId: $draft, title: $title, body: $body}) {
                clientMutationId
            }
        }' -f draft="$1" "${@:2}" > /dev/null
}

# Sets a single-select field (Status, Feature) to the option named, or clears it for "-". The
# field and its option ids are looked up each run, so a reshaped board needs no code change.
set_field() {
    local item=$1 name=$2 value=$3 response field ids option
    response=$(gql -f query='
        query($owner: String!, $number: Int!, $name: String!) {
            organization(login: $owner) {
                projectV2(number: $number) {
                    id
                    field(name: $name) { ... on ProjectV2SingleSelectField { id options { id name } } }
                }
            }
        }' -f owner="$OWNER" -F number="$NUMBER" -f name="$name") || exit
    field=$(jq '.data.organization.projectV2.field | select(.id != null)' <<< "$response")
    if [ -z "$field" ]; then
        echo "no single-select field named '$name' on the board" >&2
        exit 1
    fi
    ids=(-f project="$(jq -r '.data.organization.projectV2.id' <<< "$response")" -f item="$item"
        -f field="$(jq -r .id <<< "$field")")
    if [ "$value" = - ]; then
        gql -f query='
            mutation($project: ID!, $item: ID!, $field: ID!) {
                clearProjectV2ItemFieldValue(input: {projectId: $project, itemId: $item, fieldId: $field}) {
                    clientMutationId
                }
            }' "${ids[@]}" > /dev/null
        return
    fi
    option=$(jq -r --arg name "$value" '.options[] | select(.name == $name) | .id' <<< "$field")
    if [ -z "$option" ]; then
        echo "no $name option named '$value'; options: $(jq -r '[.options[].name] | join(", ")' <<< "$field")" >&2
        exit 1
    fi
    gql -f query='
        mutation($project: ID!, $item: ID!, $field: ID!, $option: String!) {
            updateProjectV2ItemFieldValue(input: {projectId: $project, itemId: $item, fieldId: $field,
                                                  value: {singleSelectOptionId: $option}}) {
                clientMutationId
            }
        }' "${ids[@]}" -f option="$option" > /dev/null
}

command="${1:-}"
shift || true
case "$command" in
    list)
        [ $# -eq 0 ] || usage
        pages false | jq -r "$LINE"
        ;;
    find)
        [ $# -ge 1 ] || usage
        # A decision often sits in the body of a card whose title names something else, which
        # `list` and a grep of it cannot find. The items whose title holds every word come first,
        # one line each: they are the likeliest to be a card on the same thing, and a read cut
        # short (`| head`) once hid one behind other cards' body lines, so a second card was
        # written for it. Then the rest with their lines; in each group, Done items last.
        words=$(jq -cn '$ARGS.positional | map(ascii_downcase)' --args "$@")
        found=$(pages true | jq -rs --argjson words "$words" '
            def holds($word): ascii_downcase | contains($word);
            map((.content.title // "") as $title | (.content.body // "") as $body
                | select(all($words[]; . as $word | ($title + "\n" + $body) | holds($word)))
                | {item: ., body: $body, titled: all($words[]; . as $word | $title | holds($word))})
            | sort_by((if .titled then 0 else 2 end) + (if .item.status.name == "Done" then 1 else 0 end))[]
            | .body as $body | .titled as $titled | .item
            | ('"$LINE"'),
              (select($titled | not)
                  | [$body | split("\n")[] | select(. as $line | any($words[]; . as $word | $line | holds($word)))]
                  | (.[0:3][] | "    " + (gsub("^\\s+|\\s+$"; "") | .[0:200])),
                    (select(length > 3) | "    (\(length - 3) more lines: show the item)"))')
        if [ -z "$found" ]; then
            echo "no item's title or body holds every one of: $*. Try fewer words, or another word for the same thing."
        else
            echo "$found"
        fi
        ;;
    show)
        [ $# -ge 1 ] || usage
        found=$(cards "$@") || exit
        # One card prints bare; several each get a header line naming the id.
        jq -r '(length > 1) as $many
            | [.[] | (if $many then "==> \(.id) <==\n" else "" end)
                + "\(.content.title // "")\n[\(.status.name // "-")] https://github.com/orgs/\(.project.owner.login)/projects/\(.project.number)?pane=issue&itemId=\(.fullDatabaseId)\n\n\(.content.body // "")"] | join("\n\n")' <<< "$found"
        ;;
    readme)
        [ $# -le 1 ] || usage
        if [ $# -eq 0 ]; then
            readme=$(stdin_body)
            if [[ $readme =~ [^[:space:]] ]]; then
                project=$(project_id) || exit
                gql -f query='
                    mutation($project: ID!, $readme: String!) {
                        updateProjectV2(input: {projectId: $project, readme: $readme}) { clientMutationId }
                    }' -f project="$project" -f readme="$readme" > /dev/null
                exit
            fi
        fi
        response=$(gql -f query='
            query($owner: String!, $number: Int!) {
                organization(login: $owner) { projectV2(number: $number) { readme } }
            }' -f owner="$OWNER" -F number="$NUMBER") || exit
        readme=$(jq -r '.data.organization.projectV2.readme // ""' <<< "$response")
        if [ $# -eq 0 ]; then
            printf '%s\n' "$readme"
            exit
        fi
        # A README saved from GitHub's web editor ends its lines with \r\n.
        readme=$(tr -d '\r' <<< "$readme")
        section=$(awk -v heading="## Feature: $1" '
            /^## / { line = $0; sub(/[ \t]+$/, "", line); sub(/^## Feature:[ \t]+/, "## Feature: ", line); inside = (line == heading) }
            inside' <<< "$readme")
        if [ -z "$section" ]; then
            names=$(sed -n 's/^## Feature: *//p' <<< "$readme" | sed 's/[[:space:]]*$//' | paste -sd '|' - | sed 's/|/, /g')
            echo "no feature named '$1' in the board's README; its features: ${names:-none}" >&2
            exit 1
        fi
        printf '%s\n' "$section"
        ;;
    add)
        new=false
        if [ "${1:-}" = --new ]; then
            new=true
            shift
        fi
        [ $# -eq 1 ] || usage
        body=$(stdin_body)
        # A second card has been written for a thing the board already held, after a `find` whose
        # words the first card happened not to use. So the write itself looks: an open card
        # whose title shares four or more words of four letters or more with the new one, and
        # at least three in five of the shorter title's, stops the add until --new says the
        # two are different things.
        if ! $new; then
            like=$(pages false | jq -rs --arg title "$1" '
                def words: ascii_downcase | [scan("[a-z0-9]{4,}")] | unique
                    - ["from", "keep", "make", "more", "than", "that", "this", "when", "with", "your"];
                ($title | words) as $new
                | .[] | select(.status.name != "Done")
                | ((.content.title // "") | words) as $old
                | ($new - ($new - $old) | length) as $shared
                | select($shared >= 4 and $shared * 5 >= ([$new, $old] | map(length) | min) * 3)
                | '"$LINE") || exit
            if [ -n "$like" ]; then
                {
                    echo "not added: an open card's title shares most of this one's words:"
                    echo "$like"
                    echo "If it is the same thing, add to that card (show, then body or state). If this is a different thing: scripts/board.sh add --new <title>"
                } >&2
                exit 1
            fi
        fi
        project=$(project_id) || exit
        response=$(gql -f query='
            mutation($project: ID!, $title: String!, $body: String) {
                addProjectV2DraftIssue(input: {projectId: $project, title: $title, body: $body}) {
                    projectItem { id }
                }
            }' -f project="$project" -f title="$1" -f body="$body") || exit
        jq -r '.data.addProjectV2DraftIssue.projectItem.id' <<< "$response"
        ;;
    body)
        [ $# -eq 1 ] || usage
        body=$(stdin_body)
        if [[ ! $body =~ [^[:space:]] ]]; then
            echo "no body on stdin; $1 left unchanged" >&2
            exit 1
        fi
        if [[ $(grep -m 1 '[^[:space:]]' <<< "$body") =~ ^##\ State[[:space:]]*$ ]]; then
            echo "that body is only a State section, and would replace the whole card with it;" \
                "$1 left unchanged. state <item-id> replaces the State and keeps the rest." >&2
            exit 1
        fi
        draft_card "$1"
        # A body is often the card as `show` prints it with its State cut off, to change a line
        # above it. Written as it stands, that would drop the State with the session it names.
        if ! grep -qE '^## State[[:space:]]*$' <<< "$body"; then
            kept=$(jq -r '.[0].content.body // ""
                | (capture("(\\A|\r?\n)(?<state>## State[ \t\r]*(\n[\\s\\S]*)?)\\z").state) // ""' <<< "$card")
            if [[ $kept =~ [^[:space:]] ]]; then
                body="$body"$'\n\n'"$kept"
                echo "kept $1's State, which this body leaves out; state <item-id> replaces it" >&2
            fi
        fi
        edit_draft "$draft" -f body="$body"
        ;;
    title)
        [ $# -eq 2 ] || usage
        draft_card "$1"
        edit_draft "$draft" -f title="$2"
        ;;
    state)
        take=false
        if [ "${2:-}" = --take ]; then
            take=true
            set -- "$1"
        fi
        [ $# -eq 1 ] || usage
        state=$(stdin_body)
        if [[ ! $state =~ [^[:space:]] ]]; then
            echo "no State on stdin; $1 left unchanged" >&2
            exit 1
        fi
        draft_card "$1"
        # The sessions the card's State names, and the ones the new State does. A card in
        # progress whose State names none of the new ones is another session's.
        leading=$(jq -r '.[0] | select(.status.name == "In Progress") | .content.body // ""
            | (capture("(\\A|\r?\n)## State[ \t\r]*(?<state>\n[\\s\\S]*)\\z").state) // ""' <<< "$card" \
            | grep -oE 'session_[A-Za-z0-9]+' | sort -u || true)
        writing=$(grep -oE 'session_[A-Za-z0-9]+' <<< "$state" | sort -u || true)
        if ! $take && [ -n "$leading" ] && [ -n "$writing" ] && [ -z "$(comm -12 <(echo "$leading") <(echo "$writing"))" ]; then
            echo "$1 is In Progress and its State names $(paste -sd ' ' - <<< "$leading" | sed 's/ /, /g')" \
                "as leading it; this State names $(paste -sd ' ' - <<< "$writing" | sed 's/ /, /g')." \
                "$1 left unchanged. Read it (show $1): a card whose session is still active is left" \
                "to it (/onward, Start). When that session has ended, take the card over with" \
                "state $1 --take." >&2
            exit 1
        fi
        # The body above its State heading: the whole body when there is none. A body saved from
        # GitHub's web editor ends its lines with \r\n.
        above=$(jq -r '.[0].content.body // "" | sub("(\\A|\r?\n)## State[ \t\r]*(\n[\\s\\S]*)?\\z"; "")' <<< "$card")
        body="## State"$'\n'"$state"
        [ -z "$above" ] || body="$above"$'\n\n'"$body"
        edit_draft "$draft" -f body="$body"
        ;;
    status)
        [ $# -eq 2 ] || usage
        [ "$2" != - ] || usage
        set_field "$1" Status "$2"
        # A session that takes a card without /onward has skipped what the skill holds.
        [ "$2" != "In Progress" ] || echo "In Progress. Lead it as /onward says (load the skill if" \
            "this session hasn't): agents build in this session's own worktree, and each run gets" \
            "its line on the PR with scripts/agent-record.py. A card only decided on, with nobody" \
            "building it yet, belongs in Definitely."
        ;;
    settle)
        dry_run=false
        if [ "${1:-}" = --dry-run ]; then
            dry_run=true
            shift
        fi
        [ $# -eq 0 ] || usage
        response=$(gql -f query='
            query($owner: String!, $number: Int!) {
                organization(login: $owner) {
                    projectV2(number: $number) {
                        items(first: 100, query: "status:\"In Progress\"") {
                            nodes {
                                id fullDatabaseId updatedAt
                                status: fieldValueByName(name: "Status") { ... on ProjectV2ItemFieldSingleSelectValue { name updatedAt } }
                                content {
                                    ... on DraftIssue { title body updatedAt }
                                    ... on Issue { title body updatedAt number }
                                }
                            }
                        }
                    }
                }
            }' -f owner="$OWNER" -F number="$NUMBER") || exit
        # The board's search can lag a card just moved, so the status is read again here.
        cards=$(jq '[.data.organization.projectV2.items.nodes[] | select(.status.name == "In Progress")]' <<< "$response")
        [ "$cards" != "[]" ] || exit 0
        # Every open PR, and each closed one updated since the longest-standing card was taken: a
        # PR that merged before a card was taken doesn't finish it.
        since=$(jq -r 'map(.status.updatedAt) | min' <<< "$cards")
        prs=
        for state in open closed; do
            page=1
            while :; do
                batch=$(gh api "repos/$OWNER/$REPO/pulls?state=$state&sort=updated&direction=desc&per_page=100&page=$page" \
                    --jq 'map({number, state, merged_at, updated_at, body})')
                prs+=$batch
                more=$(jq --arg state "$state" --arg since "$since" \
                    'length == 100 and ($state == "open" or .[-1].updated_at >= $since)' <<< "$batch")
                [ "$more" = true ] || break
                page=$((page + 1))
            done
        done
        # The branches committed to in the last $IDLE_HOURS, here or on GitHub.
        repo=$(dirname "${BASH_SOURCE[0]}")
        worked=$(git -C "$repo" for-each-ref --format='%(committerdate:unix) %(refname)' refs/heads refs/remotes/origin |
            awk -v since=$(($(date +%s) - IDLE_HOURS * 3600)) '$1 >= since { sub(/^refs\/(heads|remotes\/origin)\//, "", $2); print $2 }' |
            grep -vxE 'main|HEAD' || true)
        moves=$(jq -r --slurpfile batches <(printf '%s' "$prs") --arg worked "$worked" --argjson idle "$IDLE_HOURS" '
            # The cards a PR names on its Card line, each {card, finishes}: a word holds for every
            # link after it until the next word.
            def named: (.body // "") | [scan("(?m)^\\W*Card\\b[^\r\n]*")] | join("\n")
                | reduce scan("(?i)(finishes|part of) (?=\\[)|(itemId=[0-9]+)|(closes #[0-9]+)") as $found
                    ({word: "", cards: []};
                     if $found[0] then .word = ($found[0] | ascii_downcase)
                     elif $found[1] then .cards += [{card: $found[1], finishes: (.word == "finishes")}]
                     else .cards += [{card: ($found[2] | ascii_downcase), finishes: true}] end)
                | .cards;
            ($batches | add | map(. + {named: named})) as $prs
            | ($worked | split("\n") | map(select(. != ""))) as $worked
            | .[]
            | ["itemId=\(.fullDatabaseId)", (.content.number // empty | "closes #\(.)")] as $names
            | .status.updatedAt as $taken
            | (.content.body // "") as $body
            | ([.updatedAt, .content.updatedAt, $taken] | map(select(. != null)) | max | fromdateiso8601) as $touched
            | [$prs[] | select(any(.named[]; .card as $card | $names | index($card)))] as $mine
            | [$mine[] | select(.merged_at != null and .merged_at > $taken
                and any(.named[]; .finishes and (.card as $card | $names | index($card)))) | .number] as $finished
            | if any($mine[]; .state == "open") then empty
              elif $finished != [] then [.id, "Done", .content.title, "#\($finished | max) finished it"]
              elif now - $touched < $idle * 3600 then empty
              elif any($worked[]; . as $branch | $body | contains($branch)) then empty
              else [.id, "Definitely", .content.title,
                    "no open PR, and nobody has touched it in \((now - $touched) / 86400 | floor) days"] end
            | @tsv' <<< "$cards")
        while IFS=$'\t' read -r item status title why; do
            [ -n "$item" ] || continue
            $dry_run || set_field "$item" Status "$status"
            echo "$status: $title ($why)"
        done <<< "$moves"
        ;;
    move)
        [ $# -eq 2 ] || usage
        case "$2" in
            Maybe | Definitely | "In Progress" | Done)
                echo "move places a card in the queue; to change its column:" \
                    "scripts/board.sh status $1 \"$2\"" >&2
                exit 64
                ;;
        esac
        after=null
        [ "$2" = top ] || after=$2
        project=$(project_id) || exit
        gql -f query='
            mutation($project: ID!, $item: ID!, $after: ID) {
                updateProjectV2ItemPosition(input: {projectId: $project, itemId: $item, afterId: $after}) {
                    clientMutationId
                }
            }' \
            -f project="$project" -f item="$1" -F after="$after" > /dev/null
        # GitHub took the place, or gql would have ended the script. Said, because a silent
        # move left its caller asking the maintainer to check where the card sat.
        if [ "$2" = top ]; then
            echo "placed at the top of the board; \`list\` can take minutes to show it"
        else
            echo "placed after $2; \`list\` can take minutes to show it"
        fi
        ;;
    feature)
        [ $# -eq 2 ] || usage
        set_field "$1" Feature "$2"
        ;;
    publish)
        [ $# -eq 1 ] || usage
        response=$(gql -f query='
            query($owner: String!, $repo: String!) { repository(owner: $owner, name: $repo) { id } }' \
            -f owner="$OWNER" -f repo="$REPO") || exit
        response=$(gql -f query='
            mutation($item: ID!, $repo: ID!) {
                convertProjectV2DraftIssueItemToIssue(input: {itemId: $item, repositoryId: $repo}) {
                    item { content { ... on Issue { url } } }
                }
            }' \
            -f item="$1" -f repo="$(jq -r .data.repository.id <<< "$response")") || exit
        jq -r '.data.convertProjectV2DraftIssueItemToIssue.item.content.url' <<< "$response"
        ;;
    *) usage ;;
esac
