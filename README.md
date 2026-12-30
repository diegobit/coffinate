# Coffinate

Keeps your Mac awake from the menu bar. Coffin + `caffeinate`: lid open, awake; lid closed, it may sleep.

Written in [Blood](https://github.com/anomalyco/blood). No network, no telemetry, no updates by itself.

## Install

Needs macOS 14, Blood 0.0.28 and the Xcode command line tools.

```
./build.sh                                  # makes build/Coffinate.app
cp -R build/Coffinate.app /Applications/
ln -s /Applications/Coffinate.app/Contents/MacOS/coffinate ~/.local/bin/    # for the terminal
```

The signature is ad hoc, so macOS asks for the Accessibility, Location and Bluetooth permissions again after every build. Only pointer movement, Wi-Fi triggers and Bluetooth triggers need them.

## What it does

- **Sessions**: until turned off, for a while, until a time, while an app is open, while a file downloads. The usual one is 2 hours with the display on, and it ends below 10% battery.
- **AI apps (T3 Code, OpenCode, Claude Desktop, ChatGPT, GitHub Copilot, Cursor, Antigravity)**: awake while they are working, and 5 minutes after, with an individual toggle for each under *Stay Awake While Working*. T3 Code and OpenCode are read directly from their local SQLite databases (read-only: counts only, never titles, messages or secrets, with `EVFILT_VNODE` WAL watches for 0% CPU at rest; OpenCode also falls back to its Desktop power assertion). Claude Desktop, ChatGPT, GitHub Copilot (VS Code / Insiders), Cursor and Antigravity (App / IDE) are watched via macOS's public IOKit power assertions (`IOPMCopyAssertionsByProcess`) only while those apps are running (in ChatGPT turn on *Prevent sleep while running* in Settings → General; in Antigravity turn on *Prevent sleep* in Settings → Preferences → General; Claude Desktop and VS Code Copilot enable keep-awake while working by default).
- **Triggers**: app, displays, USB, Bluetooth, battery, power adapter, Wi-Fi, sound output, volumes, processor, idle time, schedule. A trigger can have several conditions, which must all hold.
- **While it keeps the Mac awake**: starts the screen saver, locks the screen or moves the pointer after inactivity, if asked.
- **Drive Alive**: writes a few bytes to the drives you choose so they don't spin down.
- A system-wide shortcut, notifications with a system sound, AppleScript (open Coffinate in Script Editor's library for the commands), opening at login.

Turn Off ends everything. Any AI app or trigger that was keeping the Mac awake counts again only once it has stopped and started anew.

The settings are in `~/Library/Application Support/Coffinate/settings.json`.

## Terminal

```
coffinate on            # a session of the usual length; also 2h, 90 (minutes), 18:30, forever
coffinate off
coffinate status        # or status --json
coffinate hold build --for 30m      # beside your session, which it never ends
coffinate release build
coffinate -- make       # awake until make ends; the exit code is make's
```

`on` and `hold` open the app if it isn't running. `--` then uses macOS's `caffeinate` instead, so it always works. Holds and commands let the display sleep, and stop counting on a low battery.

## Lid closed

macOS stays awake with its lid closed only if all sleep is turned off with `pmset disablesleep`, which takes an administrator. `lid/setup.sh` allows your account exactly that command, on and off, without a password, and says so before it asks for yours. `lid/setup.sh --remove` undoes it.

That setting outlives the app, so a second process, the guard, runs while it is on. If Coffinate quits, crashes or stops answering, the guard turns sleep back on within a minute, and puts the Mac to sleep if the lid is closed. launchd starts the guard again if it dies, and at login, which covers a power cut.

With the lid closed the Mac cools worse. Coffinate lets it sleep when macOS reports serious heat, until it has cooled down and been opened, and below 20% battery. Don't put it in a bag while it is awake.

## How it is made

`src/core` has the rules and touches nothing outside its arguments; `src/mac` talks to macOS; `src/app` joins the two. macOS announces most of what triggers watch, so at rest the app does nothing. It looks for itself only at processor load, idle time, a growing file, T3 Code and OpenCode while they work (once a minute), and macOS power assertions while a watched AI desktop app is running.

T3 Code's and OpenCode's states are read from their own databases, read-only: a count of active threads or sessions, never titles, messages or credentials. Their formats may change; then the menu says that the state can't be read, and Coffinate stops keeping the Mac awake for that database (OpenCode falls back to its Desktop assertion when available). Claude Desktop, ChatGPT, GitHub Copilot, Cursor and Antigravity use only Apple's public `IOPMCopyAssertionsByProcess` API, with no internal files or schemas.

## Tests

```
blood test                               # the rules, with a made-up clock and made-up sensors
./build.sh build/test/Coffinate.app
test/terminal.sh; test/t3.sh; test/ai.sh; test/sessions.sh; test/triggers.sh; test/extras.sh
```

The scripts run a second instance with its own settings, against real power assertions. Nothing shows on the screen, and locking, sleeping and moving the pointer are only logged. `test/puppet.m`, the one Objective-C file, works its menu and dialogs; it isn't part of the app.

Left out on purpose: Cisco VPN, DNS and IP triggers, custom icons and sounds, statistics.
