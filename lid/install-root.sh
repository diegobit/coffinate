#!/bin/bash
set -euo pipefail
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
[[ $EUID == 0 && $2 =~ ^[0-9]+$ ]] || exit 2
case "$1" in
  wake)
    tool=/Library/PrivilegedHelperTools/com.diegobit.coffinate.wake
    mkdir -p /Library/PrivilegedHelperTools
    install -o root -g wheel -m 0755 "$3" "$tool"
    commands="$tool"
    rule=/etc/sudoers.d/coffinate-wake ;;
  lid)
    commands="/usr/bin/pmset -a disablesleep 0, /usr/bin/pmset -a disablesleep 1"
    rule=/etc/sudoers.d/coffinate ;;
  *) exit 2 ;;
esac
new=$(mktemp /private/tmp/coffinate.XXXXXXXX)
trap 'rm -f "$new"' EXIT
echo "#$2 ALL=(root) NOPASSWD: $commands" >"$new"
visudo -cqf "$new"
install -o root -g wheel -m 0440 "$new" "$rule"
