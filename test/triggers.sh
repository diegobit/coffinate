#!/bin/bash
# Triggers, built through the dialogs as a user would. Nothing on the Mac is switched, joined or unplugged.
cd "$(dirname "$0")"; root=/tmp/coffinate-test-parts; mkdir -p $root
d() { COFFINATE_TEST_DIR=$root/$part ./drive.sh "$@"; }
is() { if [ "$2" = "$3" ]; then echo "ok   $part: $1"; else echo "FAIL $part: $1: got «$2», wanted «$3»"; echo x >>$root/failed; fi; }
begin() { d stop; mkdir -p $root/$part/home; echo "$1" >$root/$part/home/settings.json; d start; for _ in $(seq 60); do d cli status >/dev/null && break; sleep 0.05; done; }
line() { d cli status | head -1; }
none='held: none'; both='held: PreventUserIdleDisplaySleep PreventUserIdleSystemSleep'

# Inline trigger builder inside Settings -> Triggers (zero modal popups).
open_new() { d do "pick Settings…" "tab Triggers" "click add_trigger" "select trigger_kind_pop $1" >/dev/null; }
kinds() { part=kinds; begin '{"t3":false}'
  open_new "A number of displays is in use"
  d do "select trigger_field_0 At least" "type trigger_field_1 1" "click trigger_builder_submit" >/dev/null
  is displays "$(line)" "Awake: trigger At least 1 display"
  is "active trigger checked in menu" "$(d do menu | grep -c '^\[x\] Trigger: At least 1 display$')" 1
  d do "pick Trigger: At least 1 display" >/dev/null
  is "clicking active trigger mutes it" "$(d held)" "$none"
  d do "click trigger_on_0" >/dev/null; is "turned off" "$(d held)" "$none"
  d do "click trigger_remove_0" >/dev/null; is removed "$(grep -c '"triggers": \[\]' $root/kinds/home/settings.json)" 1

  open_new "The battery is at a level"
  d do "select trigger_field_0 At least" "type trigger_field_1 0" "click trigger_builder_submit" >/dev/null
  is battery "$(line)" "Awake: trigger Battery at least 0%"
  d do "click trigger_display_0" >/dev/null
  is "display may sleep" "$(d held)" "held: PreventUserIdleSystemSleep"
  d do "click trigger_remove_0" >/dev/null

  open_new "It is a certain time"
  d do "select trigger_field_0 Every day" "type trigger_field_1 0:00" "type trigger_field_2 0:00" "click trigger_builder_submit" >/dev/null
  is time "$(line)" "Awake: trigger Every day"
  d do "click trigger_add_cond_0" "select trigger_kind_pop The battery is at a level" "select trigger_field_0 Less than" "type trigger_field_1 0" "click trigger_builder_submit" >/dev/null
  is "both must hold" "$(d held)" "$none"
  d do "click trigger_remove_0" >/dev/null

  open_new "The battery is at a level"
  local err; err=$(d do "select trigger_field_0 Exactly" "type trigger_field_1 200" "click trigger_builder_submit" "control trigger_builder_error" | grep '^LABEL trigger_builder_error')
  is "a wrong number inline" "$err" "LABEL trigger_builder_error text=The battery goes from 0 to 100 hidden=0"
  d do "click trigger_builder_cancel" >/dev/null
  d stop; }
things() { part=things; begin '{"t3":false}'
  open_new "A USB device is connected"
  local usb; usb=$(d do "control trigger_field_0" | sed -n 's/.*selected=\([^ ]*.*\) enabled=.*/\1/p')
  d do "click trigger_builder_submit" >/dev/null
  if [ -n "$usb" ]; then
    is "usb ($usb)" "$(line)" "Awake: trigger $usb on USB"; d do "click trigger_remove_0" >/dev/null
  else
    is "USB picker reports no devices" "$(d do 'control trigger_builder_missing')" "LABEL trigger_builder_missing text=No USB device is connected hidden=0"
    is "no USB trigger without a device" "$(line)" "Sleeping normally"
    d do "click trigger_builder_cancel" >/dev/null
  fi
  # The builder offers every output; try the one in use.
  local out; out=$(system_profiler SPAudioDataType 2>/dev/null | awk '/^        [^ ].*:$/{n=$0} /Default Output Device: Yes/{gsub(/^ +|:$/,"",n); print n; exit}')
  open_new "Sound plays through an output"
  d do "select trigger_field_0 $out" "click trigger_builder_submit" >/dev/null
  is "audio" "$(line)" "Awake: trigger Sound on $out"
  is "its announcement" "$(d do audio)" "audio announced"; is "survives it" "$(line)" "Awake: trigger Sound on $out"; d stop; }
volume() { part=volume; local img=$root/volume/v.dmg; mkdir -p $root/volume; [ -e $img ] || hdiutil create -quiet -size 2m -fs HFS+ -volname CoffinateTest $img
  begin '{"t3":false,"lid":false,"triggers":[{"name":"disk","all":[{"Volume":{"name":"CoffinateTest"}}]}]}'
  is "not there yet" "$(d held)" "$none"; hdiutil attach -quiet -nobrowse $img; sleep 0.7; is "mounted" "$(d held)" "$both"
  hdiutil detach -quiet /Volumes/CoffinateTest; sleep 0.7; is "unmounted" "$(d held)" "$none"
  is "announced" "$(d log)" "action: Action.Notify { title: Trigger started, text: disk, start: true }
action: Action.Notify { title: Trigger ended, text: disk, start: false }"; d stop; }
cpu() { part=cpu; begin '{"t3":false,"triggers":[{"name":"busy","all":[{"Cpu":{"percent":1}}]}]}'
  is "nothing known yet" "$(d held)" "$none"; sleep 31.5; is "after a reading" "$(d held)" "$both"; d stop; }

rm -f $root/failed; for p in ${@:-kinds things volume cpu}; do $p & done; wait; [ ! -e $root/failed ]
