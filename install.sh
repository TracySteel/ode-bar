#!/bin/bash
# Installs ODE BAR 🐰✨
#  1. builds the app and copies it to ~/Applications
#  2. installs the hook script to ~/.ode-bar/ode-bar-hook.sh
#  3. adds ODE BAR's hooks to ~/.claude/settings.json (a backup is kept)
#     and adds "Shimmering" to Claude Code's spinner words (skip with --no-shimmering)
#  4. starts ODE BAR now and at every login
set -euo pipefail
cd "$(dirname "$0")"

SHIMMER=1
[ "${1:-}" = "--no-shimmering" ] && SHIMMER=0

if ! command -v jq >/dev/null 2>&1; then
  echo "ODE BAR needs jq (it comes with macOS 15+, or: brew install jq)"; exit 1
fi
if ! command -v swiftc >/dev/null 2>&1; then
  echo "ODE BAR needs the Xcode Command Line Tools: xcode-select --install"; exit 1
fi

./build.sh

mkdir -p "$HOME/Applications" "$HOME/.ode-bar/sessions" "$HOME/.claude"
rm -rf "$HOME/Applications/OdeBar.app"
cp -R build/OdeBar.app "$HOME/Applications/OdeBar.app"
cp hooks/ode-bar-hook.sh "$HOME/.ode-bar/ode-bar-hook.sh"
chmod +x "$HOME/.ode-bar/ode-bar-hook.sh"

SETTINGS="$HOME/.claude/settings.json"
if [ -f "$SETTINGS" ] && [ ! -f "$SETTINGS.before-ode-bar" ]; then
  cp "$SETTINGS" "$SETTINGS.before-ode-bar"
  echo "Backed up your settings to $SETTINGS.before-ode-bar"
fi

/usr/bin/python3 - "$SETTINGS" "$SHIMMER" <<'PY'
import json, os, sys
path, shimmer = sys.argv[1], sys.argv[2] == "1"
s = json.load(open(path)) if os.path.exists(path) else {}
cmd = '"$HOME/.ode-bar/ode-bar-hook.sh"'
hook = {"type": "command", "command": cmd, "timeout": 5}
events = ["SessionStart", "UserPromptSubmit", "PreToolUse", "PostToolUse", "PermissionRequest",
          "Notification", "Stop", "PreCompact", "SessionEnd"]
hooks = s.setdefault("hooks", {})
for ev in events:
    groups = hooks.setdefault(ev, [])
    if any(h.get("command") == cmd for g in groups for h in g.get("hooks", [])):
        continue
    group = {"hooks": [hook]}
    if ev in ("PreToolUse", "PostToolUse", "PermissionRequest"):
        group["matcher"] = "*"
    groups.append(group)
if shimmer:
    sv = s.setdefault("spinnerVerbs", {"mode": "append", "verbs": []})
    if "Shimmering" not in sv.setdefault("verbs", []):
        sv["verbs"].append("Shimmering")
        # Remember that we added it, so uninstall.sh only removes what we put there.
        open(os.path.expanduser("~/.ode-bar/added-shimmering"), "w").write("yes\n")
json.dump(s, open(path, "w"), indent=2, ensure_ascii=False)
print("Added ODE BAR hooks to", path)
PY

PLIST="$HOME/Library/LaunchAgents/com.odebar.plist"
mkdir -p "$HOME/Library/LaunchAgents"
cat > "$PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>com.odebar</string>
  <key>ProgramArguments</key><array><string>$HOME/Applications/OdeBar.app/Contents/MacOS/OdeBar</string></array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><dict><key>SuccessfulExit</key><false/></dict>
</dict>
</plist>
EOF
launchctl bootout "gui/$(id -u)/com.odebar" 2>/dev/null || true
pkill -x OdeBar 2>/dev/null || true
launchctl bootstrap "gui/$(id -u)" "$PLIST"
echo
echo "ODE BAR is on your Touch Bar 🐰✨"
echo "Claude Code sessions that are already open pick up the hooks on their next prompt (or restart them)."
