#!/bin/bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
checker="$repo_root/src/script/check-task-tracker.sh"

# mise shims choose a tool version from the current folder, and the fixture below lives
# outside the repo. Put the repo's pinned yq and jq on PATH before leaving it.
if command -v mise >/dev/null 2>&1 &&
    yq_bin=$(cd "$repo_root" && mise which yq 2>/dev/null) &&
    jq_bin=$(cd "$repo_root" && mise which jq 2>/dev/null); then
    PATH="$(dirname "$yq_bin"):$(dirname "$jq_bin"):$PATH"
    export PATH
fi

fixture_dir=$(mktemp -d)
trap 'rm -rf "$fixture_dir"' EXIT
export TASKS_DIR="$fixture_dir"
cd "$fixture_dir"
mkdir -p eth/097-legacy sep/135-legacy eth/rehearsals types

cutoffs='[cutoff]
eth = 97
sep = 135'
plan='[[task]]
id = "eth/098-example"
summary = "Upgrade two chains"
templateName = "Example"
chainIds = [10, 130]
safes = ["FoundationUpgradeSafe"]
signingWindow = { start = "2028-02-29", end = "2028-03-01" }
targetExecution = "2028-03-02"
author = "Alice"
facilitator = "Bob"
backupFacilitator = "Casey"'

# For failures, require the expected diagnostic so unrelated errors cannot pass.
check() {
    local name=$1 expected=${2:-} output
    if output=$(bash "$checker" 2>&1); then
        if [[ -n "$expected" ]]; then
            echo "FAIL: $name passed, expected $expected" >&2
            exit 1
        fi
    elif [[ -z "$expected" || "$output" != *"$expected"* ]]; then
        echo "FAIL: $name: $output" >&2
        exit 1
    fi
    echo "PASS: $name"
}

write_tracker() {
    printf '%s\n' "$cutoffs" "$@" > tracker.toml
}

write_tracker
check "legacy tasks at cutoff"
printf '[cutoff]\nsep = 135\n' > tracker.toml
check "missing network cutoff still checks folders" "Missing tracker entry for eth/097-legacy"
write_tracker 'other = 1'
check "unknown cutoff" "[cutoff] names other, which is not a tracked network (eth or sep)"
printf "[cutoff]\neth = 97.5\nsep = 135\n" > tracker.toml
check "fractional cutoff" "[cutoff] eth must be a whole number, got 97.5"
write_tracker '[task]'
check "wrong table type" 'Use [[task]]'
write_tracker '[[tasks]]' 'id = "eth/098-example"'
check "misspelled table" 'Only [cutoff] and [[task]]'
write_tracker '[[task'
check "invalid TOML" "Cannot parse tracker.toml. Quote dates as"
write_tracker "$plan"
check "plan before folder exists"
write_tracker "$plan" 'after = ["eth/097-legacy"]' 'contingencyFor = "eth/097-legacy"'
check "optional task references"
write_tracker "$plan" 'after = "eth/097-legacy"'
check "invalid dependency list" "after must be an array"
write_tracker "$plan" 'contingencyFor = "097-legacy"'
check "invalid contingency ID" "contingencyFor must be a task ID"
write_tracker "$plan" 'after = ["eth/098-example"]'
check "dependency on itself" "eth/098-example: after must not reference itself"
write_tracker "$plan" 'after = ["eth/096-missing"]'
check "dependency on an unknown task" "eth/098-example: after references unknown task eth/096-missing"
write_tracker "$plan" 'contingencyFor = "sep/136-missing"'
check "contingency for an unknown task" "contingencyFor references unknown task sep/136-missing"
write_tracker "$plan" "${plan/098-example/099-later}" 'after = ["eth/098-example"]'
check "dependency on another plan"
write_tracker "${plan/098-example/050-old}"
check "plan at or below the cutoff" "eth/050-old: number must be above the eth cutoff (97)"
write_tracker "$plan" 'release = 5'
check "non-string release" "release must be a non-empty string"
write_tracker "$plan" "${plan/eth\/098-example/BAD}"
check "invalid id names its entry" 'Entry 2: expected an eth or sep task id like eth/098-my-task, got "BAD"'
write_tracker "$plan" "$plan"
check "duplicate plan" "Duplicate task id"
write_tracker "$plan" "${plan/098-example/098-other}"
check "duplicate planned number" "Conflicting task numbers"
write_tracker "${plan/098-example/097-other}"
check "collision with legacy folder" "Conflicting task numbers"
write_tracker "${plan/098-example/136-example}" "${plan/eth\/098-example/sep/136-example}"
check "same number on different networks"
write_tracker "${plan/2028-02-29/2027-02-29}"
check "invalid leap day" "eth/098-example: signingWindow.start must be a YYYY-MM-DD date"
write_tracker "${plan/2028-03-01/2028-02-28}"
check "inverted window" "signingWindow.start must be on or before signingWindow.end"
write_tracker "${plan/2028-03-01/2028-13-01}"
check "invalid window end" "signingWindow.end must be a YYYY-MM-DD date"
write_tracker "${plan/2028-03-02/2028-04-31}"
check "invalid execution date" "targetExecution must be a YYYY-MM-DD date"
write_tracker "${plan/2028-03-02/2028-02-29}"
check "execution before the window ends" "targetExecution must be on or after"
write_tracker "${plan/2028-03-02/2028-03-01}"
check "execution on the last signing day"
write_tracker "${plan/end = /extra = \"x\", end = }"
check "unknown signing window field" "signingWindow has unknown field extra"
write_tracker "$(printf '%s\n' "$plan" | grep -v '^signingWindow')" 'signingWindow = "2028-02-29"'
check "signing window not a table" "signingWindow must be a table"
write_tracker "$(printf '%s\n' "$plan" | grep -v '^backupFacilitator')"
check "missing backup facilitator" "eth/098-example: provide a non-empty backupFacilitator"
write_tracker "${plan/Casey/ bob }"
check "backup is the facilitator" "backupFacilitator must differ"
write_tracker "$plan" 'reviewers = ["Casey", "Drew"]'
check "removed reviewers field" "unknown field reviewers"
write_tracker "$plan" 'realease = "op-contracts/v10.0.0"'
check "misspelled optional field" "unknown field realease"
write_tracker "$plan" 'release = "op-contracts/v10.0.0"' 'governanceProposal = "https://gov.optimism.io/t/1"' \
    'governanceVote = "https://vote.optimism.io/proposals/1"'
check "optional fields"
write_tracker "$plan" 'governanceVote = "vote.optimism.io/proposals/1"'
check "governance link without https" "governanceVote must be an https URL"
write_tracker "$plan" 'governance = "https://example.com"'
check "removed governance field" "unknown field governance"
write_tracker "$plan" 'waitingPeriod = "7 days"'
check "removed waitingPeriod field" "unknown field waitingPeriod"
write_tracker "${plan/098-example/099-later}" "$plan"
check "entries out of order" "Keep entries sorted by id"
write_tracker "${plan/Alice/TODO}"
check "placeholder author" "eth/098-example: provide a non-empty author"
write_tracker "${plan/130/-1}"
check "negative chain ID" "eth/098-example: chainIds must be an array of positive integers"
write_tracker "${plan/130/1.5}"
check "fractional chain ID" "eth/098-example: chainIds must be an array of positive integers"
write_tracker "$(printf '%s\n' "$plan" | grep -v '^safes')" 'safes = []'
check "empty safes" "eth/098-example: safes must list at least one Safe"

mkdir eth/098-example
write_tracker
check "missing entry" "Missing tracker entry for eth/098-example"
write_tracker "$plan"
check "missing config" "Missing eth/098-example/config.toml"
config=eth/098-example/config.toml
echo 'templateName = "Other"' > "$config"
check "template mismatch" "eth/098-example: templateName in config.toml (Other) differs from plan (Example)"
echo 'templateName = "Example"' > "$config"
check "missing chains" "eth/098-example: chain IDs in config.toml ([]) differ from plan ([10,130])"
write_tracker "$(printf '%s\n' "$plan" | grep -v '^chainIds')"
check "L1-only task"
write_tracker "$plan"
echo 'l2chains = [{chainId = 130}, {chainId = 10}]' >> "$config"
check "chain order mismatch" "eth/098-example: chain IDs in config.toml ([130,10]) differ from plan ([10,130])"
printf '%s\n' 'templateName = "Example"' 'l2chains = "OP Mainnet"' > "$config"
check "l2chains not an array" "eth/098-example: l2chains in config.toml must be an array"
printf '%s\n' 'templateName = "Example"' 'l2chains = [{chainId = 10}, {chainId = 130}]' > "$config"
check "matching config"

mkdir -p sep-devnets/000-first types/000-first
check "other networks are not tracked"
write_tracker "$plan" "${plan/eth\/098-example/sep-devnets/000-first}"
check "plan for an untracked network" "Entry 2: expected an eth or sep task id"
write_tracker 'sep-devnets = 0'
check "cutoff for an untracked network" "[cutoff] names sep-devnets, which is not a tracked network"
mkdir -p sep/136-first
write_tracker "$plan" "${plan/eth\/098-example/sep/136-first}"
cp "$config" sep/136-first/config.toml
check "multiple matching configs"
echo 'templateName = "Other"' > sep/136-first/config.toml
check "mismatch in second config" "sep/136-first: templateName"
