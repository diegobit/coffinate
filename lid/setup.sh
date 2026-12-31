#!/bin/bash
# Lets Coffinate keep this Mac awake with its lid closed. Run it as yourself; it asks for an
# administrator's password for the one thing that needs it.
#
#   setup.sh             set up for the Coffinate.app this script is in or beside
#   setup.sh APP         set up for another copy
#   setup.sh --remove    undo everything
#
# What it changes:
# 1. /etc/sudoers.d/coffinate lets your account run exactly these two commands without a password:
#      /usr/bin/pmset -a disablesleep 1     (never sleep, not even with the lid closed)
#      /usr/bin/pmset -a disablesleep 0     (back to normal)
#    Any program running as you can then do the same. It can do nothing else as root.
# 2. ~/Library/LaunchAgents/com.diegobit.coffinate.lid.plist starts the guard: a process that runs
#    only while the lid mode is on, and turns sleep back on if Coffinate quits, crashes or hangs.
#    It also starts at login, to clean up after a power cut, and ends at once if there's nothing to do.
set -euo pipefail
label=com.diegobit.coffinate.lid
rule=/etc/sudoers.d/coffinate
agent=$HOME/Library/LaunchAgents/$label.plist
me=$(id -un)
[ "$(id -u)" != 0 ] || { echo "Run this as yourself, not as root." >&2; exit 1; }

if [ "${1:-}" = --remove ]; then
  launchctl bootout "gui/$(id -u)/$label" 2>/dev/null || true
  rm -f "$agent"
  sudo /usr/bin/pmset -a disablesleep 0
  sudo rm -f "$rule"
  tool=/Library/PrivilegedHelperTools/com.diegobit.coffinate.wake
  if [[ -x "$tool" ]]; then sudo "$tool" 0 || echo "A scheduled wake may still be pending." >&2; fi
  sudo rm -f /etc/sudoers.d/coffinate-wake "$tool"
  echo "Removed. The Mac sleeps normally with its lid closed."
  exit
fi

here=$(cd "$(dirname "$0")" && pwd)
app=${1:-}
if [[ $app == --guard-only ]]; then app="$here/../.."; fi
if [ -z "$app" ]; then
  case $here in */Coffinate.app/Contents/Resources) app=${here%/Contents/Resources} ;; *) app=$here/../build/Coffinate.app ;; esac
fi
app=$(cd "$app" && pwd)
[ -x "$app/Contents/MacOS/coffinate" ] || { echo "No Coffinate in $app" >&2; exit 1; }

if [[ ${1:-} != --guard-only ]]; then
new=$(mktemp)
trap 'rm -f "$new"' EXIT
echo "$me ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 0, /usr/bin/pmset -a disablesleep 1" >"$new"
/usr/sbin/visudo -cqf "$new"
sudo install -o root -g wheel -m 0440 "$new" "$rule"
fi

mkdir -p "$(dirname "$agent")"
launchctl bootout "gui/$(id -u)/$label" 2>/dev/null || true
rm -f "$agent"
/usr/libexec/PlistBuddy >/dev/null \
  -c "Add :Label string $label" \
  -c "Add :ProgramArguments array" \
  -c "Add :ProgramArguments:0 string $app/Contents/MacOS/coffinate" \
  -c "Add :ProgramArguments:1 string lid-guard" \
  -c "Add :RunAtLoad bool true" \
  -c "Add :KeepAlive dict" \
  -c "Add :KeepAlive:SuccessfulExit bool false" \
  -c "Add :EnvironmentVariables dict" \
  -c "Add :EnvironmentVariables:HOME string $HOME" \
  -c "Add :ProcessType string Background" "$agent"
launchctl bootstrap "gui/$(id -u)" "$agent"
echo "Done, for $app. Turn on “Stay Awake with Lid Closed” in Coffinate's settings."
