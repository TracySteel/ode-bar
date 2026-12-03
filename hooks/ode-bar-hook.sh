#!/bin/bash
# ODE BAR hook 🐰✨
# Claude Code runs this on every hook event and pipes the event JSON to stdin.
# We turn it into one small state file per session: ~/.ode-bar/sessions/<id>.json
# The Touch Bar app reads those files. This script must never block Claude, so it always exits 0.

dir="$HOME/.ode-bar/sessions"
mkdir -p "$dir" 2>/dev/null
JQ=$(command -v jq || echo /usr/bin/jq)

input=$(cat)
sid=$(printf '%s' "$input" | "$JQ" -r '.session_id // empty' 2>/dev/null)
[ -z "$sid" ] && exit 0
event=$(printf '%s' "$input" | "$JQ" -r '.hook_event_name // empty' 2>/dev/null)
f="$dir/$sid.json"

if [ "$event" = "SessionEnd" ]; then
  rm -f "$f"
  exit 0
fi

prev='{}'
if [ -f "$f" ] && "$JQ" -e . "$f" >/dev/null 2>&1; then prev=$(cat "$f"); fi
now=$(date +%s)

printf '%s' "$input" | "$JQ" -c --argjson prev "$prev" --argjson now "$now" '
  . as $e
  | ($e.hook_event_name // "") as $ev
  | ($prev.tools // 0) as $tools
  | ( if $ev == "UserPromptSubmit" then
        {state:"working", turn_start:$now, tools:0, tool:null, message:null}
      elif $ev == "PreToolUse" then
        if ($e.tool_name == "AskUserQuestion") or ($e.tool_name == "ExitPlanMode") then
          {state:"needs", tool:$e.tool_name, tools:($tools+1), message:"Has a question for you"}
        else
          {state:"working", tool:$e.tool_name, tools:($tools+1), message:null}
        end
      elif $ev == "PostToolUse" or $ev == "PostToolUseFailure" then
        {state:"working", message:null}
      elif $ev == "PermissionRequest" then
        {state:"needs", tool:$e.tool_name, message:("Wants to use " + ($e.tool_name // "a tool"))}
      elif $ev == "Notification" then
        ($e.message // "") as $m
        | if ($e.notification_type == "permission_prompt") or ($m | test("permission"; "i")) then
            {state:"needs", message:$m}
          elif ($e.notification_type == "idle_prompt") or ($m | test("waiting for your input"; "i")) then
            (if $prev.state == "done" then {} else {state:"idle"} end)
          else {} end
      elif $ev == "Stop" then
        {state:"done", done_at:$now}
      elif $ev == "PreCompact" then
        {state:"working", tool:"Compact"}
      elif $ev == "SessionStart" then
        {state:"idle", tools:0, tool:null, message:null}
      else {} end
    ) as $patch
  | $prev + {session:$e.session_id, cwd:($e.cwd // $prev.cwd), ts:$now, event:$ev} + $patch
' > "$f.tmp" 2>/dev/null && mv "$f.tmp" "$f"

rm -f "$f.tmp" 2>/dev/null
exit 0
