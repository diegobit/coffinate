<p align="center">
  <img src="assets/banner.jpg" alt="Coffinate — Keep your agents alive. Written in Blood." width="760">
</p>

# Coffinate 🩸⚰️

**Keep your Mac awake while your coding agents work. Then let it sleep.**
A tiny macOS menu bar app written in [Blood](https://github.com/anomalyco/blood) that automatically tracks **T3 Code**, **OpenCode**, **Claude Code**, and **Codex**, alongside timed sessions, triggers, and closed-lid mode.

*Coffin + `caffeinate`: lid open, awake; lid closed, it may sleep.* No network, no telemetry, ~0% CPU at rest.

## Install

Requires macOS 14 (Sonoma) or newer on Apple Silicon (`arm64`).

### Homebrew

```bash
brew tap diegobit/tap
brew trust --cask diegobit/tap/coffinate   # Homebrew 7+
brew install --cask diegobit/tap/coffinate
```

Installs `Coffinate.app` and puts `coffinate` in your `PATH`.

### GitHub Releases

Download `Coffinate-vX.Y.Z-arm64.zip` from [Releases](https://github.com/diegobit/coffinate/releases), unzip, and drag `Coffinate.app` to `/Applications`.

> **First launch:** Coffinate is ad-hoc signed (not notarized). If macOS Gatekeeper blocks it, clear quarantine once:
> ```bash
> xattr -cr /Applications/Coffinate.app
> ```
> After an update, macOS re-asks for optional permissions (Accessibility, Location, Bluetooth) if you use pointer movement, Wi-Fi, or Bluetooth triggers.

## Why Coffinate

- **Coding agents first.** Watches **T3 Code** and **OpenCode** directly via read-only SQLite counts (never reads chat titles or messages; uses `kqueue` file watches instead of polling). For **Claude Code** and **Codex**, open **Settings → AI Agents** and copy a one-click hook setup prompt wired to `coffinate hook`. When an agent waits for your answer, your Mac is free to sleep.
- **One-click daily sessions.** Right-click the coffin icon to toggle your default session (2 hours, display on, stops below 10% battery), or pick a duration, clock time, running app, or active download.
- **Closed-lid mode.** Enabled by default once you run `lid/setup.sh`. A `launchd` guard turns sleep back on within a minute if the app quits or crashes, and Coffinate always yields below 20% battery or under serious heat.
- **Triggers & Drive Alive.** Automatic rules (apps, displays, USB, Bluetooth, Wi-Fi, audio, battery, power, volumes, CPU, idle time, schedule) with an inline editor, plus periodic writes to keep external drives from spinning down.
- **Native & unobtrusive.** Slim menu with *Quick Settings*, a native 5-tab Settings window (`⌘,`), global shortcut, themed open/close sounds, and AppleScript.

*Turn Off* ends everything; any active agent or trigger starts counting again only after it finishes and begins anew. Settings live in `~/Library/Application Support/Coffinate/settings.json`.

## Terminal

```bash
coffinate on [2h | 45m | 18:30 | forever]
coffinate off
coffinate status [--json]
coffinate hold build --for 2h        # independent hold; never ends your session
coffinate release build
coffinate hook claude | codex        # official CLI hook handler (silent, exits 0)
coffinate -- make                    # stay awake until command exits (falls back to caffeinate)
```

## Lid closed setup

macOS only stays awake with the lid closed via `pmset disablesleep`, which requires admin permission once:

```bash
/Applications/Coffinate.app/Contents/Resources/setup.sh          # install
/Applications/Coffinate.app/Contents/Resources/setup.sh --remove # uninstall
```

It installs a narrow `sudoers` rule for `pmset -a disablesleep 0|1` and the `launchd` safety guard. Don't put an awake laptop in a bag.

<details>
<summary><strong>Build from source, tests &amp; releases</strong></summary>

Needs Blood 0.0.28 and Xcode Command Line Tools.

```bash
./build.sh                                # build build/Coffinate.app
blood test                                # pure unit tests (mock clock & sensors)
./build.sh build/test/Coffinate.app
test/settings.sh; test/terminal.sh; test/t3.sh; test/ai.sh; test/sessions.sh; test/triggers.sh; test/extras.sh
./release.sh 0.2.0                        # tag, GitHub Release & Homebrew tap update
```

`src/core` holds pure rules, `src/mac` talks to macOS via direct FFI, and `src/app` connects them. Deliberately left out: Cisco VPN/DNS/IP triggers, custom icons, statistics.

</details>
