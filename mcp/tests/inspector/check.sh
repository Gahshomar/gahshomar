#!/usr/bin/env bash
# The server as an independent client sees it: the official MCP Inspector (Node,
# the TypeScript SDK) lists the tools and calls a few, checking structured results.
# Usage: mcp/tests/inspector/check.sh path/to/gahshomar-mcp
#        mcp/tests/inspector/check.sh path/to/gahshomar mcp
set -euo pipefail
server=("$@")
[[ ${#server[@]} -gt 0 ]] || { echo "usage: $0 SERVER-COMMAND [ARGS...]" >&2; exit 2; }
inspector="@modelcontextprotocol/inspector@2.20.0"
export GAHSHOMAR_TODAY=2026-12-19 XDG_DATA_HOME=/nonexistent LANG=en_US.UTF-8

run() { npx -y "$inspector" --cli "${server[@]}" "$@"; }
check() { # check <jq expression that must be true> <json>
  if ! jq -e "$1" <<<"$2" >/dev/null; then
    echo "FAILED: $1" >&2
    echo "$2" >&2
    exit 1
  fi
  echo "ok: $1"
}

# --strict: every tool schema must be portable (single types, as Gemini's dialect needs)
tools=$(run --method tools/list --strict 2>schema-report.txt) || { cat schema-report.txt >&2; exit 1; }
if grep -E '^(Warning|Error)' schema-report.txt; then
  echo "FAILED: tool schemas are not portable" >&2
  cat schema-report.txt >&2
  exit 1
fi
rm -f schema-report.txt
echo "ok: tool schemas are portable"
check '[.tools[].name] | sort == ["add_days","convert_date","days_between","export_ics","next_occurrence","occasions","today_date","upcoming"]' "$tools"
check 'all(.tools[]; .outputSchema.type == "object" and (.description | length) > 40)' "$tools"
check '[.tools[] | .annotations.readOnlyHint] | all' "$tools"
check '.tools[] | select(.name == "export_ics") | .inputSchema.properties | has("path") | not' "$tools"

r=$(run --method tools/call --tool-name convert_date --tool-arg date=1405-09-28)
check '.isError == false and .structuredContent.iso == "2026-12-19" and .structuredContent.weekday == "Saturday"' "$r"

r=$(run --method tools/call --tool-name next_occurrence --tool-arg month=12 --tool-arg day=30 --tool-arg count=4)
check '[.structuredContent.returns[] | .date.persian.day] == [29, 29, 29, 30]' "$r"

r=$(run --method tools/call --tool-name occasions --tool-arg persian_year=1405)
check '.structuredContent.occasions[0].key == "nowruz" and .structuredContent.occasions[-1].key == "chaharshanbe-suri" and .structuredContent.occasions[-1].date.iso == "2027-03-16" and .structuredContent.occasions[-1].persian_year == 1405' "$r"

# a tool error: the Inspector exits non-zero and says the tool returned isError
r=$(run --method tools/call --tool-name convert_date --tool-arg date=1404-12-30 2>&1) && { echo "FAILED: no tool error" >&2; exit 1; }
check '.error.code == "tool_is_error"' "$(grep -m1 '^{"error"' <<<"$r")"
