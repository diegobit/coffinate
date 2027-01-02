#!/bin/bash
# Exercise the packaged CLI and installer with a private home and stand-ins for
# every privileged command. Never authorize, schedule a wake or load a real job.
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d /tmp/cf-helpers.XXXXXX)
trap 'rm -rf "$work"' EXIT
export HOME=$work COFFINATE_DRY_RUN=1 COFFINATE_HOME="$work/Library/Application Support/Coffinate" COFFINATE_LID_TOOL=$work/power
app="$work/Private Coffinate.app"
cp -R build/test/Coffinate.app "$app"
script=$app/Contents/Resources/setup.sh
mkdir -p "$COFFINATE_HOME" "$work/Library/LaunchAgents" "$work/bin"
export PATH="$work/bin:/usr/bin:/bin:/usr/sbin:/sbin"
python3 - "$script" <<'PY'
from pathlib import Path
import sys
p=Path(sys.argv[1])
s=p.read_text().replace('/etc/sudoers.d/', '$HOME/').replace('/Library/PrivilegedHelperTools/', '$HOME/')
s=s.replace('[[ -z ${COFFINATE_DRY_RUN:-} && -z ${COFFINATE_HOME:-} && -z ${COFFINATE_LID_TOOL:-} ]]', '[[ $COFFINATE_DRY_RUN == 1 ]]')
assert '/etc/' not in s and '/Library/PrivilegedHelperTools' not in s and '/usr/bin/sudo' not in s
p.write_text(s)
PY
cat >"$work/bin/sudo" <<'SH'
#!/bin/bash
echo "sudo $*" >>"$HOME/calls"
case "$1" in
  rm) shift; [[ $1 == -f ]] || exit 1; shift
      for f; do [[ $f == "$HOME/"* ]] || exit 1; rm -f "$f"; done ;;
  "$HOME/com.diegobit.coffinate.wake") [[ $2 == 0 && ! -e $HOME/deny-wake ]] ;;
  *) exit 1 ;;
esac
SH
cat >"$work/bin/launchctl" <<'SH'
#!/bin/bash
echo "launchctl $1" >>"$HOME/calls"
case "$1" in
  print) test -f "$HOME/loaded" ;;
  bootout) rm "$HOME/loaded" ;;
  bootstrap) if [[ -f $HOME/fail ]]; then rm "$HOME/fail"; exit 1; fi; touch "$HOME/loaded" ;;
  *) exit 1 ;;
esac
SH
cat >"$work/power" <<'SH'
#!/bin/bash
echo "power $1" >>"$HOME/calls"
case "$1" in
  state) cat "$HOME/now" ;;
  0) [[ ! -e $HOME/deny ]] || exit 1; echo 0 >"$HOME/now" ;;
  *) exit 1 ;;
esac
SH
chmod +x "$work/bin/"* "$work/power"
agent="$work/Library/LaunchAgents/com.diegobit.coffinate.lid.plist"
marker=$COFFINATE_HOME/lid-awake
tool=$work/com.diegobit.coffinate.wake
remove() { "$script" --remove; }
fail() { if "$@"; then echo "FAIL: unexpected success" >&2; exit 1; fi; }
echo 1 >"$work/now"
echo saved >"$COFFINATE_HOME/settings.json"
remove
! grep -Eq '^sudo|^power' "$work/calls" || exit 1
echo "ok   nothing installed, no privilege and no reset"
touch "$tool" "$work/coffinate-wake" "$work/deny-wake"
fail remove
[[ -e $tool && -e $work/coffinate-wake ]]
rm "$work/deny-wake"
remove
[[ ! -e $tool && ! -e $work/coffinate-wake && $(cat "$work/now") == 1 ]]
echo "ok   wake-only cancellation failure, retry and external hold"
touch "$work/coffinate"
"$script" --guard-only
[[ -f $agent && -f $work/loaded ]]
plutil -lint "$agent"
echo previous >"$agent"; touch "$work/fail"
fail "$script" --guard-only
[[ $(cat "$agent") == previous && -f $work/loaded ]]
echo "ok   guard install and rollback on bootstrap failure"
touch "$marker" "$work/deny" "$tool" "$work/coffinate-wake"
"$script" --guard-only
[[ $(cat "$agent") == previous && -f $work/loaded ]]
fail remove
[[ -e $marker && -e $agent && -f $work/loaded && -e $work/coffinate && -e $tool ]]
rm "$work/deny"
remove
[[ ! -e $marker && ! -e $agent && ! -e $work/loaded && ! -e $work/coffinate && ! -e $tool && $(cat "$work/now") == 0 ]]
echo "ok   failed restore retains helpers, repair leaves guard loaded, retry succeeds"
echo previous >"$agent"; touch "$work/loaded"
echo "pending-123-456" >"$marker"
"$script" --guard-only
[[ $(cat "$agent") != previous && -f $work/loaded ]]
plutil -lint "$agent"
rm -f "$marker"
echo "ok   repair replaces loaded guard when marker is only pending"
echo 1 >"$work/now"
touch "$work/coffinate" "$agent" "$work/loaded"
remove
remove
[[ $(cat "$work/now") == 1 && $(cat "$COFFINATE_HOME/settings.json") == saved ]]
echo "ok   lid only, repeat removal, preferences and external hold preserved"
for agent_name in claude codex; do
  file=settings.json; if [[ $agent_name == codex ]]; then file=hooks.json; fi
  mkdir "$COFFINATE_HOME/$agent_name"
  echo '{"keep":1,"hooks":{"Stop":[{"hooks":[{"type":"command","command":"other"}]}]}}' >"$work/original"
  cp "$work/original" "$work/target"
  ln -s "$work/target" "$COFFINATE_HOME/$agent_name/$file"
  for mode in connect disconnect; do "$app/Contents/MacOS/coffinate-hooks" "$agent_name" "$mode"; done
  [[ -L $COFFINATE_HOME/$agent_name/$file ]]
  python3 -c 'import json,sys; assert json.load(open(sys.argv[1]))==json.load(open(sys.argv[2]))' "$work/target" "$work/original"
  echo "ok   $agent_name symlink and third-party hooks preserved"
done
