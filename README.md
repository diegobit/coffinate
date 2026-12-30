# Coffinate

Keeps your Mac awake from the menu bar. Coffin + `caffeinate`: lid open, awake; lid closed, asleep.

Written in [Blood](https://github.com/anomalyco/blood). The app has no Objective-C of its own; a small test helper does. Work in progress; the first stage below works.

## Build

Needs Blood 0.0.28 and the Xcode command line tools.

```
./build.sh                    # makes build/Coffinate.app
open build/Coffinate.app
BLOOD_TOOLCHAIN=0.0.28 blood test
```

`test/drive.sh` works a test instance of the app from the terminal without showing anything on the screen.

## Planned

1. **Everyday sessions**: indefinitely, for a while (2 hours is the default), or until a set time; extend; display sleep and screen saver on or off; end on low battery or when unplugged; hot key; time left in the menu bar; launch at login.
2. **Terminal**: `coffinate on 2h`, `off`, `status`, and `coffinate -- make` to stay awake until a command ends.
3. **T3 Code**: awake while T3 Code has threads running on this Mac.
4. **More sessions**: while an app is open or a file downloads; lock the screen or move the pointer after inactivity; lid closed.
5. **Triggers**: app, displays, USB, Bluetooth, battery, power adapter, Wi-Fi, audio output, volumes, CPU, idle time, schedule.
6. **Drive Alive**, notifications and AppleScript.

Left out on purpose: Cisco VPN, DNS and IP triggers, custom icons and sounds, statistics.
