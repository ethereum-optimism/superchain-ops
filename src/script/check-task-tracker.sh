#!/bin/bash
set -euo pipefail

# Validate plans first, then compare only the ones with existing task folders.
# TASKS_DIR lets the regression tests use an isolated task tree.
script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
cd "${TASKS_DIR:-$script_dir/../tasks}"
shopt -s nullglob

# An optional second argument adds a hint to the parse error.
read_toml() {
    yq -p toml -o json '.' "$1" || {
        echo "Cannot parse $1.${2:+ $2}" >&2
        exit 1
    }
}

validate_plans() {
    jq -c '
        def check(ok; message): if ok then . else error(message) end;
        def filled: type == "string" and test("\\S") and (test("^\\s*TODO\\s*$"; "i") | not);
        # Only eth and sep tasks are tracked.
        def task_id: type == "string" and test("^(eth|sep)/[0-9]{3}-[A-Za-z0-9._-]+\\z");
        # Round-trip dates to catch values like February 30.
        def date: type == "string" and
            (try (strptime("%Y-%m-%d") | mktime | strftime("%Y-%m-%d")) catch null) == .;
        def url: type == "string" and test("^https://\\S+\\z");

        def known_keys: ["id", "summary", "templateName", "chainIds", "safes", "signingWindow", "targetExecution",
            "author", "facilitator", "backupFacilitator", "after", "contingencyFor", "release",
            "governanceProposal", "governanceVote"];
        def name: gsub("^\\s+|\\s+$"; "") | ascii_downcase;

        def plan($n):
            check(type == "object" and (.id | task_id);
                  "Entry \($n): expected an eth or sep task id like eth/098-my-task, got \(.id? // . | tojson)")
            | .id as $id
            | check((keys - known_keys) == []; "\($id): unknown field \((keys - known_keys) | join(", "))")
            | reduce ("summary", "templateName", "author", "facilitator", "backupFacilitator") as $field (.;
                check(.[$field] | filled; "\($id): provide a non-empty \($field)"))
            | check((.facilitator | name) != (.backupFacilitator | name);
                    "\($id): backupFacilitator must differ from facilitator")
            | check((.safes | type) == "array" and (.safes | length) > 0 and all(.safes[]; filled);
                    "\($id): safes must list at least one Safe")
            | check((.signingWindow | type) == "object";
                    "\($id): signingWindow must be a table like { start = \"YYYY-MM-DD\", end = \"YYYY-MM-DD\" }")
            | check(((.signingWindow | keys) - ["end", "start"]) == [];
                    "\($id): signingWindow has unknown field \((.signingWindow | keys) - ["end", "start"] | join(", "))")
            | check(.signingWindow.start | date; "\($id): signingWindow.start must be a YYYY-MM-DD date")
            | check(.signingWindow.end | date; "\($id): signingWindow.end must be a YYYY-MM-DD date")
            | check(.signingWindow.start <= .signingWindow.end;
                    "\($id): signingWindow.start must be on or before signingWindow.end")
            | check(.targetExecution | date; "\($id): targetExecution must be a YYYY-MM-DD date")
            | check(.targetExecution >= .signingWindow.end;
                    "\($id): targetExecution must be on or after signingWindow.end")
            | check(.chainIds == null or ((.chainIds | type) == "array"
                    and all(.chainIds[]; type == "number" and floor == . and . > 0));
                    "\($id): chainIds must be an array of positive integers")
            | check(.after == null or ((.after | type) == "array" and all(.after[]; task_id));
                    "\($id): after must be an array of task IDs")
            | check(.contingencyFor == null or (.contingencyFor | task_id);
                    "\($id): contingencyFor must be a task ID")
            | check(.release == null or (.release | filled); "\($id): release must be a non-empty string")
            | reduce ("governanceProposal", "governanceVote") as $field (.;
                check(.[$field] == null or (.[$field] | url); "\($id): \($field) must be an https URL"));

        check((.cutoff | type) == "object"; "Expected a [cutoff] table")
        | check((keys - ["cutoff", "task"]) == []; "Only [cutoff] and [[task]] are supported")
        | check(.task == null or (.task | type) == "array"; "Use [[task]] for each plan")
        | .task = (.task // [] | to_entries | map(.key as $i | .value | plan($i + 1)))
        | reduce range(1; .task | length) as $i (.;
            check(.task[$i - 1].id <= .task[$i].id;
                  "Keep entries sorted by id: \(.task[$i].id) must come before \(.task[$i - 1].id)"))
    '
}

# Each plan reserves its network and number before the folder exists.
# Only eth and sep are tracked: other networks, such as sep-devnets, are ignored.
check_folders() {
    jq -r '
        def prefix: split("/") | .[0] + "/" + .[1][:3];
        def tracked: split("/")[0] | IN("eth", "sep");
        ($ARGS.positional | map(rtrimstr("/") | select(tracked))) as $paths
        | ($paths | map(select(contains("/") | not))) as $networks
        | ($paths | map(select(contains("/")))) as $folders
        | (.task | map(.id)) as $ids
        | (.cutoff | to_entries[] | select(.key as $net | $networks | index($net) | not)
            | error("[cutoff] names \(.key), which is not a tracked network (eth or sep)")),
          (.cutoff | to_entries[] | select(.value | type != "number" or floor != . or . < 0)
            | error("[cutoff] \(.key) must be a whole number, got \(.value | tojson)")),
          ($ids | group_by(.)[] | select(length > 1) | error("Duplicate task id \(.[0])")),
          (($folders + $ids) | unique | group_by(prefix)[] | select(length > 1)
            | error("Conflicting task numbers: \(join(", "))")),
          # A new plan must take a number above its network cutoff.
          (.cutoff as $cutoff | ($ids - $folders)[] as $id
            | ($id | split("/")) as [$net, $name]
            | select(($name[:3] | tonumber) <= ($cutoff[$net] // -1))
            | error("\($id): number must be above the \($net) cutoff (\($cutoff[$net]))")),
          # References must name another plan or an existing task folder.
          (.task[] | .id as $id
            | ((.after // [])[] | {field: "after", ref: .}), (.contingencyFor // empty | {field: "contingencyFor", ref: .})
            | if .ref == $id then error("\($id): \(.field) must not reference itself")
              elif (.ref as $ref | ($ids + $folders) | index($ref)) == null
              then error("\($id): \(.field) references unknown task \(.ref)")
              else empty end),
          (($folders - $ids)[] as $folder
            | ($folder | split("/")) as [$net, $name]
            | select(($name[:3] | tonumber) > (.cutoff[$net] // -1))
            | error("Missing tracker entry for \($folder)")),
          (.task[] | select(.id as $id | $folders | index($id))
            | "\(.id)\t\({templateName, chainIds: (.chainIds // [])} | tojson)")
    ' --args -- */ */[0-9][0-9][0-9]-*/
}

check_config() {
    local id=$1 plan=$2
    if [[ ! -f "$id/config.toml" ]]; then
        echo "Missing $id/config.toml" >&2
        exit 1
    fi

    read_toml "$id/config.toml" | jq -e --arg id "$id" --argjson plan "$plan" '
        if .templateName != $plan.templateName then
            error("\($id): templateName in config.toml (\(.templateName)) differs from plan (\($plan.templateName))")
        elif .l2chains != null and (.l2chains | type) != "array" then
            error("\($id): l2chains in config.toml must be an array")
        elif [.l2chains[]?.chainId] != $plan.chainIds then
            error("\($id): chain IDs in config.toml (\([.l2chains[]?.chainId])) differ from plan (\($plan.chainIds))")
        else true end
    ' >/dev/null
}

read_toml tracker.toml 'Quote dates as "YYYY-MM-DD".' | validate_plans | check_folders |
    while IFS=$'\t' read -r id plan; do
        check_config "$id" "$plan"
    done

echo "✅ Task tracker is valid"
