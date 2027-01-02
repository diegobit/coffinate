#!/bin/bash
# Sessions that wait for an app or a file, the closed lid with a made-up pmset, and what is only logged.
# Every part has its own instance, and they run side by side; name some to run only those.
cd "$(dirname "$0")"; root=${COFFINATE_PARTS:-/tmp/coffinate-test-parts}; mkdir -p $root
d() { COFFINATE_TEST_DIR=$root/$part ./drive.sh "$@"; }
is() { if [ "$2" = "$3" ]; then echo "ok   $part: $1"; else echo "FAIL $part: $1: got «$2», wanted «$3»"; echo x >>$root/failed; fi; }
begin() { d stop; mkdir -p $root/$part/home; echo "$1" >$root/$part/home/settings.json; shift; d start "$@" || exit 1; }
none='held: none'; both='held: PreventUserIdleDisplaySleep PreventUserIdleSystemSleep'
line() { d cli status | head -1; }

app() { part=app; begin '{"t3":false,"lid":false}'
  # A tiny app of our own, so nothing of the user's is touched.
  local a=$root/app/Sleeper.app; mkdir -p $a/Contents/MacOS
  [ -x $a/Contents/MacOS/s ] || { echo '#import <AppKit/AppKit.h>
int main(){[NSApplication sharedApplication];[NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];[NSApp run];}' | clang -x objective-c - -framework AppKit -o $a/Contents/MacOS/s
  printf '<?xml version="1.0"?><plist version="1.0"><dict><key>CFBundleIdentifier</key><string>test.sleeper</string><key>CFBundleName</key><string>Sleeper</string><key>CFBundleExecutable</key><string>s</string></dict></plist>' >$a/Contents/Info.plist; }
  open -g -n $a; for _ in $(seq 60); do pgrep -f $a >/dev/null && break; sleep 0.05; done; sleep 0.5
  d do "answer Sleeper" "pick Keep Awake/While an App Is Open…" | grep -E 'DIALOG|NO CH'
  is "waits" "$(line)" "Awake while Sleeper is open"; is "held" "$(d held)" "$both"
  pkill -f $a; sleep 0.7; is "the app quit" "$(d held)" "$none"
  is "logged" "$(d log)" 'action: Action.Notify { title: Session ended, text: Sleeper quit., start: false }'; d stop; }

file() { part=file; begin '{"t3":false}'; local f=$root/file/big.crdownload; echo 1 >$f
  d do "answer $f" "pick Keep Awake/While a File Downloads…" >/dev/null
  is "waits" "$(line)" "Awake while big.crdownload downloads"
  mv $f $root/file/big; d cli status >/dev/null; is "renamed when done" "$(d held)" "$none"; d stop; }

switch() { part=switch; begin '{"t3":false,"end_on_user_switch":true}'; d cli on 1h >/dev/null
  d do "note NSWorkspaceWillSleepNotification" >/dev/null; is "sleep doesn't end it" "$(d held)" "$both"
  d do "note NSWorkspaceSessionDidResignActiveNotification" >/dev/null; is "another user does" "$(d held)" "$none"
  d do "pick Settings…" "tab Sessions" "click end_forced_sleep" "close-settings" >/dev/null; d cli on 1h >/dev/null
  d do "note NSWorkspaceWillSleepNotification" >/dev/null; is "sleep does, when asked" "$(d held)" "$none"; d stop; }

# The app runs lid tools off the main queue. Wait for the observable result.
await_lid() {
  local j
  for j in $(seq 80); do
    if d cli status --json | jq -e "$1" >/dev/null; then return; fi
    sleep 0.05
  done
  echo "FAIL $part: timed out waiting for $1"; echo x >>"$root/failed"
}

recovery() { part=recovery; d stop
  local w=$root/$part h=$root/$part/home
  mkdir -p "$h"; rm -f "$h/lid-awake" "$h/lid.lock" "$w/deny" "$w/unknown" "$w/no-guard" "$w/slow" "$h/test-lid-closed"
  cat >"$w/tool" <<'TOOL'
#!/bin/bash
cd "$(dirname "$0")" || exit 1
echo "$1" >>calls
case $1 in
  state)
    [ ! -e unknown ] || exit 1
    if [ -e once ]; then rm once; exit 1; fi
    cat now
    if [ -e delayed ]; then rm delayed; echo 1 >now; fi ;;
  0) if [ -e slow ]; then sleep 6; fi; if [ -e slow-release ]; then sleep 2; fi; [ ! -e deny ] || exit 1
     echo 0 >now; if [ -e unreadable ]; then mv unreadable once; fi ;;
  1) if [ -e late ]; then mv late delayed; exit 1; fi
     if [ -e timeout ]; then mv timeout delayed; exec sleep 8; fi
     echo 1 >now ;;
  guard)
    if [ -e throttle ]; then echo timeout; exit 0; fi
    [ ! -e no-guard ] ;;
  sleep)
    if [ -e block-sleep ]; then rm block-sleep; exit 1; fi
    if [ -e deny-sleep ]; then exit 1; fi
    touch slept ;;
esac
TOOL
  chmod +x "$w/tool"; : >"$w/calls"; echo 1 >"$w/now"; : >"$h/lid-awake"; touch "$w/deny"
  local opts='{"t3":false,"opencode":false,"lid":true}'
  begin "$opts" COFFINATE_LID_TOOL="$w/tool"
  await_lid '.lid and .awake and .protection=="hard" and (.problems|length)>0'
  is "failed startup visible" "$(d do menu | head -1 | grep -c 'Sleeping normally')" 0
  is "off reports failure" "$(d cli off >/dev/null 2>&1; echo $?)" 1
  is "repair available" "$(d do 'pick Settings…' 'tab Sessions' 'control lid_setup' 'close-settings' | grep -c 'hidden=0')" 1
  touch "$w/unknown"; begin "$opts" COFFINATE_LID_TOOL="$w/tool"
  await_lid '.lid==false and (.problems|length)>0'
  is "unknown retains marker" "$(test -f "$h/lid-awake"; echo $?)" 0
  rm "$w/unknown" "$w/deny"
  await_lid '.lid==false and .problems==[]'
  is "recovered with lid open" "$(cat "$w/now") $(grep -c ^sleep "$w/calls")" "0 0"
  touch "$h/test-lid-closed"; d do lid >/dev/null; d cli on 1h >/dev/null
  await_lid '.lid'
  # A throttled launch must keep the guard alive without claiming pmset.
  d cli off >/dev/null; await_lid '.lid==false'
  : >"$w/calls"; touch "$w/throttle"; d cli on 1h >/dev/null
  await_lid '.lid==false and (.problems|any(contains("guard")))'
  is "pending across throttle" "$(cut -d- -f1 "$h/lid-awake") $(grep -c ^1 "$w/calls")" "pending 0"
  echo 1 >"$w/now"; d cli off >/dev/null
  await_lid '.lid==false and .problems==[]'
  is "pending never resets external protection" "$(cat "$w/now") $(grep -c ^0 "$w/calls")" "1 0"
  echo 0 >"$w/now"; d cli on 1h >/dev/null
  await_lid '.problems|any(contains("guard"))'
  rm "$w/throttle"; await_lid '.lid and .problems==[]'
  is "guard timings recorded" "$(awk '/ timeout [0-9]+ms$/{failed=1} / ready [0-9]+ms$/ && failed {print "ok"; exit}' "$h/lid-guard.log")" ok
  is "retry enables only after guard is ready" "$(cut -d- -f1 "$h/lid-awake") $(grep -c ^1 "$w/calls")" "hold 1"
  # Non-timeout guard failure must also preserve pending without touching pmset.
  d cli off >/dev/null; await_lid '.lid==false'
  : >"$w/calls"; touch "$w/no-guard"; d cli on 1h >/dev/null
  await_lid '.lid==false and (.problems|any(contains("guard")))'
  is "non-timeout guard failure keeps pending" "$(cut -d- -f1 "$h/lid-awake") $(grep -c ^1 "$w/calls")" "pending 0"
  echo 1 >"$w/now"; d cli off >/dev/null
  await_lid '.lid==false and .problems==[]'
  is "off after failed guard keeps external block" "$(cat "$w/now") $(grep -c ^0 "$w/calls")" "1 0"
  rm "$w/no-guard"; echo 0 >"$w/now"; d cli on 1h >/dev/null
  await_lid '.lid and .problems==[]'
  # A transiently blocked closed-lid sleep must retry until accepted, then stop.
  : >"$w/calls"; touch "$w/block-sleep"; d cli off >/dev/null
  await_lid '.lid==false and .problems==[]'
  for _ in $(seq 160); do [ "$(grep -c ^sleep "$w/calls")" -ge 2 ] && break; sleep 0.1; done
  is "closed-lid sleep retries after transient block" "$(grep -c ^sleep "$w/calls")" 2
  is "sleep retry logged" "$(awk '/ sleep retry$/{r=1} / sleep ok$/ && r {print "ok"; exit}' "$h/lid-guard.log")" ok
  # Reopening or new work cancels pending sleep retries.
  d cli on 1h >/dev/null; await_lid '.lid'
  : >"$w/calls"; touch "$w/deny-sleep"; d cli off >/dev/null
  await_lid '.lid==false and .problems==[]'
  is "first blocked sleep attempted" "$(grep -c ^sleep "$w/calls")" 1
  d do "note NSWorkspaceDidWakeNotification" >/dev/null
  rm "$w/deny-sleep"; sleep 6
  is "wake cancels pending sleep retry" "$(grep -c ^sleep "$w/calls")" 1
  # A stale release that finishes after wake must not rearm sleep.
  d cli on 1h >/dev/null; await_lid '.lid'
  : >"$w/calls"; touch "$w/slow-release"; d cli off >/dev/null 2>&1 &
  local off_pid=$!
  sleep 0.5
  d do "note NSWorkspaceDidWakeNotification" >/dev/null
  wait "$off_pid" || true
  rm -f "$w/slow-release"
  await_lid '.lid==false and .problems==[]'
  is "stale release after wake never sleeps" "$(grep -c ^sleep "$w/calls")" 0
  d cli on 1h >/dev/null; await_lid '.lid'
  : >"$w/calls"
  touch "$w/deny"; d cli off >/dev/null 2>&1
  await_lid '.lid and (.problems|length)>0'
  rm "$w/deny"; await_lid '.problems==[] and .lid==false'
  is "delayed sleep exactly once" "$(grep -c ^sleep "$w/calls")" 1
  # The first read after a failed enable still sees 0, then the write lands.
  touch "$w/late"; d cli on 1h >/dev/null
  is "late write undone and marker cleared" "$(cat "$w/now") $(test -e "$h/lid-awake"; echo $?)" "0 1"
  d cli off >/dev/null
  is "late activation restored" "$(cat "$w/now")" 0
  touch "$w/timeout"; d cli on 1h >/dev/null 2>&1
  await_lid '.problems|any(contains("could not be disabled"))'
  is "timeout retains recovery after rollback" "$(cat "$w/now") $(test -e "$h/lid-awake"; echo $?)" "0 0"
  d cli off >/dev/null
  : >"$w/calls"; d cli on 1h >/dev/null; await_lid '.lid'
  touch "$w/unreadable"; d cli off >/dev/null 2>&1
  await_lid '.problems==[] and .lid==false'
  is "late release confirmation requests sleep once" "$(grep -c ^sleep "$w/calls")" 1
  # A blocked tool must never hold up the main loop, including at startup.
  d stop; echo 1 >"$w/now"; : >"$h/lid-awake"; touch "$w/slow"; : >"$w/calls"
  begin "$opts" COFFINATE_LID_TOOL="$w/tool"
  is "slow startup status" "$(d cli status --json | jq .running)" true
  is "menu during restore" "$(d do menu | head -1 | grep -c 'Restoring sleep')" 1
  is "pending restore needs no repair" "$(d do 'pick Settings…' 'tab Sessions' 'control lid_setup' 'close-settings' | grep -c 'hidden=1')" 1
  is "no parallel recovery" "$(grep -c ^0 "$w/calls")" 1
  rm "$h/test-lid-closed" "$w/slow"
  d do lid >/dev/null
  sleep 6
  await_lid '.problems==[] and .lid==false'
  is "reopened during slow restore" "$(grep -c ^sleep "$w/calls")" 0
  is "restore verified" "$(cat "$w/now")" 0
  # The marker cannot be replaced or removed. A later external block must survive.
  d stop; echo 1 >"$w/now"; : >"$h/lid-awake"
  chflags uchg "$h/lid-awake" || exit 1
  trap 'chflags nouchg "$h/lid-awake" 2>/dev/null || true' EXIT
  begin "$opts" COFFINATE_LID_TOOL="$w/tool"
  await_lid '.problems|any(contains("marker"))'
  is "immutable marker, sleep allowed" "$(cat "$w/now")" 0
  echo 1 >"$w/now"
  begin "$opts" COFFINATE_LID_TOOL="$w/tool"
  await_lid '.problems|any(contains("marker"))'
  is "cleanup preserves later external block" "$(cat "$w/now")" 1
  chflags nouchg "$h/lid-awake"; trap - EXIT
  await_lid '.problems==[]'
  is "cleanup complete without reset" "$(cat "$w/now")" 1
  # Even a failed guard launch must not discard an earlier restoration obligation.
  touch "$w/deny" "$w/no-guard" "$h/test-lid-closed"; : >"$h/lid-awake"
  await_lid '.lid and (.problems|length)>0'
  d cli on 1h >/dev/null
  await_lid '.lid and (.problems|any(contains("guard")))'
  is "guard failure preserves prior recovery" "$(test -f "$h/lid-awake"; echo $?)" 0
  rm "$w/deny" "$w/no-guard" "$h/test-lid-closed"
  d do lid >/dev/null
  await_lid '.lid==false and .problems==[]'
  touch "$h/test-lid-closed"; d do lid >/dev/null
  await_lid '.lid'
  echo 0 >"$w/now"; rm "$h/lid-awake"
  d do lid >/dev/null
  await_lid '.lid and .problems==[]'
  is "lost marker rearmed safely" "$(cat "$w/now")" 1
  rm "$h/test-lid-closed"; d do lid >/dev/null
  d cli off >/dev/null
  echo 1 >"$w/now"; echo broken >"$h/lid-awake"
  await_lid '.problems|any(contains("manually"))'
  is "unrecognized marker never claims external block" "$(cat "$w/now")" 1
  d stop
}

lid() { part=lid; mkdir -p $root/lid; local t=$root/lid/tool h=$root/lid/home; rm -f $h/lid-awake $h/test-lid-closed
  # Stands in for pmset, launchd and the lid.
  cat >$t <<X
#!/bin/bash
echo "\$1" >>$root/lid/calls
case \$1 in 0|1) echo \$1 >$root/lid/now ;; state) cat $root/lid/now ;;
guard) COFFINATE_HOME=$h COFFINATE_LID_TOOL=$t nohup $(cd .. && pwd)/build/test/Coffinate.app/Contents/MacOS/coffinate lid-guard >$root/lid/guard.log 2>&1 </dev/null & ;; esac
X
  chmod +x $t; echo 0 >$root/lid/now; : >$root/lid/calls
  begin '{"t3":false,"lid":true}' COFFINATE_LID_TOOL=$t
  is "nothing at rest" "$(cat $root/lid/calls)" ""
  d cli on 1h >/dev/null
  is "lid open: soft only" "$(d cli status --json | jq -r .protection)" soft
  is "no global switch while open" "$(cat $root/lid/calls)" ""
  touch $h/test-lid-closed
  is "registered for lid changes" "$(d do lid)" "lid announced"
  await_lid '.lid'
  is "closure enables hard protection" "$(cat $root/lid/now)" 1
  is "reports hard" "$(d cli status --json | jq -r .protection)" hard
  is "menu shows hard" "$(d do menu | grep -c 'Hard · System sleep')" 1
  rm $h/test-lid-closed
  d do lid >/dev/null
  await_lid '.lid==false'
  is "opening restores system sleep" "$(cat $root/lid/now)" 0
  is "opening never orders sleep" "$(grep -c '^sleep$' $root/lid/calls)" 0
  is "soft assertion remains" "$(d held)" "$both"
  touch $h/test-lid-closed
  d do "note NSWorkspaceScreensDidSleepNotification" >/dev/null
  await_lid '.lid'
  is "second closure" "$(cat $root/lid/now)" 1
  d cli off >/dev/null; is "back on after it" "$(cat $root/lid/now)" 0
  d cli on 1h >/dev/null; is "off again" "$(cat $root/lid/now)" 1; sleep 6
  is "the guard leaves it alone" "$(cat $root/lid/now)" 1
  kill -9 "$(cat $root/lid/pid)"; for _ in $(seq 45); do [ "$(cat $root/lid/now)" = 0 ] && break; sleep 1; done
  is "the app was killed: the guard turned it on" "$(cat $root/lid/now)" 0; is "and let the Mac sleep" "$(tail -1 $root/lid/calls)" sleep
  # The guard gone too, as after a power cut.
  echo 1 >$root/lid/now; : >$h/lid-awake; begin '{"t3":false,"lid":true}' COFFINATE_LID_TOOL=$t
  await_lid '.problems==[] and .lid==false'
  for _ in $(seq 80); do [ ! -e "$h/lid-awake" ] && break; sleep 0.05; done
  is "the next start cleans up" "$(cat $root/lid/now)" 0; is "no trace left" "$(ls $h | grep -c awake)" 0
  echo 1 >$root/lid/now; d cli on 1h >/dev/null; await_lid '.problems|length>0'; is "someone else's setting" "$(d cli status | grep "^!" | tail -1)" "! Another app already keeps the Mac awake with the lid closed"
  d cli off >/dev/null; is "stays theirs" "$(cat $root/lid/now)" 1; d stop; }

setup() { part=setup; begin '{"t3":false,"lid":false}' HOME="$root/setup/home"
  is "the lid needs its setup" "$(d do "pick Quick Settings/Stay Awake with Lid Closed" | head -1 | cut -d'|' -f1)" "DIALOG Set up closed-lid mode? "
  is "and stays off" "$(grep -c '"lid": true' $root/setup/home/settings.json)" 0; d stop; }

rightclick() { part=rightclick; begin '{"t3":false}'
  d do rightclick >/dev/null
  is "starts default session" "$(d cli status | head -1 | cut -c1-13)" "Awake for 2 h"
  is "holds display and system" "$(d held)" "held: PreventUserIdleDisplaySleep PreventUserIdleSystemSleep"
  d do rightclick >/dev/null
  is "toggles off" "$(d cli status)" "Sleeping normally"
  is "releases assertions" "$(d held)" "held: none"; d stop; }

rm -f $root/failed; pids=(); for p in ${@:-app file switch lid setup rightclick recovery}; do "$p" & pids+=("$!"); done; for pid in "${pids[@]}"; do wait "$pid" || echo x >>"$root/failed"; done; [ ! -e $root/failed ]
