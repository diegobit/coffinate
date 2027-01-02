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
[[ -z ${COFFINATE_DRY_RUN:-} && -z ${COFFINATE_HOME:-} && -z ${COFFINATE_LID_TOOL:-} ]] || exit 1
label=com.diegobit.coffinate.lid
rule=/etc/sudoers.d/coffinate
agent=$HOME/Library/LaunchAgents/$label.plist
me=$(id -un)
[ "$(id -u)" != 0 ] || { echo "Run this as yourself, not as root." >&2; exit 1; }

tool=/Library/PrivilegedHelperTools/com.diegobit.coffinate.wake
wake_rule=/etc/sudoers.d/coffinate-wake
service="gui/$(id -u)/$label"
marker="$HOME/Library/Application Support/Coffinate/lid-awake"
loaded() { launchctl print "$service" >/dev/null 2>&1; }
if [[ ${1:-} == --remove && ! -e $marker && ! -e $agent && ! -e $tool && ! -e $rule && ! -e $wake_rule ]] && ! loaded; then
  echo "No Coffinate helpers installed."
  exit 0
fi
here=$(cd "$(dirname "$0")" && pwd)
app=${1:-}
case $app in
  --remove|--guard-only|--install-locked|--remove-locked|"")
    case $here in */Contents/Resources) app=$here/../.. ;; *) app=$here/../build/Coffinate.app ;; esac ;;
esac
app=$(cd "$app" && pwd -P)
bin="$app/Contents/MacOS/coffinate"
[ -x "$bin" ] || { echo "No Coffinate in $app" >&2; exit 1; }

# Only the binary holding the locks can enter the second phase. Never modify
# system files from a test instance, even if its simulated restore succeeded.
case ${1:-} in
  --remove) exec "$bin" lid-remove ;;
  --install-locked|--remove-locked)
    action=${1#--}
    [[ $(ps -ww -p "$PPID" -o command=) == "$bin lid-${action%-locked}" ]] || exit 1 ;;
  *)
    if [[ ${1:-} != --guard-only ]]; then
      new=$(mktemp)
      trap 'rm -f "$new"' EXIT
      echo "$me ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 0, /usr/bin/pmset -a disablesleep 1" >"$new"
      /usr/sbin/visudo -cqf "$new"
      sudo install -o root -g wheel -m 0440 "$new" "$rule"
      rm -f "$new"
    fi
    exec "$bin" lid-install ;;
esac

if [[ $1 == --remove-locked ]]; then
  [[ ! -e $marker ]] || exit 1
  if [[ -e $tool ]]; then
    sudo "$tool" 0 || { echo "Wake cancellation failed. Helpers kept. Try again." >&2; exit 1; }
  fi
  if loaded; then launchctl bootout "$service"; fi
  rm -f "$agent"
  if [[ -e $rule ]]; then sudo rm -f "$rule"; fi
  if [[ -e $tool || -e $wake_rule ]]; then sudo rm -f "$wake_rule" "$tool"; fi
  echo "Coffinate helpers removed."
  exit 0
fi

mkdir -p "$(dirname "$agent")"
tmp=$(mktemp -d "$(dirname "$agent")/.coffinate.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT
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
  -c "Add :ProcessType string Background" "$tmp/new.plist"
plutil -lint "$tmp/new.plist" >/dev/null
# Repair authorization first without unloading a guard that still owns recovery.
# A validated pending marker has never touched pmset, so replacing a broken guard is safe.
was_loaded=0
if loaded; then
  if [[ -e $marker ]]; then
    marker_text=$(cat "$marker" 2>/dev/null || true)
    if [[ ! $marker_text =~ ^pending-[0-9]+-[0-9]+$ ]]; then
      echo "Authorization updated. Finish closed-lid recovery before replacing the guard." >&2
      exit 0
    fi
  fi
  was_loaded=1
fi
if [[ -f $agent ]]; then cp -p "$agent" "$tmp/old.plist"; fi
if (( was_loaded )); then launchctl bootout "$service"; fi
if ! mv -f "$tmp/new.plist" "$agent" || ! launchctl bootstrap "gui/$(id -u)" "$agent"; then
  if [[ -f $tmp/old.plist ]]; then
    mv -f "$tmp/old.plist" "$agent"
    if (( was_loaded )); then launchctl bootstrap "gui/$(id -u)" "$agent"; fi
  else
    rm -f "$agent"
  fi
  echo "Could not install the new guard. Try setup again." >&2
  exit 1
fi
echo "Done, for $app. Turn on Stay Awake with Lid Closed in Coffinate’s settings."
