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
binary=$app/Contents/MacOS/coffinate
ours() {
  [[ $1 =~ ^[0-9]+$ && $(ps -ww -p "$1" -o command=) == "$binary" &&
     $(ps -p "$1" -o lstart=) == "$(cat "$dir/started" 2>/dev/null)" ]]
}
case $1 in
  start)
    shift; "$here/drive.sh" stop; mkdir -p "$dir/home"; rm -f "$dir/in" "$dir/out"; mkfifo "$dir/in" "$dir/out"
    [ "$dir/puppet.dylib" -nt "$here/puppet.m" ] || clang -dynamiclib -fobjc-arc -framework AppKit -framework Carbon -framework CoreAudio -framework IOKit -framework UserNotifications -Wno-deprecated-declarations -o "$dir/puppet.dylib" "$here/puppet.m"
    env COFFINATE_HOME="$dir/home" COFFINATE_DRY_RUN=1 COFFINATE_PUPPET="$dir" COFFINATE_OPENCODE="$dir/no-opencode" COFFINATE_ASSERTIONS="$dir/no-assertions" DYLD_INSERT_LIBRARIES="$dir/puppet.dylib" "$@" \
      "$app/Contents/MacOS/coffinate" >"$dir/log" 2>&1 </dev/null &
    p=$!; echo "$p" >"$dir/pid"; disown
    ps -p "$p" -o lstart= >"$dir/started"
    socket=0
    echo "start pid=$p at=$(date +%s)" >>"$dir/start.log"
    for _ in $(seq 80); do
      kill -0 "$p" 2>/dev/null || break
      if [[ -S $dir/home/coffinate.sock ]]; then
        socket=1
        if "$here/drive.sh" cli status --json 2>>"$dir/start.log" | grep -Eq '"running": *true'; then
          echo "ready pid=$p seconds=$SECONDS" >>"$dir/start.log"
          exit 0
        fi
      fi
      sleep 0.05
    done
    marker=0; if [[ -e $dir/home/lid-awake ]]; then marker=1; fi
    echo "FAIL start pid=$p seconds=$SECONDS socket=$socket marker=$marker" | tee -a "$dir/start.log" >&2
    "$here/drive.sh" stop
    exit 1 ;;
  do) shift; printf '%s\n' "$@" | timeout 10 tee "$dir/in" >/dev/null; timeout 10 cat "$dir/out" | sed '$s/\.$//' ;;
  cli) shift; COFFINATE_HOME="$dir/home" COFFINATE_DRY_RUN=1 "$app/Contents/MacOS/coffinate" "$@" ;;
  held) held=$(pmset -g assertions | sed -n "s/^ *pid $(pid)(.*[0-9] \([A-Z][A-Za-z]*\) named.*/\1/p" | sort | xargs); echo "held: ${held:-none}" ;;
  log) cat "$dir/log" ;;
  stop)
    p=$(pid || true)
    if [[ -n $p ]] && ours "$p"; then
      kill "$p" 2>/dev/null || true
      for _ in $(seq 100); do kill -0 "$p" 2>/dev/null || break; sleep 0.05; done
      if ours "$p"; then echo "FAIL stopping test pid=$p" >&2; exit 1; fi
    fi
    rm -f "$dir/pid" "$dir/started" ;;
esac
