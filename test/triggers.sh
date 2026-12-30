#!/bin/bash
# Triggers, built through the dialogs as a user would. Nothing on the Mac is switched, joined or unplugged.
cd "$(dirname "$0")"; root=/tmp/coffinate-test-parts; mkdir -p $root
d() { COFFINATE_TEST_DIR=$root/$part ./drive.sh "$@"; }
is() { if [ "$2" = "$3" ]; then echo "ok   $part: $1"; else echo "FAIL $part: $1: got «$2», wanted «$3»"; echo x >>$root/failed; fi; }
begin() { d stop; mkdir -p $root/$part/home; echo "$1" >$root/$part/home/settings.json; d start; for _ in $(seq 60); do d cli status >/dev/null && break; sleep 0.05; done; }
line() { d cli status | head -1; }
none='held: none'; both='held: PreventUserIdleDisplaySleep PreventUserIdleSystemSleep'

# Each kind that is already true here holds; removing it lets go.
make() { d do "answer $1" "answer $2" "pick Triggers/New Trigger…" >$root/$part/said; }
kinds() { part=kinds; begin '{"t3":false}'
  make "A number of displays is in use" "At least;1"; is displays "$(line)" "Awake: trigger At least 1 display"
  d do "pick Triggers/At least 1 display/On" >/dev/null; is "turned off" "$(d held)" "$none"
  d do "pick Triggers/At least 1 display/Remove" >/dev/null; is removed "$(grep -c '"triggers": \[\]' $root/kinds/home/settings.json)" 1
  make "The battery is at a level" "At least;0"; is battery "$(line)" "Awake: trigger Battery at least 0%"; d do "pick Triggers/Battery at least 0%/Allow Display Sleep" >/dev/null
  is "display may sleep" "$(d held)" "held: PreventUserIdleSystemSleep"; d do "pick Triggers/Battery at least 0%/Remove" >/dev/null
  make "It is a certain time" "Every day;0:00;0:00"; is time "$(line)" "Awake: trigger Every day"
  d do "answer The battery is at a level" "answer Less than;0" "pick Triggers/Every day/Add Condition…" >/dev/null; is "both must hold" "$(d held)" "$none"
  d do "pick Triggers/Every day/Remove" >/dev/null
  make "The battery is at a level" "Exactly;200"; is "a wrong number" "$(tail -1 $root/kinds/said)" "DIALOG The battery goes from 0 to 100 | "
  d stop; }
things() { part=things; begin '{"t3":false}'
  local usb; make "A USB device is connected" "" ; usb=$(sed -n 's/.*CHOICES \([^;]*\) ;.*/\1/p' $root/things/said | tail -1)
  is "usb ($usb)" "$(line)" "Awake: trigger $usb on USB"; d do "pick Triggers/$usb on USB/Remove" >/dev/null
  # The dialog offers every output; try the one in use.
  local out; out=$(system_profiler SPAudioDataType 2>/dev/null | awk '/^        [^ ].*:$/{n=$0} /Default Output Device: Yes/{gsub(/^ +|:$/,"",n); print n; exit}')
  make "Sound plays through an output" "$out"; is "audio" "$(line)" "Awake: trigger Sound on $out"
  is "its announcement" "$(d do audio)" "audio announced"; is "survives it" "$(line)" "Awake: trigger Sound on $out"; d stop; }
volume() { part=volume; local img=$root/volume/v.dmg; mkdir -p $root/volume; [ -e $img ] || hdiutil create -quiet -size 2m -fs HFS+ -volname CoffinateTest $img
  begin '{"t3":false,"triggers":[{"name":"disk","all":[{"Volume":{"name":"CoffinateTest"}}]}]}'
  is "not there yet" "$(d held)" "$none"; hdiutil attach -quiet -nobrowse $img; sleep 0.7; is "mounted" "$(d held)" "$both"
  hdiutil detach -quiet /Volumes/CoffinateTest; sleep 0.7; is "unmounted" "$(d held)" "$none"
  is "announced" "$(d log)" "action: Action.Notify { title: Trigger started, text: disk, start: true }
action: Action.Notify { title: Trigger ended, text: disk, start: false }"; d stop; }
cpu() { part=cpu; begin '{"t3":false,"triggers":[{"name":"busy","all":[{"Cpu":{"percent":1}}]}]}'
  is "nothing known yet" "$(d held)" "$none"; sleep 31.5; is "after a reading" "$(d held)" "$both"; d stop; }

rm -f $root/failed; for p in ${@:-kinds things volume cpu}; do $p & done; wait; [ ! -e $root/failed ]
