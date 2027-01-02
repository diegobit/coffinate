<p align="center">
  <img src="assets/banner.jpg" alt="Coffinate — You sleep. They ship. Written in Blood." width="760">
  <br>
  <a href="https://www.youtube.com/watch?v=ssH0FxYSnMk">Promo video</a> · <a href="promo/">Source code in promo/</a>
</p>

# Coffinate ⚰️

**Your Mac sleeps when your agents do and wakes up for scheduled tasks.**

Think `caffeinate` or Amphetamine for coding agents. Coffinate keeps your Mac awake while **T3 Code**, **OpenCode**, **Claude Code**, or **Codex** is working.

Enable [Night Shift](#night-shift-experimental) to wake your Mac two minutes before a scheduled local agent task. Optionally also with lid closed and on battery!

Written in 🩸 [BLOOD](https://github.com/anomalyco/blood).

## Quickstart

Install from [Releases](https://github.com/diegobit/coffinate/releases) or with [Homebrew](https://github.com/diegobit/coffinate#homebrew) (app not notarized, so you'll have to go to privacy settings or lift quarantine manually). 

Make sure to go to settings and enable the [advanced features](https://github.com/diegobit/coffinate#sleep-after-work); by default they are off to avoid being "invasive".

<p align="center">A screenshot of the app watching T3 Code:</p>
<p align="center">
  <img src="assets/menu-bar.png" alt="Coffinate is watching T3 Code. The Mac can sleep normally until the next wake at 08:58." width="392">
</p>

# "The Slop Line"

Everything below this was written by my LLMs, not me.

## Install

Requires **macOS 14.4 or newer** on Apple silicon (`arm64`). Homebrew checks the major Sonoma version. On 14.0–14.3, update macOS before installing or upgrading Coffinate.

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

Open **Settings → AI Agents → Agent Connections**.

- **Automatic Detection** watches **T3 Code** and **OpenCode** by default.
- For **Claude Code** or **Codex**, move Coffinate to `/Applications` and click **Connect** next to your agent under **Terminal Agent Hooks**. Restart the agent and review any trust prompt.

### Sleep after work

When you're using your Mac, Coffinate releases the agent's hold as soon as it detects that work has ended. T3 Code and OpenCode are checked about every five seconds during work. Other agents, manual sessions and triggers keep their own holds.

If your Mac is locked, all displays are asleep, or the lid is closed without an external display, Coffinate waits **1 minute** by default. The menu shows the time left when this delay is the only thing keeping the Mac awake. Returning to an unlocked Mac with a lit display cancels the delay and any pending sleep request. **Keep awake after any agent finishes while you’re away** controls the delay for both scheduled and ordinary work. Updates preserve your saved delay.

Under **Night Shift 🦇**, check **Put Mac to sleep after agents finish if you’re away**. Then lock your Mac or let the displays go to sleep. If you use your Mac during the delay or another app needs it awake, Coffinate skips sleep for that run.

<p align="center">
  <img src="assets/advanced.png" alt="Night Shift with scheduled wakes, sleep after work and remote approvals enabled. Also wake on battery is unchecked." width="560">
</p>

*Sleep after work and remote approvals work even when scheduled wakes are off.* [View all AI Agents settings](assets/smart-sleep.png)

**Turn Off** pauses each T3 run currently working, including later approvals and resumptions of that run. If a run is already waiting, Turn Off dismisses just that approval. A new run can keep the Mac awake immediately, even in the same thread. Select the paused T3 menu item to resume tracking. These choices last for the current Coffinate process. Older T3 databases without run IDs use a single pause until all work stops.

For remote work, **Allow up to 30 minutes for remote approvals** keeps your Mac reachable while T3 Code, Claude Code or Codex waits for your response.

<details>
<summary>When does Coffinate skip sleep?</summary>

With the lid open, Coffinate checks once at the end of the delay. Your session must be locked or all displays asleep. There must be no keyboard or pointer activity during the delay and at least one minute of inactivity, even if the delay is zero.

Coffinate skips sleep if another agent is busy, an approval is pending, a session, hold or trigger is active, or another app is preventing sleep. It also checks for imminent local jobs, even with Night Shift off. New work starts a fresh cycle. **Turn Off** cancels a pending request.

Sleep after work needs no additional helper. [Closed-lid mode](#lid-closed-setup) handles sleep separately.

</details>

<details>
<summary>How agent detection and hooks work</summary>

Coffinate watches T3 Code and OpenCode through local, read-only SQLite queries. It uses file notifications while idle and checks periodically during work. It never needs a chat title, message or task prompt.

**Connect** adds lifecycle commands to `~/.claude/settings.json` or `~/.codex/hooks.json`. Coffinate preserves other settings and hooks, follows symlinks, and reformats the JSON. **Configured** means the entries are present. **Repair** updates old entries. **Disconnect** removes Coffinate’s commands. Silent turns expire after four hours without an event. A subsequent tool or model event can resume tracking.

For remote approvals, repeated observations of the same wait do not restart the 30-minute clock. A fresh work signal resumes normal protection. OpenCode reports activity only.

</details>

### Night Shift (experimental)

Schedule a local T3 Code or Codex Desktop task for **2:00 AM** and Coffinate asks macOS to wake at **1:58 AM**. Pair this with [Sleep after work](#sleep-after-work) so your Mac can go back to sleep when the agent finishes.

1. In **Settings → AI Agents → Night Shift 🦇**, enable **Wake for scheduled T3 Code and Codex tasks** and approve the one-time setup.
2. Leave both Coffinate and the scheduling app running. Keep T3 Code detection on for T3 tasks. For Codex, click **Connect** so longer tasks stay protected.
3. Check the next wake time in the Coffinate menu before you leave.

Keep your Mac plugged in by default. Once Night Shift is set up, open the **Night Shift** submenu in the menu bar to toggle scheduled wakes, **Sleep After Agents Finish**, or **Wake on Battery**:

- **Off** keeps scheduled wakes on AC power only. This is the default, including after an upgrade.
- **Next Time I Unplug** (shown as **Until I Plug Back In** while on battery) covers one stretch on battery. It returns to **Off** when Coffinate sees the adapter reconnect or when you quit the app.
- **Always** saves the same preference as checking **Also wake on battery** in AI Agents.

The top status block in the menu shows both the next wake time and whether it will also wake on battery—or why an upcoming task won't wake the Mac (for example, unplugged, below your battery limit, or too hot).

Overnight tasks can drain the battery. Coffinate respects **Settings → Sessions → On battery**, including **Never on battery** and the charge limit you choose. It also skips scheduling when the Mac gets hot.

Wakes are best effort, especially on battery or with a closed lid. They do not boot a powered-off Mac, unlock a session or start an agent.

<details>
<summary>How scheduling and the wake helper work</summary>

Coffinate requests one wake for the earliest local task. Run `coffinate status --json` to see `next_wake` in Unix seconds, or zero when none is scheduled.

Within three minutes of a start, Coffinate keeps the system awake with the display free to sleep. Once it recognizes the scheduled T3 run or a matching Codex automation hook, normal agent tracking takes over. If the task fails to start or the scheduler provides no confirmation, startup protection expires one minute after the scheduled time. Any active agent still keeps the Mac awake. The two delays never stack.

Codex Desktop uses the local automation database. Webhooks without a next run and cloud-only tasks do not trigger wakes. The database formats are private and may change. Coffinate checks schedules and power while awake. A wake can remain pending if you unplug a sleeping Mac, and Coffinate can miss a reconnect if you unplug again before it wakes.

The native wake helper lives in `/Library/PrivilegedHelperTools/com.diegobit.coffinate.wake`. A dedicated sudoers rule lets your account call it with a Unix timestamp or zero to cancel. It only manages Coffinate’s own one-shot wake. Disabling Night Shift or quitting normally cancels the request. A crash can leave one pending wake.

</details>

## Everyday controls

- **One-click daily sessions.** Right-click the coffin icon to toggle your default session (2 hours, display on, stops below 10% battery), or pick a duration, clock time, running app, or active download.
- **Closed-lid mode.** Set it up separately in **Settings → Sessions**. With the lid open, Coffinate prevents idle sleep and you can still choose Sleep from the Apple menu. Closing the lid without an active external display switches to system-wide protection while work or its countdown is active. Opening the lid restores manual sleep immediately. If the last hold ends with the lid still shut, Coffinate restores sleep and asks macOS to sleep. A `launchd` guard restores sleep if the app crashes. Closed-lid mode follows **On battery** (down to 10% by default). Serious heat always disables closed-lid protection.
- **Triggers & Drive Alive.** Automatic rules (apps, displays, USB, Bluetooth, Wi-Fi, audio, battery, power, volumes, CPU, idle time, schedule) with an inline editor, plus periodic writes to keep external drives from spinning down.
- **Sound on your terms.** Manual changes play the selected sound. Enable *Play sounds for automatic changes* in Settings → General to hear agents, triggers and timers too. The open and closed icons use the same menu bar width.
- **Native & unobtrusive.** Slim menu with *Quick Settings*, a native 5-tab Settings window (`⌘,`), global shortcut, themed open/close sounds, and AppleScript.

*Turn Off* ends current holds and mutes active work. Future scheduled tasks are still eligible. Disable Night Shift to cancel future wakes. Settings live in `~/Library/Application Support/Coffinate/settings.json`.

## Terminal

The menu and `coffinate status` show the active protection. In `coffinate status --json`, `protection` is `off`, `soft` (idle sleep blocked), or `hard` (system sleep disabled). The `lid` flag is true while Coffinate can verify its hard block. A failed restore can therefore leave `awake` and `lid` true after Turn Off. Check `problems` even if `protection` is `off`, especially if macOS cannot report the sleep setting.

After a wake, Coffinate allows up to five seconds for the closed-lid guard to start. It waits in the background and only disables sleep after verifying the guard. Retries reuse a guard that is still starting. For troubleshooting, `~/Library/Application Support/Coffinate/lid-guard.log` records each start attempt's Unix timestamp, outcome and duration in milliseconds. The log starts over at about 8 KiB.

`coffinate off` exits with code 1 if recovery fails or is still pending after the short wait. Check `coffinate status --json` for updates. Coffinate retries in the background and checks again on launch. Use **Settings → Sessions → Set Up** to repair authorization. Leave the app, guard and `lid-awake` file in place until recovery completes. The sleep switch is system-wide. Coffinate leaves a pre-existing block alone, but macOS cannot identify a second owner that sets the switch during a Coffinate hold.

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
```

It installs a narrow `sudoers` rule for `pmset -a disablesleep 0|1` and the `launchd` safety guard. Don't put an awake laptop in a bag.

### Uninstall

1. In **Settings → AI Agents**, click **Disconnect** for Claude Code and Codex if connected. Restart those agents to reload their hooks.
2. Disable Night Shift and closed-lid mode. Choose **Turn Off**, check for recovery errors, then quit Coffinate.
3. If you installed either helper, run `/Applications/Coffinate.app/Contents/Resources/setup.sh --remove` as your usual user. If it fails, keep the app installed, resolve the reported problem and retry.
4. Run `brew uninstall --cask coffinate` or remove the app manually. Homebrew leaves hook files, helper configuration and recovery data alone. Adding `--zap` removes only `settings.json`. After successful helper removal, you can delete `~/Library/Application Support/Coffinate` to discard the remaining local files.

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
test/smart.sh                             # simulated AC, battery and wake events, requires jq
test/sessions.sh
test/helpers.sh                           # mocked helper setup and removal
test/socket.sh                            # delayed clients and interrupted reads
test/triggers.sh
test/extras.sh
./release.sh 0.5.3 --no-publish           # updates source versions, builds ZIP, SHA-256 and local cask
```

Local builds use ad-hoc signing. For distribution, set `COFFINATE_SIGN_IDENTITY` to a Developer ID Application identity and `COFFINATE_NOTARY_PROFILE` to a stored notarytool keychain profile. The build signs both helpers and the app, submits the bundle and staples the ticket. Leave both unset for the test bundle so the UI test harness can load.

Before relying on unattended wakes, validate on the intended Mac. Schedule a harmless local task ten minutes ahead, confirm the matching owner in `pmset -g sched`, reschedule and cancel it, and verify other apps’ events remain intact. Repeat with the Mac asleep on AC and, if enabled, on battery. Confirm the task actually ran in the agent. Test the open and closed lid separately on a ventilated desk.

`src/core` holds pure rules, `src/mac` talks to macOS via direct FFI, and `src/app` connects them. Deliberately left out: Cisco VPN/DNS/IP triggers, custom icons, statistics.

</details>

## License

[MIT](LICENSE) © 2026 Diego Giorgini
