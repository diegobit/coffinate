<p align="center">
  <img src="assets/banner.jpg" alt="Coffinate — You sleep. They ship. Written in Blood." width="760">
</p>

# Coffinate ⚰️

**Your Mac sleeps when your agents do and wakes up for scheduled tasks.**

Think `caffeinate` or Amphetamine for coding agents. Coffinate keeps your Mac awake while **T3 Code**, **OpenCode**, **Claude Code**, or **Codex** is working. The little coffin in your menu bar closes when your Mac can sleep again.

Plug in your Mac and enable [Night Shift](#night-shift-experimental) to wake it two minutes before a scheduled local **T3 Code** or **Codex Desktop** task.

All detection runs locally. No network requests, no telemetry.

Written in 🩸 [BLOOD](https://github.com/anomalyco/blood).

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

## Smart Sleep

Open **Settings → AI Agents**. Coffinate watches T3 Code and OpenCode through local, read-only SQLite queries. It uses file notifications while idle and checks periodically during work. It never needs a chat title, message or task prompt.

For Claude Code and Codex, move the app to its permanent location and click **Connect**. Coffinate adds lifecycle commands to `~/.claude/settings.json` or `~/.codex/hooks.json`. It preserves other settings and hooks, follows symlinks, and reformats the JSON. Restart the agent and review any trust prompt. **Configured** means the entries are present. **Repair** updates old entries. **Disconnect** removes Coffinate’s commands. Silent turns expire after four hours without an event. A subsequent tool or model event can resume tracking.

Under **Advanced 🦇**, all three options are off by default.

- **Wake for scheduled T3 Code and Codex tasks** enables Night Shift. Approve the one-time setup, leave Coffinate and the scheduling app running and connect the power adapter. The menu shows the next scheduled wake. `coffinate status --json` exposes it as `next_wake` in Unix seconds, or zero when none is scheduled.
- **Put Mac to sleep after agents finish if you’re away** asks macOS to sleep when the last agent finishes and the grace period expires. Set the delay in **Keep awake after work finishes** (5 minutes by default).
- **Allow up to 30 minutes for remote approvals** keeps the Mac reachable when T3 or a connected CLI reports a pending request. Repeated observations of the same wait do not restart the clock. A fresh work signal resumes normal protection. OpenCode reports activity only.

### Sleep after work

With the lid open, Coffinate normally releases its keep-awake request and leaves sleep timing to macOS. With the new option enabled, it checks once at the end of the grace period. Your session must be locked or all displays asleep, with no keyboard or pointer activity during the delay and at least one minute of inactivity even if the delay is zero.

Coffinate skips the request if another agent is busy, an approval is pending, a session, hold or trigger is active, or another app is preventing sleep. It also checks for imminent local jobs, even with Night Shift off. If a check fails, Coffinate drops that attempt. New work starts a fresh cycle. **Turn Off** cancels a pending request.

This option needs no additional helper. [Closed-lid mode](#lid-closed-setup) still handles sleep separately.

### Night Shift (experimental)

Coffinate asks macOS for one wake two minutes before the earliest local task. Within three minutes of a start it keeps the system awake with the display free to sleep. Each start stays protected until five minutes after its scheduled time. An unrelated session cannot end that window early. Normal agent tracking keeps longer work awake. Connect Codex hooks for work that extends beyond that window.

T3 detection must be enabled for T3 schedules. Codex Desktop uses the local automation database. Webhooks without a next run and cloud-only tasks do not trigger wakes. The database formats are private and may change. Schedule changes take effect when Coffinate next reads them while awake. It cannot observe changes while asleep, so unplugging a sleeping Mac may still leave one wake pending. Wake requests are best effort, especially with a closed lid. They do not boot a powered-off Mac, unlock a session or start an agent.

The native wake helper lives in `/Library/PrivilegedHelperTools/com.diegobit.coffinate.wake`. A dedicated sudoers rule lets your account call it with a Unix timestamp or zero to cancel. It only manages Coffinate’s own one-shot wake. Disabling Night Shift or quitting normally cancels the request. A crash can leave one pending wake.

## Everyday controls

- **One-click daily sessions.** Right-click the coffin icon to toggle your default session (2 hours, display on, stops below 10% battery), or pick a duration, clock time, running app, or active download.
- **Closed-lid mode.** Set it up separately in **Settings → Sessions**. A `launchd` guard turns sleep back on within a minute if the app quits or crashes, and Coffinate always yields below 20% battery or under serious heat.
- **Triggers & Drive Alive.** Automatic rules (apps, displays, USB, Bluetooth, Wi-Fi, audio, battery, power, volumes, CPU, idle time, schedule) with an inline editor, plus periodic writes to keep external drives from spinning down.
- **Sound on your terms.** Manual changes play the selected sound. Enable *Play sounds for automatic changes* in Settings → General to hear agents, triggers and timers too. The open and closed icons use the same menu bar width.
- **Native & unobtrusive.** Slim menu with *Quick Settings*, a native 5-tab Settings window (`⌘,`), global shortcut, themed open/close sounds, and AppleScript.

*Turn Off* ends current holds and mutes active work. Future scheduled tasks are still eligible. Disable Night Shift to cancel future wakes. Settings live in `~/Library/Application Support/Coffinate/settings.json`.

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

Choose **Settings → Sessions → Set Up** and approve the administrator prompt. The terminal alternative and removal command are below.

```bash
/Applications/Coffinate.app/Contents/Resources/setup.sh          # install
/Applications/Coffinate.app/Contents/Resources/setup.sh --remove # remove both lid and wake helpers
```

It installs a narrow `sudoers` rule for `pmset -a disablesleep 0|1` and the `launchd` safety guard. Don't put an awake laptop in a bag.

<details>
<summary><strong>Build from source, tests &amp; releases</strong></summary>

Needs Blood 0.0.28 and Xcode Command Line Tools.

```bash
./build.sh                                # build build/Coffinate.app
blood test                                # pure unit tests (mock clock & sensors)
./build.sh build/test/Coffinate.app
test/settings.sh
test/terminal.sh
test/t3.sh
test/ai.sh
test/smart.sh                             # simulated AC and wake events, requires jq
test/sessions.sh
test/triggers.sh
test/extras.sh
./release.sh 0.4.0 --no-publish           # local ZIP and SHA-256
./release.sh 0.4.0                        # tag, GitHub Release & Homebrew tap update
```

Local builds use ad-hoc signing. For distribution, set `COFFINATE_SIGN_IDENTITY` to a Developer ID Application identity and `COFFINATE_NOTARY_PROFILE` to a stored notarytool keychain profile. The build signs both helpers and the app, submits the bundle and staples the ticket. Leave both unset for the test bundle so the UI test harness can load.

Before relying on unattended wakes, validate on the intended Mac. Schedule a harmless local task ten minutes ahead, confirm the matching owner in `pmset -g sched`, reschedule and cancel it, and verify other apps’ events remain intact. Repeat with the Mac asleep on AC and confirm the task actually ran in the agent. Test the open and closed lid separately on a ventilated desk.

`src/core` holds pure rules, `src/mac` talks to macOS via direct FFI, and `src/app` connects them. Deliberately left out: Cisco VPN/DNS/IP triggers, custom icons, statistics.

</details>

## License

[MIT](LICENSE) © 2026 Diego Giorgini
