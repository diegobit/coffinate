#!/bin/bash
# Works a test instance of build/test/Coffinate.app (./build.sh build/test/Coffinate.app)
# without showing anything on the screen.
#   drive.sh start [K=V...]   start it, with its own settings folder and one-off actions only logged
#   drive.sh do LINE...       send commands: menu | pick A/B | answer TEXT | dialogpng FILE | png FILE |
#                             hotkey | press CODE FLAGS CHARS | note NAME | audio |
#                             event CODE [TEXT]
#   drive.sh cli WORDS...     run the terminal command against it
#   drive.sh held             the assertions it holds, from pmset
#   drive.sh stop
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd); dir=${COFFINATE_TEST_DIR:-/tmp/coffinate-test}; app=$(cd "$here/.." && pwd)/build/test/Coffinate.app
pid() { cat "$dir/pid" 2>/dev/null; }
case $1 in
  start)
    shift; "$here/drive.sh" stop; mkdir -p "$dir/home"; rm -f "$dir/in" "$dir/out"; mkfifo "$dir/in" "$dir/out"
    [ "$dir/puppet.dylib" -nt "$here/puppet.m" ] || clang -dynamiclib -fobjc-arc -framework AppKit -framework Carbon -framework CoreAudio -framework IOKit -framework UserNotifications -Wno-deprecated-declarations -o "$dir/puppet.dylib" "$here/puppet.m"
    env COFFINATE_HOME="$dir/home" COFFINATE_DRY_RUN=1 COFFINATE_PUPPET="$dir" COFFINATE_OPENCODE="$dir/no-opencode" COFFINATE_ASSERTIONS="$dir/no-assertions" DYLD_INSERT_LIBRARIES="$dir/puppet.dylib" "$@" \
      "$app/Contents/MacOS/coffinate" >"$dir/log" 2>&1 </dev/null &
    echo $! >"$dir/pid"; disown ;;
  do) shift; printf '%s\n' "$@" | timeout 10 tee "$dir/in" >/dev/null; timeout 10 cat "$dir/out" | sed '$s/\.$//' ;;
  cli) shift; COFFINATE_HOME="$dir/home" COFFINATE_DRY_RUN=1 "$app/Contents/MacOS/coffinate" "$@" ;;
  held) held=$(pmset -g assertions | sed -n "s/^ *pid $(pid)(.*[0-9] \([A-Z][A-Za-z]*\) named.*/\1/p" | sort | xargs); echo "held: ${held:-none}" ;;
  log) cat "$dir/log" ;;
  stop) p=$(pid || true); if [ -n "${p:-}" ] && ps -p "$p" -o command= | grep -q coffinate; then kill "$p"; while ps -p "$p" >/dev/null; do sleep 0.05; done; fi; rm -f "$dir/pid" ;;
esac
