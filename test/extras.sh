#!/bin/bash
# AppleScript, Drive Alive and notifications.
cd "$(dirname "$0")"; root=/tmp/coffinate-test-parts; mkdir -p $root
d() { COFFINATE_TEST_DIR=$root/$part ./drive.sh "$@"; }
is() { if [ "$2" = "$3" ]; then echo "ok   $part: $1"; else echo "FAIL $part: $1: got «$2», wanted «$3»"; echo x >>$root/failed; fi; }
begin() { d stop; mkdir -p $root/$part/home; echo "$1" >$root/$part/home/settings.json; shift; d start "$@"; for _ in $(seq 60); do d cli status >/dev/null && break; sleep 0.05; done; }
none='held: none'; both='held: PreventUserIdleDisplaySleep PreventUserIdleSystemSleep'

# As Apple events the app sends to itself: from outside, macOS would ask the user for permission.
script() { part=script; begin '{"t3":false}'; s() { d do "event $1"; }
  is "start" "$(s "Strt 2h" | cut -c1-14)" "Awake for 2 h,"; is "held" "$(d held)" "$both"
  is "active" "$(s Actv)" true; is "almost two hours left" "$([ "$(s Left)" -gt 7190 ] && echo yes)" yes
  is "a mistake" "$(s "Strt soon" | cut -c1-12)" "error -1704:"
  s DsOn >/dev/null; is "display" "$(d held)" "held: PreventUserIdleSystemSleep"
  s Stop >/dev/null; is "stop" "$(d held)" "$none"; is "none left" "$(s Left)" -1
  is "the dictionary's codes" "$(grep -c 'code="Coff...."' ../app/Coffinate.sdef)" 14; d stop; }

drives() { part=drives; local a=$root/drives/A; mkdir -p $a; rm -f $a/.coff*
  begin '{"t3":false,"drives_on":true,"drive_seconds":5,"drives":[{"path":"'$a'"},{"path":"'$root'/drives/missing","always":true}]}'
  is "nothing while it may sleep" "$(ls -A $a)" ""; d cli on 1h >/dev/null; sleep 5.5; local one; one=$(cat $a/.coffinate-drive-alive)
  sleep 5.5; local two; two=$(cat $a/.coffinate-drive-alive); is "written again" "$([ "$two" -gt "$one" ] && echo yes)" yes
  is "a missing drive isn't made" "$(ls $root/drives | grep -c missing)" 0; is "no files left open" "$(lsof -p "$(cat $root/drives/pid)" | grep -c drive-alive)" 0
  d do "pick Settings…" "tab Drives" "click drive_remove_0" >/dev/null; is "removed, with its file" "$(ls -A $a)" ""; d stop; }

notices() { part=notices; local f=$root/notices/x.part; mkdir -p $root/notices; echo 1 >$f; begin '{"t3":false}' COFFINATE_DRY_RUN=0
  d do "answer $f" "pick Keep Awake/While a File Downloads…" >/dev/null; rm $f; d cli status >/dev/null; sleep 0.3
  is "at the end" "$(d log)" "asked to notify
notice: Session ended | x.part is no longer downloading."
  d cli on 1h >/dev/null; d cli off >/dev/null; is "not for what the user does" "$(d log | wc -l | tr -d ' ')" 2; d stop; }

rm -f $root/failed; for p in ${@:-script drives notices}; do $p & done; wait; [ ! -e $root/failed ]
