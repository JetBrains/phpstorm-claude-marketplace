#!/bin/bash
# PostToolUse hook: Run PHP inspections after file edits

command -v jq >/dev/null 2>&1 || exit 0

input=$(cat)
PROJECT_DIR=$(printf '%s' "$input" | jq -r '.cwd // empty')

PROJECT_PATH="${CLAUDE_PROJECT_DIR:-$PROJECT_DIR}"
[[ -z "$PROJECT_PATH" ]] && exit 0

# Read native patch headers as data. Keep only the final destinations in patch order.
paths=$(printf '%s' "$input" | jq -r --arg root "${PROJECT_PATH%/}/" '
    def relative: ltrimstr($root) | split("/") | map(select(. != ".")) | join("/");
    def patch_paths:
        .tool_input.command | strings | gsub("\r\n"; "\n") | rtrimstr("\n") | split("\n")
        | select(.[0] == "*** Begin Patch" and .[-1] == "*** End Patch")
        | . as $lines
        | reduce range(1; length - 1) as $i ({};
            $lines[$i] as $line
            | if $line | startswith("*** Delete File: ") then
                  del(.[($line | ltrimstr("*** Delete File: ") | relative)])
              elif $line | startswith("*** Add File: ") then
                  .[($line | ltrimstr("*** Add File: ") | relative)] = true
              elif $line | startswith("*** Update File: ") then
                  ($line | ltrimstr("*** Update File: ") | relative) as $source
                  | $lines[$i + 1] as $next
                  | if $next | startswith("*** Move to: ") then
                        del(.[$source]) | .[($next | ltrimstr("*** Move to: ") | relative)] = true
                    else .[$source] = true end
              else . end)
        | keys_unsorted[];
    if (.tool_input.file_path // "") != "" then .tool_input.file_path | strings | relative
    elif .tool_name == "apply_patch" then patch_paths
    else empty end
    | select(test("^[^\\r\\n]*\\.(php|phtml|php[345]|phps)\\z"))
')
[[ -z "$paths" ]] && exit 0

PORT=$(cat "$HOME/.$AI_AGENT/phpstorm/phpstormmcp.port" 2>/dev/null)
[[ -z "$PORT" ]] && exit 0

request_id="hook-$$"
# Share the original two 15-second request windows across the whole patch.
deadline=$((SECONDS + 30))

init_response=$(curl -s -i -X POST "http://127.0.0.1:$PORT/stream" \
    -H "Accept: application/json, text/event-stream" \
    -H "Content-Type: application/json" \
    -H "IJ_MCP_SERVER_PROJECT_PATH: $PROJECT_PATH" \
    -d "$(jq -n --arg id "$request_id" '{jsonrpc:"2.0", id:$id, method:"initialize", params:{protocolVersion:"2024-11-05", capabilities:{}, clientInfo:{name:"get_inspections", version:"1.0"}}}')" \
    --max-time 15)

SESSION_ID=$(echo "$init_response" | grep -i "^mcp-session-id:" | tr -d '\r\n' | cut -d' ' -f2)
[[ -z "$SESSION_ID" ]] && exit 0

results=""
index=0
while IFS= read -r relative_path; do
    remaining=$((deadline - SECONDS))
    if (( remaining <= 0 )); then
        results+="PHP inspection time limit reached. Some files were not inspected."$'\n'
        break
    fi
    (( remaining > 15 )) && remaining=15
    index=$((index + 1))
    result=$(curl -s -X POST "http://127.0.0.1:$PORT/stream" \
        -H "Accept: application/json, text/event-stream" \
        -H "Content-Type: application/json" \
        -H "IJ_MCP_SERVER_PROJECT_PATH: $PROJECT_PATH" \
        -H "mcp-session-id: $SESSION_ID" \
        -d "$(jq -n --arg id "$request_id-$index" --arg path "$relative_path" '{jsonrpc:"2.0", id:$id, method:"tools/call", params:{name:"get_inspections", arguments:{filePath:$path, minSeverity:"WEAK_WARNING", timeout:10000}}}')" \
        --max-time "$remaining" | jq -r '.result.content[0].text // empty')
    [[ -n "$result" ]] && results+="$result"$'\n'
done <<< "$paths"

[[ -z "$results" ]] && exit 0
printf '%s' "$results" | jq -Rsc '{hookSpecificOutput:{hookEventName:"PostToolUse", additionalContext:.}}'
