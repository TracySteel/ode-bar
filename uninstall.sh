#!/bin/bash
# Removes ODE BAR: the app, the login item, its hooks in ~/.claude/settings.json,
# "Shimmering" (only if ODE BAR added it), and ~/.ode-bar.
set -uo pipefail

launchctl bootout "gui/$(id -u)/com.odebar" 2>/dev/null
pkill -x OdeBar 2>/dev/null
rm -f "$HOME/Library/LaunchAgents/com.odebar.plist"
rm -rf "$HOME/Applications/OdeBar.app"

SETTINGS="$HOME/.claude/settings.json"
if [ -f "$SETTINGS" ]; then
  /usr/bin/python3 - "$SETTINGS" <<'PY'
import json, os, sys
path = sys.argv[1]
s = json.load(open(path))
cmd = '"$HOME/.ode-bar/ode-bar-hook.sh"'
hooks = s.get("hooks", {})
for ev in list(hooks):
    groups = []
    for g in hooks[ev]:
        g["hooks"] = [h for h in g.get("hooks", []) if h.get("command") != cmd]
        if g["hooks"]:
            groups.append(g)
    if groups:
        hooks[ev] = groups
    else:
        del hooks[ev]
if "hooks" in s and not s["hooks"]:
    del s["hooks"]
if os.path.exists(os.path.expanduser("~/.ode-bar/added-shimmering")):
    sv = s.get("spinnerVerbs", {})
    sv["verbs"] = [v for v in sv.get("verbs", []) if v != "Shimmering"]
    if not sv["verbs"]:
        s.pop("spinnerVerbs", None)
json.dump(s, open(path, "w"), indent=2, ensure_ascii=False)
print("Removed ODE BAR hooks from", path)
PY
fi

rm -rf "$HOME/.ode-bar"
echo "ODE BAR is gone. Bye bye, bunny 🐰👋"
