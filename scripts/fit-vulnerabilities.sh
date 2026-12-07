#!/usr/bin/env bash
# Reads a JSON list of vulnerabilities on stdin and prints it small enough to travel as a
# workflow_dispatch input: GitHub refuses inputs past 65,535 characters ("inputs are too large"),
# and a list goes into an input as an escaped string, so the list itself is kept under MAX_BYTES
# (40,000). On 7 December 2026 a Debian kernel-headers update brought hundreds of CVEs, the
# dispatch of publish.yml was refused after the commit was pushed, and nothing was published.
# CRITICAL comes first, then HIGH; past the limit the rest is left out. The list is only what
# Brewless shows in its admin panel: the rebuild itself does not depend on it.
set -euo pipefail

max="${MAX_BYTES:-40000}"
list=$(jq -c 'sort_by(if .severity == "CRITICAL" then 0 else 1 end)')

while [ "${#list}" -gt "$max" ]; do
  list=$(jq -c '.[: (length / 2 | floor)]' <<< "$list")
done

echo "$list"
