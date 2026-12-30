# Coffinate

Keeps your Mac awake from the menu bar. Coffin + `caffeinate`: lid open, awake; lid closed, it may sleep.

Written in [Blood](https://github.com/anomalyco/blood). No network, no telemetry, no updates by itself.

## Install

Needs macOS 14 (Sonoma) or newer on Apple Silicon (`arm64`).

### Homebrew (recommended)

```bash
brew tap diegobit/tap
brew trust --cask diegobit/tap/coffinate   # Homebrew 7+
brew install --cask diegobit/tap/coffinate
```

This installs `/Applications/Coffinate.app` and puts `coffinate` in your `PATH`. Updates work with `brew upgrade --cask coffinate`.

### GitHub Releases

Download `Coffinate-vX.Y.Z-arm64.zip` from [Releases](https://github.com/diegobit/coffinate/releases), unzip it, and move `Coffinate.app` to `/Applications/`. To use the CLI, symlink it:

```bash
ln -s /Applications/Coffinate.app/Contents/MacOS/coffinate ~/.local/bin/
```

> **Gatekeeper & permissions:** Coffinate is ad-hoc signed (not notarized). If macOS blocks the first launch, clear the quarantine flag once:
> ```bash
> xattr -cr /Applications/Coffinate.app
> ```
> Because the signature is ad hoc, macOS asks for the optional Accessibility, Location and Bluetooth permissions again after an update. Only pointer movement, Wi-Fi triggers and Bluetooth triggers need them.

### Build from source

Needs Blood 0.0.28 and the Xcode command line tools:

```bash
./build.sh                                  # makes build/Coffinate.app
cp -R build/Coffinate.app /Applications/
ln -s /Applications/Coffinate.app/Contents/MacOS/coffinate ~/.local/bin/
```

## What it does

- **Sessions**: until turned off, for a while, until a time, while an app is open, while a file downloads. Right-click (or Control-click) the menu bar icon to toggle the default session. The usual one is 2 hours with the display on, closed-lid mode enabled (once `lid/setup.sh` is run), and it ends below 10% battery.
- **Quick Settings & native Settings window**: everyday toggles live in the flat *Quick Settings* submenu; everything else lives in **Settings…** (`⌘,`), a native 5-tab macOS window (*General*, *Sessions*, *AI Agents*, *Triggers*, *Drives*).
- **AI coding agents**: awake automatically while **T3 Code** or **OpenCode** has active work on this Mac (and 5 minutes after). T3 Code and OpenCode are read directly from their local SQLite databases in read-only mode (active counts only, never titles or messages, with `EVFILT_VNODE` WAL watches for 0% CPU at rest; OpenCode falls back to its Desktop power assertion only if the database is missing or unreadable). For **Claude Code** (CLI, VS Code, Claude Desktop Code tab) and **Codex** (CLI, ChatGPT/Codex app), *Settings → AI Agents* includes one-click **Copy Setup Prompt** buttons that copy a prompt for the agent to wire its official hooks to `coffinate hook <claude|codex>` — silent, fast, zero polling, automatic crash release, and respects `Turn Off`.
- **Triggers**: app, displays, USB, Bluetooth, battery, power adapter, Wi-Fi, sound output, volumes, processor, idle time, schedule. A trigger can have several conditions, which must all hold.
- **While it keeps the Mac awake**: starts the screen saver, locks the screen or moves the pointer after inactivity, if asked.
- **Drive Alive**: writes a few bytes to the drives you choose so they don't spin down.
- A system-wide shortcut, notifications and open/close sounds, AppleScript (open Coffinate in Script Editor's library for the commands), opening at login.

Turn Off ends everything. Any AI app or trigger that was keeping the Mac awake counts again only once it has stopped and started anew.

The settings are in `~/Library/Application Support/Coffinate/settings.json`.

## Terminal

```
coffinate on            # a session of the usual length; also 2h, 90 (minutes), 18:30, forever
coffinate off
coffinate status        # or status --json
coffinate hold NAME [--for 2h]      # beside your session, which it never ends
coffinate release NAME
coffinate hook claude | codex       # official CLI agent hook handler (reads stdin, exits 0 silently)
coffinate -- make                   # awake until make ends; the exit code is make's
```

`on` and `hold` open the app if it isn't running. `--` then uses macOS's `caffeinate` instead, so it always works. Holds and commands let the display sleep, and stop counting on a low battery.

## Lid closed

macOS stays awake with its lid closed only if all sleep is turned off with `pmset disablesleep`, which takes an administrator. `lid/setup.sh` allows your account exactly that command, on and off, without a password, and says so before it asks for yours. `lid/setup.sh --remove` undoes it.

That setting outlives the app, so a second process, the guard, runs while it is on. If Coffinate quits, crashes or stops answering, the guard turns sleep back on within a minute, and puts the Mac to sleep if the lid is closed. launchd starts the guard again if it dies, and at login, which covers a power cut.

With the lid closed the Mac cools worse. Coffinate lets it sleep when macOS reports serious heat, until it has cooled down and been opened, and below 20% battery. Don't put it in a bag while it is awake.

## How it is made

`src/core` has the rules and touches nothing outside its arguments; `src/mac` talks to macOS; `src/app` joins the two. macOS announces most of what triggers watch, so at rest the app does nothing. It looks for itself only at processor load, idle time, a growing file, and T3 Code / OpenCode while they work (once a minute).

T3 Code's and OpenCode's states are read from their own databases, read-only: a count of active threads or sessions, never titles or messages. Their formats may change; then the menu says that the state can't be read, and Coffinate stops keeping the Mac awake for that database (OpenCode falls back to its Desktop assertion only when the database is missing or unreadable). Official CLI agent hooks (`coffinate hook`) read only lifecycle event metadata from stdin, bind to the agent's process PID so crashes release immediately, and never store prompts or outputs.

## Releases

`./release.sh <version>` syncs the version across `package.blood`, `src/core/version.blood`, and `app/Info.plist`, runs `blood test`, builds and verifies `build/Coffinate.app`, packages `build/Coffinate-v<version>-arm64.zip` with `ditto` + `.sha256`, tags and publishes the GitHub Release, and updates `Casks/coffinate.rb` in `diegobit/homebrew-tap`. Pass `--no-publish` to build and package locally only.

## Tests

```
blood test                               # the rules, with a made-up clock and made-up sensors
./build.sh build/test/Coffinate.app
test/settings.sh; test/terminal.sh; test/t3.sh; test/ai.sh; test/sessions.sh; test/triggers.sh; test/extras.sh
```

The scripts run a second instance with its own settings, against real power assertions. Nothing shows on the screen, and locking, sleeping and moving the pointer are only logged. `test/puppet.m`, the one Objective-C file, works its menu and dialogs; it isn't part of the app.

Left out on purpose: Cisco VPN, DNS and IP triggers, custom icons, statistics.
