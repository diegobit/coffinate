#!/bin/bash
# The terminal commands against a real instance, with real power assertions.
cd "$(dirname "$0")"; d=./drive.sh; bad=0
is() { if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1: got «$2», wanted «$3»"; bad=1; fi; }
none='held: none'; sys='held: PreventUserIdleSystemSleep'; both='held: PreventUserIdleDisplaySleep PreventUserIdleSystemSleep'
$d stop
is "status without the app" "$($d cli status; echo $?)" "Coffinate isn't running
1"
is "off without the app" "$($d cli off; echo $?)" "Coffinate isn't running
0"
is "a command without the app" "$($d cli -- bash -c 'echo hi; exit 7'; echo $?)" "hi
7"
is "help" "$($d cli help | head -1)" "Keeps this Mac awake."
$d cli on soon 2>/dev/null; is "a mistake" $? 2
mkdir -p "${COFFINATE_TEST_DIR:-/tmp/coffinate-test}/home"; echo '{"t3":false,"lid":false}' >"${COFFINATE_TEST_DIR:-/tmp/coffinate-test}/home/settings.json"
$d start; for _ in $(seq 40); do $d cli status >/dev/null && break; sleep 0.05; done
is "status at rest" "$($d cli status)" "Sleeping normally"; is "at rest" "$($d held)" "$none"
is "on 2h" "$($d cli on 2h | cut -c1-16)" "Awake for 2 h, u"; is "session" "$($d held)" "$both"
$d cli hold build >/dev/null; $d cli release build >/dev/null; is "a hold leaves the session" "$($d held)" "$both"
$d cli off >/dev/null; is "off" "$($d held)" "$none"
$d cli hold build --for 2s >/dev/null; is "hold" "$($d held)" "$sys"
sleep 2.6; is "the hold ran out" "$($d held)" "$none"
$d cli release build 2>/dev/null; is "nothing to release" $? 1
is "during a command" "$($d cli -- bash -c "$d held; exit 3"; echo $?)" "$sys
3"
sleep 0.3; is "after it" "$($d held)" "$none"
$d cli -- bash -c 'kill -9 $$' 2>/dev/null; is "a killed command" $? 137; sleep 0.3; is "after the kill" "$($d held)" "$none"
$d cli -- no-such-program 2>/dev/null; is "a missing program" $? 127
$d cli -- /etc/hosts 2>/dev/null; is "not a program" $? 126
is "its output and input" "$(echo in | $d cli -- cat)" "in"
is "json" "$($d cli status --json | python3 -c 'import json,sys; s=json.load(sys.stdin); print(s["running"], s["awake"], s["reasons"])')" "True False []"
is "nothing logged" "$($d log)" ""
$d stop
flag=${COFFINATE_TEST_DIR:-/tmp/coffinate-test}/refuse-power
touch "$flag"
$d start COFFINATE_TEST_REFUSE_POWER="$flag"
$d do rightclick >/dev/null
is "refused power has no assertion" "$($d held)" "$none"
is "refused power shown in menu" "$($d do menu | head -1)" "Sleep protection unavailable  (text)"
is "refused power shown in JSON" "$($d cli status --json | jq -r '[.awake,.display_awake,.protection,(.problems|length>0)]|@csv')" 'false,false,"off",true'
rm "$flag"
$d cli status >/dev/null
is "retry restores assertions" "$($d held)" "$both"
touch "$flag"
$d cli on 3h >/dev/null
is "refused renewal preserves existing assertions" "$($d held)" "$both"
rm "$flag"
$d stop; exit $bad
