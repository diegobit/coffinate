#!/bin/bash
# Real menu and SQLite, isolated hook configs, no administrator changes.
set -euo pipefail
cd "$(dirname "$0")"
export COFFINATE_TEST_DIR=$(mktemp -d /tmp/coffinate-smart.XXXXXX)
dir=$COFFINATE_TEST_DIR
trap './drive.sh stop; rm -rf "$dir"' EXIT
mkdir -p "$dir/home/sqlite" "$dir/home/claude" "$dir/t3"
clang wake.c -Wall -Werror -framework CoreFoundation -o "$dir/test-wake"
"$dir/test-wake"
echo "ok   native helper preserves other apps’ wakes"
hooks=../build/test/Coffinate.app/Contents/MacOS/coffinate-hooks
config() { COFFINATE_HOME="$dir/home" COFFINATE_DRY_RUN=1 "$hooks" "$@"; }
echo '{"other":true,"hooks":{"Stop":[{"hooks":[{"type":"command","command":"echo mine"}]}]}}' >"$dir/original"
ln -s "$dir/original" "$dir/home/claude/settings.json"
config claude connect
cp "$dir/original" "$dir/installed"
config claude connect
cmp "$dir/original" "$dir/installed"
test -L "$dir/home/claude/settings.json"
config claude disconnect
jq -e '.other and (.hooks.Stop[0].hooks[0].command == "echo mine") and (.hooks|length==1)' "$dir/original"
echo broken >"$dir/original"
if config claude connect; then exit 1; fi
test "$(cat "$dir/original")" = broken
config codex connect
test "$(config codex status)" = connected
config codex disconnect
echo "ok   hook install, idempotency, symlinks, preservation and removal"

echo '{"night_shift":true,"remote_wait":true,"lid":false,"t3_grace_minutes":0,"battery_floor":0}' >"$dir/home/settings.json"
now=$(date +%s)
sql() { sqlite3 "$dir/t3/statev2.sqlite" "$1"; }
sql "CREATE TABLE scheduled_tasks(enabled INTEGER,next_run_at TEXT,last_run_at TEXT);
CREATE TABLE orchestration_v2_projection_runs(thread_id TEXT,status TEXT);
CREATE TABLE orchestration_v2_projection_runtime_requests(thread_id TEXT,status TEXT,kind TEXT,created_at TEXT);
INSERT INTO scheduled_tasks VALUES(1,datetime($now+3600,'unixepoch'),NULL),(0,datetime($now+300,'unixepoch'),NULL),(1,NULL,NULL);
INSERT INTO orchestration_v2_projection_runs VALUES('a','running');
INSERT INTO orchestration_v2_projection_runtime_requests VALUES('a','pending','command',datetime($now,'unixepoch'));"
echo "{\"pid\":$$,\"startedAt\":\"$(date -u +%FT%T.000Z)\"}" >"$dir/t3/server-runtime.json"
db="$dir/home/sqlite/codex.db"
sqlite3 "$db" "CREATE TABLE automations(status TEXT,next_run_at INTEGER,last_run_at INTEGER,execution_environment TEXT);
INSERT INTO automations VALUES('ACTIVE',($now+1800)*1000,NULL,'local'),('ACTIVE',($now+900)*1000,NULL,'cloud');"
echo "com.openai.codex 0" >"$dir/apps"
./drive.sh start COFFINATE_ASSERTIONS="$dir/apps" COFFINATE_T3="$dir/t3"
./drive.sh do "power ac" >/dev/null
menu() { ./drive.sh do menu; }
menu | grep -F 'T3 Code waiting until'
check_wake() { ./drive.sh cli status --json | jq -e --argjson target "$1" '.next_wake == $target'; }
check_wake "$((now+1680))"
night="pick Night Shift"
./drive.sh do "$night/Next Time I Unplug" "power battery" >/dev/null
check_wake "$((now+1680))"
menu | grep -F 'Also wakes on battery (until plugged in)'
menu | grep -F '[x] Until I Plug Back In'
./drive.sh do "power ac" menu | grep -F '[x] Off'
menu | grep -F 'Wakes only while plugged in'
check_wake "$((now+1680))"
./drive.sh do "power battery" >/dev/null
check_wake 0
menu | grep -F 'No wake for '
menu | grep -F 'not plugged in'
./drive.sh do "$night/Until I Plug Back In" >/dev/null
check_wake "$((now+1680))"
./drive.sh do "$night/Off" >/dev/null
check_wake 0
./drive.sh do "$night/Always" >/dev/null
check_wake "$((now+1680))"
menu | grep -F 'Also wakes on battery'
./drive.sh do "$night/Off" "power ac" >/dev/null
check_wake "$((now+1680))"
echo "ok   one battery interval, early cancellation and persistent battery wakes"
sqlite3 "$db" "ALTER TABLE automations RENAME TO unavailable"
menu | grep 'Codex schedules unavailable'
check_wake "$((now+1680))"
sqlite3 "$db" "ALTER TABLE unavailable RENAME TO automations"
sqlite3 "$db" "UPDATE automations SET status='PAUSED'"
menu | grep 'Next wake'
check_wake "$((now+3480))"
sql "ALTER TABLE scheduled_tasks RENAME TO unavailable"
menu | grep 'T3 Code schedules unavailable'
check_wake "$((now+3480))"
sql "ALTER TABLE unavailable RENAME TO scheduled_tasks"
sql "UPDATE scheduled_tasks SET enabled=0"
menu >/dev/null
check_wake 0
sql "INSERT INTO scheduled_tasks VALUES(1,datetime($now+90,'unixepoch'),NULL)"
menu | grep 'Scheduled run'
./drive.sh cli off
test "$(./drive.sh held)" = 'held: none'
echo "ok   approval, earliest local wake, rescheduling, cancellation, bridge and mute"

# A late wake may see only a recent due date and no future date.
./drive.sh stop
sql "DELETE FROM orchestration_v2_projection_runs;
UPDATE scheduled_tasks SET next_run_at=datetime($now-30,'unixepoch') WHERE enabled=1"
./drive.sh start COFFINATE_ASSERTIONS="$dir/apps" COFFINATE_TEST_AC=1 COFFINATE_T3="$dir/t3"
menu | grep 'Scheduled run'
check_wake 0
echo "ok   late startup with no later task"

# An ordinary T3 thread must not consume the scheduled launch. Only the
# scheduled message hands off, even if its task row has already disappeared.
sql "ALTER TABLE orchestration_v2_projection_runs ADD COLUMN requested_at TEXT;
ALTER TABLE orchestration_v2_projection_runs ADD COLUMN payload_json TEXT;
DELETE FROM scheduled_tasks;
INSERT INTO orchestration_v2_projection_runs VALUES('scheduled','running',datetime('now'),json_object('userMessageId','manual'))"
sleep 5.2
menu >/dev/null
./drive.sh cli status --json | jq -e '([.reasons[].kind]|sort) == ["night","t3"]'
sql "UPDATE orchestration_v2_projection_runs SET payload_json=json_object('userMessageId','scheduled-task-message:example:scheduled')"
./drive.sh cli status --json | jq -e '[.reasons[].kind] == ["t3"]'
echo "ok   T3 scheduled start hands off to ordinary tracking"

# A muted scheduled run cannot consume another launch, even with eligible
# manual work available. The next eligible scheduled run can.
sql "ALTER TABLE orchestration_v2_projection_runs ADD COLUMN run_id TEXT;
UPDATE orchestration_v2_projection_runs SET run_id='A', requested_at=datetime('now')"
./drive.sh cli off >/dev/null
sql "INSERT INTO scheduled_tasks VALUES(1,datetime('now','-2 seconds'),NULL);
INSERT INTO orchestration_v2_projection_runs VALUES('manual','running',datetime('now'),NULL,'B')"
sleep 5.2
menu >/dev/null
./drive.sh cli status --json | jq -e '([.reasons[].kind]|sort) == ["night","t3"]'
sql "DELETE FROM scheduled_tasks"
menu >/dev/null
./drive.sh cli status --json | jq -e '([.reasons[].kind]|sort) == ["night","t3"]'
sql "UPDATE orchestration_v2_projection_runs SET payload_json=json_object('userMessageId','scheduled-task-message:example:scheduled') WHERE run_id='B'"
./drive.sh cli status --json | jq -e '[.reasons[].kind] == ["t3"]'
echo "ok   only eligible T3 runs can consume the scheduled launch"

./drive.sh stop
sql "DELETE FROM orchestration_v2_projection_runs"
sqlite3 "$db" "CREATE TABLE automation_runs(thread_id TEXT,created_at INTEGER);
UPDATE automations SET status='ACTIVE',next_run_at=(unixepoch()-5)*1000 WHERE execution_environment='local';
INSERT INTO automation_runs VALUES('job',unixepoch()*1000)"
./drive.sh start COFFINATE_ASSERTIONS="$dir/apps" COFFINATE_TEST_AC=1 COFFINATE_T3="$dir/t3"
menu | grep 'Scheduled run'
sqlite3 "$db" "UPDATE automations SET status='PAUSED'"
menu >/dev/null
for sid in manual job; do
  printf '{"hook_event_name":"UserPromptSubmit","session_id":"%s"}' "$sid" |
    env -u T3CODE_THREAD_ID -u T3_THREAD_ID -u T3_ACP_MCP_NODE ./drive.sh cli hook codex
  if [[ $sid == manual ]]; then
    ./drive.sh cli status --json | jq -e '([.reasons[].kind]|sort) == ["hook","night"]'
  fi
done
./drive.sh cli status --json | jq -e '[.reasons[].kind] == ["hook"]'
echo "ok   only the matching Codex automation hook consumes the launch"

# Zero grace still takes a separate, fresh snapshot after the final hook reply.
# The dry-run dispatcher logs sleep requests but never calls IOPMSleepSystem.
./drive.sh stop
echo '{"sleep_after_work":true,"t3_grace_minutes":0,"lid":false,"opencode":false}' >"$dir/home/settings.json"
sql "DELETE FROM scheduled_tasks"
./drive.sh start COFFINATE_TEST_AWAY="$dir/blocker" COFFINATE_T3="$dir/t3" COFFINATE_ASSERTIONS="$dir/apps"
menu >/dev/null
turn() {
  for event in UserPromptSubmit Stop; do
    printf '{"hook_event_name":"%s","session_id":"smart"}' "$event" |
      env -u T3CODE_THREAD_ID -u T3_THREAD_ID -u T3_ACP_MCP_NODE ./drive.sh cli hook claude
  done
}
turn
sleep 1.5
./drive.sh cli status >/dev/null
test "$(grep -c 'action: Action.SleepAfterWork' "$dir/log")" = 1
sql "INSERT INTO scheduled_tasks VALUES(1,datetime('now','+2 minutes'),NULL)"
turn
sleep 1.5
./drive.sh cli status >/dev/null
test "$(grep -c 'action: Action.SleepAfterWork' "$dir/log")" = 1
sql "DELETE FROM scheduled_tasks"
touch "$dir/blocker"
turn
sleep 1.5
./drive.sh cli status >/dev/null
test "$(grep -c 'action: Action.SleepAfterWork' "$dir/log")" = 1
rm "$dir/blocker"
turn
./drive.sh do "note NSWorkspaceDidWakeNotification" >/dev/null
sleep 1.5
./drive.sh cli status >/dev/null
test "$(grep -c 'action: Action.SleepAfterWork' "$dir/log")" = 1
echo "ok   one sleep request, nearby job without Night Shift, other app assertion and wake vetoes"

# A locked Mac shows a live countdown. Returning clears it without another menu click.
./drive.sh stop
echo '{"sleep_after_work":true,"t3_grace_minutes":1,"lid":false,"opencode":false}' >"$dir/home/settings.json"
./drive.sh start COFFINATE_TEST_AWAY="$dir/blocker" COFFINATE_T3="$dir/t3" COFFINATE_ASSERTIONS="$dir/apps"
menu >/dev/null
turn
menu | grep -E '^Releasing in [0-9]+s'
first=$(./drive.sh do "tracking 1" headline)
sleep 1.4
second=$(./drive.sh do headline)
test "$first" != "$second"
./drive.sh do "desk 1" headline | grep 'Sleeping normally'
./drive.sh do "tracking 0" >/dev/null
test "$(./drive.sh held)" = 'held: none'
turn
test "$(./drive.sh held)" = 'held: none'
./drive.sh do "desk 0" >/dev/null
test "$(./drive.sh held)" = 'held: none'
echo "ok   countdown ticks while open, return cancels it, no delay at desk or on relock"

# With the normal one-minute preference, T3 should release on the first idle read.
sql "INSERT INTO orchestration_v2_projection_runs VALUES('local','running',datetime('now'),NULL,'local')"
./drive.sh stop
./drive.sh start COFFINATE_TEST_AWAY="$dir/blocker" COFFINATE_T3="$dir/t3" COFFINATE_ASSERTIONS="$dir/apps"
./drive.sh do "desk 1" menu "tracking 1" | grep 'Awake: T3 Code, 1 thread'
sql "UPDATE orchestration_v2_projection_runs SET status='completed' WHERE thread_id='local'"
sleep 6
./drive.sh do headline "tracking 0" | grep 'Sleeping normally'
test "$(./drive.sh held)" = 'held: none'
echo "ok   T3 releases at the desk without waiting out the saved minute"

# Closed-lid release checks for imminent local jobs even when Night Shift is off.
./drive.sh stop
cat >"$dir/lid-tool" <<'TOOL'
#!/bin/bash
cd "$(dirname "$0")" || exit 1
echo "$1" >>lid-calls
case $1 in
  state) cat lid-now ;;
  0|1) echo "$1" >lid-now ;;
  guard) ;;
  sleep) ;;
esac
TOOL
chmod +x "$dir/lid-tool"; echo 0 >"$dir/lid-now"; : >"$dir/lid-calls"
echo '{"night_shift":false,"sleep_after_work":false,"lid":true,"t3":true,"opencode":false}' >"$dir/home/settings.json"
touch "$dir/home/test-lid-closed"
sql "DELETE FROM scheduled_tasks; INSERT INTO scheduled_tasks VALUES(1,datetime('now','+2 minutes'),NULL)"
./drive.sh start COFFINATE_LID_TOOL="$dir/lid-tool" COFFINATE_T3="$dir/t3" COFFINATE_ASSERTIONS="$dir/apps"
./drive.sh cli on 1h >/dev/null
for _ in $(seq 80); do ./drive.sh cli status --json | jq -e '.lid' >/dev/null && break; sleep 0.05; done
./drive.sh cli off >/dev/null
for _ in $(seq 80); do ./drive.sh cli status --json | jq -e '.lid==false' >/dev/null && break; sleep 0.05; done
test "$(grep -c ^sleep "$dir/lid-calls")" = 0
echo "ok   closed-lid release skips sleep when a local job is imminent even with Night Shift off"
