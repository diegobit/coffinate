# Coffinate

Keeps your Mac awake from the menu bar. Coffin + `caffeinate`: lid open, awake; lid closed, asleep.

Written in [Blood](https://github.com/anomalyco/blood). The app has no Objective-C of its own; a small test helper does. Work in progress; the first stage below works.

## Build

Needs Blood 0.0.28 and the Xcode command line tools.

```
./build.sh                    # makes build/Coffinate.app
open build/Coffinate.app
```

## Terminal

Put the command on your path once: `ln -s "$PWD/build/Coffinate.app/Contents/MacOS/coffinate" ~/.local/bin/`

```
coffinate on            # a session of the default length; also 2h, 90 (minutes), 18:30, forever
coffinate off
coffinate status        # or status --json
coffinate hold build --for 30m      # beside your session, which it never ends
coffinate release build
coffinate -- make       # awake until make ends; the exit code is make's
```

`on` and `hold` open the app if it isn't running. `--` then uses macOS's `caffeinate` instead, so it always works. Holds and commands keep the Mac awake but let the display sleep, and stop counting on a low battery.

## Tests

`blood test` runs the rules with a made-up clock and made-up sensors. `./build.sh build/test/Coffinate.app && test/terminal.sh` checks the commands against real power assertions. `test/drive.sh` works a test instance of the app from the terminal without showing anything on the screen.

## Planned

1. **Everyday sessions**: indefinitely, for a while (2 hours is the default), or until a set time; extend; display sleep and screen saver on or off; end on low battery or when unplugged; hot key; time left in the menu bar; launch at login.
2. **Terminal**: `coffinate on 2h`, `off`, `status`, and `coffinate -- make` to stay awake until a command ends.
3. **T3 Code**: awake while T3 Code has threads running on this Mac.
4. **More sessions**: while an app is open or a file downloads; lock the screen or move the pointer after inactivity; lid closed.
5. **Triggers**: app, displays, USB, Bluetooth, battery, power adapter, Wi-Fi, audio output, volumes, CPU, idle time, schedule.
6. **Drive Alive**, notifications and AppleScript.

Left out on purpose: Cisco VPN, DNS and IP triggers, custom icons and sounds, statistics.
