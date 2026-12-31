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

echo '{"night_shift":true,"remote_wait":true,"lid":false,"t3_grace_minutes":0}' >"$dir/home/settings.json"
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
./drive.sh start COFFINATE_ASSERTIONS="$dir/apps" COFFINATE_TEST_AC=1 COFFINATE_T3="$dir/t3"
menu() { ./drive.sh do menu; }
menu | grep -F 'T3 Code waiting until'
check_wake() { ./drive.sh cli status --json | jq -e --argjson target "$1" '.next_wake == $target'; }
check_wake "$((now+1680))"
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
