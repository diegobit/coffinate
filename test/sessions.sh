#!/bin/bash
# Sessions that wait for an app or a file, the closed lid with a made-up pmset, and what is only logged.
# Every part has its own instance, and they run side by side; name some to run only those.
cd "$(dirname "$0")"; root=/tmp/coffinate-test-parts; mkdir -p $root
d() { COFFINATE_TEST_DIR=$root/$part ./drive.sh "$@"; }
is() { if [ "$2" = "$3" ]; then echo "ok   $part: $1"; else echo "FAIL $part: $1: got «$2», wanted «$3»"; echo x >>$root/failed; fi; }
begin() { d stop; mkdir -p $root/$part/home; echo "$1" >$root/$part/home/settings.json; shift; d start "$@"; for _ in $(seq 60); do d cli status >/dev/null && break; sleep 0.05; done; }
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

lid() { part=lid; mkdir -p $root/lid; local t=$root/lid/tool h=$root/lid/home; rm -f $h/lid-awake $h/test-lid-closed
  # Stands in for pmset, launchd and the lid.
  cat >$t <<X
#!/bin/bash
echo "\$1" >>$root/lid/calls
case \$1 in 0|1) echo \$1 >$root/lid/now ;; state) [ "\$(cat $root/lid/now)" = 1 ] ;;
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
  is "closure enables hard protection" "$(cat $root/lid/now)" 1
  is "reports hard" "$(d cli status --json | jq -r .protection)" hard
  is "menu shows hard" "$(d do menu | grep -c 'Hard · System sleep')" 1
  rm $h/test-lid-closed
  d do lid >/dev/null
  is "opening restores system sleep" "$(cat $root/lid/now)" 0
  is "opening never orders sleep" "$(grep -c '^sleep$' $root/lid/calls)" 0
  is "soft assertion remains" "$(d held)" "$both"
  touch $h/test-lid-closed
  d do "note NSWorkspaceScreensDidSleepNotification" >/dev/null
  is "second closure" "$(cat $root/lid/now)" 1
  d cli off >/dev/null; is "back on after it" "$(cat $root/lid/now)" 0
  d cli on 1h >/dev/null; is "off again" "$(cat $root/lid/now)" 1; sleep 6
  is "the guard leaves it alone" "$(cat $root/lid/now)" 1
  kill -9 "$(cat $root/lid/pid)"; for _ in $(seq 45); do [ "$(cat $root/lid/now)" = 0 ] && break; sleep 1; done
  is "the app was killed: the guard turned it on" "$(cat $root/lid/now)" 0; is "and let the Mac sleep" "$(tail -1 $root/lid/calls)" sleep
  # The guard gone too, as after a power cut.
  echo 1 >$root/lid/now; : >$h/lid-awake; begin '{"t3":false,"lid":true}' COFFINATE_LID_TOOL=$t
  is "the next start cleans up" "$(cat $root/lid/now)" 0; is "no trace left" "$(ls $h | grep -c awake)" 0
  echo 1 >$root/lid/now; d cli on 1h >/dev/null; is "someone else's setting" "$(d cli status | grep "^!" | tail -1)" "! Another app already keeps the Mac awake with the lid closed"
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

rm -f $root/failed; for p in ${@:-app file switch lid setup rightclick}; do $p & done; wait; [ ! -e $root/failed ]
