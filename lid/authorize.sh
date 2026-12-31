#!/bin/bash
# Called only by the two explicit setup actions. The privileged script receives
# a numeric uid and the path of the bundled wake binary as quoted arguments.
set -euo pipefail
cd "$(dirname "$0")"
case "${1:-}" in
  wake|lid) mode=$1 ;;
  *) exit 2 ;;
esac
/usr/bin/osascript - "$mode" "$(id -u)" "$PWD/install-root.sh" "$PWD/../MacOS/coffinate-wake" <<'APPLESCRIPT'
on run argv
    set cmd to "/bin/bash " & quoted form of (item 3 of argv) & " " & quoted form of (item 1 of argv) & " " & quoted form of (item 2 of argv) & " " & quoted form of (item 4 of argv)
    do shell script cmd with administrator privileges
end run
APPLESCRIPT
if [[ $mode == lid ]]; then
  /bin/bash ./setup.sh --guard-only
fi
