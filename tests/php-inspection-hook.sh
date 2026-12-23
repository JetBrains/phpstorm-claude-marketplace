#!/bin/bash
# Run with bash tests/php-inspection-hook.sh. Only jq and local fixtures are needed.
set -eu
hook="$(cd "$(dirname "$0")/.." && pwd)/hooks/php-inspection-hook.sh"
HOME=$(mktemp -d)
export HOME
trap 'rm -rf "$HOME"' EXIT
export AI_AGENT=codex
unset CLAUDE_PROJECT_DIR
mkdir -p "$HOME/.codex/phpstorm"
echo 1234 > "$HOME/.codex/phpstorm/phpstormmcp.port"

cat > "$HOME/curl" <<'STUB'
#!/bin/bash
set -eu
accept=false
session=""
while (( $# )); do
    case "$1" in
        -H)
            case "$2" in
                "Accept: application/json, text/event-stream") accept=true ;;
                mcp-session-id:*) session="$2" ;;
            esac
            shift ;;
        -d) body="$2"; shift ;;
        --max-time) timeout="$2"; shift ;;
    esac
    shift
done
[[ "$accept" == true && "$timeout" -gt 0 && "$timeout" -le 15 ]]
if [[ $(jq -r .method <<< "$body") == initialize ]]; then
    printf '%s\n' "$body" >> "$HOME/requests"
    printf 'mcp-session-id: fixture\r\n'
else
    [[ "$session" == "mcp-session-id: fixture" ]]
    printf '%s\n' "$body" >> "$HOME/requests"
    if [[ $(jq -r .params.arguments.filePath <<< "$body") == timeout.php ]]; then
        exit 28
    fi
    jq '.params.arguments.filePath as $path
        | {result:{content:[{text:(if $path == "clean.php" then "" else $path end)}]}}' <<< "$body"
fi
STUB
chmod +x "$HOME/curl"
export PATH="$HOME:$PATH"

patch=$(cat <<'PATCH'
*** Begin Patch
*** Update File: src/one.php
@@
-old
+new
*** Add File: clean.php
+clean
*** Add File: two files.phtml
+*** Update File: fake.php
*** Add File: $HOME.php
+literal
*** Update File: ./old.php
*** Move to: intermediate.php
@@
-old
+middle
*** Update File: ./intermediate.php
*** Move to: new.php
@@
-middle
+new
*** Update File: gone.php
@@
-old
+new
*** Delete File: ./gone.php
*** Update File: ./src/./one.php
@@
-new
+middle
*** Update File: /project/src/one.php
@@
-middle
+updated
*** Add File: timeout.php
+slow
*** Add File: after.php
+after
*** Add File: notes.txt
+notes
*** End Patch
PATCH
)
event=$(jq -n --arg patch "$patch" '{cwd:"/project",tool_name:"apply_patch",tool_input:{command:$patch}}')
output=$(bash "$hook" <<< "$event")
jq -es 'map(select(.method == "tools/call") | .params.arguments.filePath)
    == ["src/one.php","clean.php","two files.phtml","$HOME.php","new.php","timeout.php","after.php"]' "$HOME/requests" >/dev/null
jq -es '. == [{hookSpecificOutput:{hookEventName:"PostToolUse",
    additionalContext:"src/one.php\ntwo files.phtml\n$HOME.php\nnew.php\nafter.php\n"}}]' <<< "$output" >/dev/null

direct='{"cwd":"/project","tool_name":"Edit","tool_input":{"file_path":"/project/edit.php5"}}'
output=$(bash "$hook" <<< "$direct")
jq -e '.hookSpecificOutput.additionalContext == "edit.php5\n"' <<< "$output" >/dev/null

clean=$(jq '.tool_input.command = "*** Begin Patch\n*** Add File: clean.php\n+clean\n*** End Patch"' <<< "$event")
output=$(bash "$hook" <<< "$clean")
[[ -z "$output" ]]

: > "$HOME/requests"
for ignored in \
    "$(jq '.tool_name = "Bash"' <<< "$event")" \
    "$(jq '.tool_input.command = "prefix\n" + .tool_input.command' <<< "$event")" \
    "$(jq '.tool_input.command = "*** Begin Patch\n*** Delete File: gone.php\n*** End Patch"' <<< "$event")"; do
    output=$(bash "$hook" <<< "$ignored")
    [[ -z "$output" && ! -s "$HOME/requests" ]]
done
