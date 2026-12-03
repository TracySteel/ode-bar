# ODE BAR 🐰✨

**Claude Code on your MacBook Touch Bar.** A little pixel bunny that hops while Claude works, shimmers a cosy verb at you, and bounces when Claude needs you.

![ODE BAR showing "Shimmering…" on the Touch Bar](docs/shimmering.png)

## What it shows

![Every ODE BAR state: Ready, working verbs, Needs you!, Done](docs/states.png)

- **Ready**: the bunny sits and blinks, waiting for your prompt.
- **Working**: the bunny hops (one ear flops), and a verb shimmers across the bar (*Shimmering… Hopping… Burrowing…*). Next to it you see what Claude is really doing (editing files, running commands, searching…), how many steps it has taken, and for how long.
- **Needs you!**: when Claude wants permission or has a question, the bunny turns yellow and bounces. The bar pops back up even if you closed it.
- **Done ✨**: a little sparkle burst and how long the task took.
- If you have more than one Claude Code session open, it shows the one that most needs you, plus a count of the others that are busy.

## What you need

- A MacBook Pro **with a Touch Bar** (2016–2022 models).
- [Claude Code](https://claude.com/claude-code), in the terminal or the Code tab of the Claude desktop app. ODE BAR listens to Claude Code's hooks, so it doesn't react to the regular Claude chat app.
- The Xcode Command Line Tools (`xcode-select --install`). No Xcode project needed.
- `jq` (included with macOS 15 and later; otherwise `brew install jq`).

## Install

```bash
git clone https://github.com/TracySteel/ode-bar.git
cd ode-bar
./install.sh
```

The install script:

1. builds `OdeBar.app` and puts it in `~/Applications`,
2. adds ODE BAR's hooks to `~/.claude/settings.json` (your old file is backed up as `settings.json.before-ode-bar`, and your existing hooks are kept),
3. adds **"Shimmering"** to Claude Code's own spinner words, so your terminal can shimmer too (skip this with `./install.sh --no-shimmering`),
4. starts ODE BAR now and every time you log in.

Claude Code sessions that are already open pick up the hooks on their next prompt.

## Using it

- Tap **✕** on the Touch Bar to hide ODE BAR. Tap the 🐰 in the Control Strip to bring it back.
- The 🐰 in the menu bar has **Show**, **Hide**, **Photo mode 📸** and **Quit**.
- **Photo mode 📸** steps through every state, a few seconds each, so you can take pictures of them all. Click it again to go back to the real status.

## Make it yours

- **Words:** edit `Resources/verbs.json`. Words in `"featured"` come up more often, and photo mode shows each of them. Then run `./install.sh` again.
- **Words in the terminal too:** Claude Code has a `spinnerVerbs` setting. Add your words to `~/.claude/settings.json`:
  ```json
  "spinnerVerbs": { "mode": "append", "verbs": ["Shimmering", "Burrowing"] }
  ```
  One thing to know: Claude Code doesn't tell hooks which spinner word it picked, so the Touch Bar can't copy the terminal's exact word. It picks its own from its list. The tool, step count and time are the real thing.
- **The bunny:** it's an 11×12 grid of letters in `Sources/OdeBar.swift` (`W` body, `P` pink, `E` eyes). Draw your own creature!

## Uninstall

```bash
./uninstall.sh
```

This removes the app, the login item, ODE BAR's hooks, "Shimmering" (only if ODE BAR added it) and `~/.ode-bar`. Your other Claude Code settings are left alone.

## How it works

- `hooks/ode-bar-hook.sh` runs on Claude Code hook events (prompt sent, tool used, permission needed, finished…) and writes a tiny JSON file per session to `~/.ode-bar/sessions/`. It always exits straight away, so it never slows Claude down.
- `OdeBar.app` reads those files a few times a second and draws the bar. It uses the private `DFRFoundation` Touch Bar API (the same trick as Pock and MTMR) so the bar stays visible whichever app is in front. Because that API is private, a future macOS update could break it.

## Credits

Made by [TracySteel](https://github.com/TracySteel) and Ode (Claude Code) on a Donderdag morning, with an espresso. ☕🐰

Not affiliated with or endorsed by Anthropic. Claude and Claude Code are Anthropic's.

MIT licensed.
