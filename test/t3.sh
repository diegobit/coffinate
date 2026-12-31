#!/bin/bash
# The T3 Code sensor against a made-up database and server.
cd "$(dirname "$0")"; d=./drive.sh; bad=0; dir=${COFFINATE_TEST_DIR:-/tmp/coffinate-test}; t3=$dir/t3
is() { if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1: got «$2», wanted «$3»"; bad=1; fi; }
says() { $d do menu | awk '/^-$/{exit} /^   (Watching|Soft|Hard) /{next} {sub(/  \(text\)$/,""); print}'; }
sql() { sqlite3 "$t3/statev2.sqlite" "$1"; }
server() { python3 -c "import json,datetime; print(json.dumps({'pid':$1,'startedAt':(datetime.datetime.now(datetime.timezone.utc)+datetime.timedelta(seconds=$2)).strftime('%Y-%m-%dT%H:%M:%S.000Z'),'other':1}))" >"$t3/server-runtime.json"; }
# Settings with no grace, so an end shows at once
begin() { $d start COFFINATE_T3="$t3" || exit 1; }
mkdir -p "$dir/home" "$t3"; rm -f "$t3"/*; echo '{"t3_grace_minutes":0}' >"$dir/home/settings.json"
$d stop; begin; is "T3 was never here" "$(says)" "Sleeping normally"
sql "PRAGMA journal_mode=WAL; CREATE TABLE orchestration_v2_projection_runs(thread_id TEXT, status TEXT); CREATE TABLE orchestration_v2_projection_runtime_requests(thread_id TEXT, kind TEXT, status TEXT);
 INSERT INTO orchestration_v2_projection_runs VALUES('a','running'),('a','completed'),('b','queued'),('c','failed'),('d','waiting');" >/dev/null
sleep 120 & alive=$!; server $alive 1
exec 3< <(sqlite3 "$t3/statev2.sqlite" "SELECT 1; SELECT 1 FROM (WITH RECURSIVE x(n) AS (SELECT 1) SELECT n FROM x);" ".shell sleep 25"); sleep 0.2  # keeps the WAL file there, as T3 does
$d do "note NSWorkspaceDidLaunchApplicationNotification" >/dev/null
is "T3 created after launch" "$($d held)" "held: PreventUserIdleSystemSleep"
begin; is "two threads" "$(says)" "Awake: T3 Code, 2 threads"; is "held" "$($d held)" "held: PreventUserIdleSystemSleep"
sql "INSERT INTO orchestration_v2_projection_runtime_requests VALUES('a','command','pending'),('b','auth_refresh','pending'),('b','dynamic_tool_call','pending')"
begin; is "one waits for an answer" "$(says)" "Awake: T3 Code, 1 thread"
sql "UPDATE orchestration_v2_projection_runs SET status='completed' WHERE thread_id='b'"
begin; is "the other finished" "$(says)" "Sleeping normally"; is "let go" "$($d held)" "held: none"
sleep 1; sql "INSERT INTO orchestration_v2_projection_runs VALUES('e','starting')"; echo "     (waiting for the pause between readings)"
sleep 3.5; is "noticed by itself" "$($d held)" "held: PreventUserIdleSystemSleep"
$d do "pick Turn Off" >/dev/null; is "turned off by hand" "$($d held)" "held: none"
server $alive -100; begin; is "another process has the number" "$(says)" "Sleeping normally"
server 99999999 1; begin; is "the server is dead" "$(says)" "Sleeping normally"
server $alive 1; sql "ALTER TABLE orchestration_v2_projection_runs RENAME COLUMN status TO state"
begin; is "the format changed" "$(says)" "Sleeping normally
⚠︎ T3 Code's state can't be read: no such column: r.status"; is "nothing held" "$($d held)" "held: none"
# A run stays running while T3 waits for an answer. Turn Off must distinguish these.
$d stop
sql "DROP TABLE orchestration_v2_projection_runs; DROP TABLE orchestration_v2_projection_runtime_requests;
CREATE TABLE orchestration_v2_projection_runs(run_id TEXT PRIMARY KEY,thread_id TEXT,status TEXT);
CREATE TABLE orchestration_v2_projection_runtime_requests(runtime_request_id TEXT,thread_id TEXT,kind TEXT,status TEXT,created_at TEXT);
INSERT INTO orchestration_v2_projection_runs VALUES('A','one','running');"
echo '{"t3_grace_minutes":0,"remote_wait":true,"opencode":false}' >"$dir/home/settings.json"
begin
is "A detected" "$(says)" "Awake: T3 Code, 1 thread"
$d cli off >/dev/null
sql "INSERT INTO orchestration_v2_projection_runtime_requests VALUES('q1','one','command','pending',datetime('now'));"
sleep 6
is "muted A waiting without menu" "$($d held)" "held: none"
sql "DELETE FROM orchestration_v2_projection_runtime_requests; INSERT INTO orchestration_v2_projection_runs VALUES('B','one','running')"
sleep 6
is "new run in same thread protected" "$($d held)" "held: PreventUserIdleSystemSleep"
is "B, not A" "$(says)" "Awake: T3 Code, 1 thread"
sql "UPDATE orchestration_v2_projection_runs SET status='completed' WHERE run_id='B'"
sleep 6
is "A still muted after B" "$($d held)" "held: none"
sql "INSERT INTO orchestration_v2_projection_runs VALUES('C','two','running')"
$d cli off >/dev/null
sleep 6
is "off bypasses cached snapshot" "$($d held)" "held: none"
sql "UPDATE orchestration_v2_projection_runs SET status='waiting' WHERE run_id='A';"
sleep 6
sql "UPDATE orchestration_v2_projection_runs SET status='running' WHERE run_id='A';"
sleep 6
is "waiting does not clear a mute" "$($d held)" "held: none"
sql "INSERT INTO orchestration_v2_projection_runs VALUES('D','three','running');
INSERT INTO orchestration_v2_projection_runtime_requests VALUES('qD','three','command','pending',datetime('now'));"
$d cli off >/dev/null
is "existing approval dismissed" "$($d held)" "held: none"
sql "DELETE FROM orchestration_v2_projection_runtime_requests"
sleep 6
is "dismissed approval resumes independently" "$($d held)" "held: PreventUserIdleSystemSleep"
is "only D protected" "$(says)" "Awake: T3 Code, 1 thread"
kill $alive; exec 3<&-; $d stop; exit $bad
