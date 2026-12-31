#!/bin/bash
# OpenCode (SQLite + WAL + PID/archived/fallback fixes) and official CLI agent hooks (`coffinate hook`).
cd "$(dirname "$0")"; d=./drive.sh; bad=0; dir=${COFFINATE_TEST_DIR:-/tmp/coffinate-test}
oc=$dir/opencode; af=$dir/assertions.txt
is() { if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1: got «$2», wanted «$3»"; bad=1; fi; }
says() { $d do menu | awk '/^-$/{exit} /^   (Watching|Soft|Hard) /{next} {sub(/  \(text\)$/,""); print}'; }
sql() { sqlite3 "$oc/opencode.db" "$1"; }
svc() { printf '{"pid":%s,"url":"http://127.0.0.1:49374","password":"secret"}\n' "$1" >"$oc/service.json"; }
begin() { $d start COFFINATE_T3="$dir/no-t3" COFFINATE_OPENCODE="$oc" COFFINATE_ASSERTIONS="$af"; for _ in $(seq 40); do $d cli status >/dev/null && break; sleep 0.05; done; }
hook() { printf '%s' "$2" | env -u T3CODE_THREAD_ID -u T3_THREAD_ID -u T3_ACP_MCP_NODE COFFINATE_HOME="$dir/home" COFFINATE_DRY_RUN=1 "${@:3}" "$PWD/../build/test/Coffinate.app/Contents/MacOS/coffinate" hook "$1"; }

rm -f "$dir/home/claude/settings.json"
mkdir -p "$dir/home" "$oc"; rm -f "$oc"/* "$af"
echo '{"t3":false,"t3_grace_minutes":0}' >"$dir/home/settings.json"
$d stop

# Hook is silent and exits 0 even when Coffinate is stopped
out=$(hook claude '{"hook_event_name":"UserPromptSubmit","session_id":"s0"}')
is "hook silent when app stopped" "$?$out" "0"

begin; is "all quiet when absent" "$(says)" "Sleeping normally"

# 1. OpenCode: active sessions, excludes suspended & archived, DB 0 not overridden by Desktop assertion
sql "PRAGMA journal_mode=WAL; CREATE TABLE session_v2(id TEXT, time_busy INTEGER, time_idle INTEGER, time_suspended INTEGER, time_archived INTEGER);
 INSERT INTO session_v2 VALUES('a',200,100,NULL,NULL),('b',200,NULL,NULL,NULL),('c',200,300,NULL,NULL),('d',200,100,250,NULL),('e',200,100,NULL,250);" >/dev/null
sleep 60 & alive=$!; svc $alive
exec 3< <(sqlite3 "$oc/opencode.db" "SELECT 1; SELECT 1 FROM (WITH RECURSIVE x(n) AS (SELECT 1) SELECT n FROM x);" ".shell sleep 25"); sleep 0.2
$d do "note NSWorkspaceDidLaunchApplicationNotification" >/dev/null
is "OpenCode created after launch" "$($d held)" "held: PreventUserIdleSystemSleep"
begin; is "opencode two active (archived excluded)" "$(says)" "Awake: OpenCode, 2 sessions"; is "opencode held" "$($d held)" "held: PreventUserIdleSystemSleep"

# Toggle off then on without restarting: must re-read immediately
$d do "pick Keep Awake/While OpenCode Works" >/dev/null
is "opencode toggled off" "$(says)" "Sleeping normally"
$d do "pick Keep Awake/While OpenCode Works" >/dev/null
is "opencode toggled back on" "$(says)" "Awake: OpenCode, 2 sessions"

# Valid 0 from SQLite must NOT be overridden by Desktop assertion
sql "UPDATE session_v2 SET time_idle=250 WHERE id IN ('a','b')"
printf 'ai.opencode.desktop 1\n' >"$af"
begin; is "opencode DB 0 beats desktop assertion" "$(says)" "Sleeping normally"; is "opencode released" "$($d held)" "held: none"
rm -f "$af"

sleep 1; sql "UPDATE session_v2 SET time_busy=400 WHERE id='a'"; echo "     (waiting for the pause between OpenCode readings)"
sleep 3.5; is "opencode noticed via WAL" "$($d held)" "held: PreventUserIdleSystemSleep"
$d do "pick Turn Off" >/dev/null; is "opencode muted by hand" "$($d held)" "held: none"
is "muted opencode is unchecked in menu" "$($d do menu | grep -c '^\[x\] Keep Awake While OpenCode Works')" 0
is "muted opencode hides Watching line" "$($d do menu | grep -c 'Watching OpenCode')" 0
$d do "pick Keep Awake While OpenCode Works" >/dev/null
is "clicking unchecked item resumes opencode" "$($d held)" "held: PreventUserIdleSystemSleep"
# Start a timed session alongside OpenCode, then deselect only the timed session
$d do "pick Keep Awake/30 min" >/dev/null
is "active session shows checked exact duration" "$($d do menu | grep -c '^\[x\] Keep Awake for 30 min')" 1
$d do "pick Keep Awake for 30 min" >/dev/null
is "deselecting session keeps opencode awake" "$(says)" "Awake: OpenCode, 1 session"
is "deselecting session drops display assertion" "$($d held)" "held: PreventUserIdleSystemSleep"
$d do rightclick >/dev/null
is "right-click turns off awake opencode" "$($d held)" "held: none"

# Recycled PID: service.json mtime older than process start -> ignored
touch -t 202001010000 "$oc/service.json"
begin; is "opencode recycled pid ignored" "$(says)" "Sleeping normally"

svc 99999999; begin; is "opencode service dead" "$(says)" "Sleeping normally"
svc $alive; sql "ALTER TABLE session_v2 RENAME COLUMN time_busy TO busy_at"
begin; is "opencode schema changed" "$(says)" "Sleeping normally
⚠︎ OpenCode's state can't be read: no such column: time_busy"; is "nothing held on unreadable" "$($d held)" "held: none"
printf 'ai.opencode.desktop 1\n' >"$af"
begin; is "opencode fallback on unreadable DB" "$(says)" "Awake: OpenCode"; is "fallback held" "$($d held)" "held: PreventUserIdleSystemSleep"
rm -f "$oc"/* "$af"

# Absent DB + Desktop launches idle, then asserts without restarting or opening menu
begin
printf 'ai.opencode.desktop 0\n' >"$af"
$d do "note NSWorkspaceDidLaunchApplicationNotification" >/dev/null
is "desktop launched idle" "$($d held)" "held: none"
printf 'ai.opencode.desktop 1\n' >"$af"
$d do "note NSWorkspaceDidLaunchApplicationNotification" >/dev/null
is "desktop assertion detected without menu" "$($d held)" "held: PreventUserIdleSystemSleep"
rm -f "$af"

# 2. Official CLI agent hooks (`coffinate hook claude|codex`)
begin
prefix=$(printf '%047d' 0)
for suffix in é1 é2; do
  hook codex "{\"hook_event_name\":\"UserPromptSubmit\",\"session_id\":\"$prefix$suffix\"}"
done
is "distinct UTF-8 session IDs" "$(says)" "Awake: Codex, 2 sessions"
for suffix in é1 é2; do
  hook codex "{\"hook_event_name\":\"Stop\",\"session_id\":\"$prefix$suffix\"}"
done
is "both UTF-8 sessions released" "$($d held)" "held: none"
out=$(hook claude '{"hook_event_name":"UserPromptSubmit","session_id":"s1"}')
is "hook start silent" "$?$out" "0"
hook claude '{"hook_event_name":"UserPromptSubmit","session_id":"s2"}'
is "claude two hook sessions" "$(says)" "Awake: Claude Code, 2 sessions"
is "hook held" "$($d held)" "held: PreventUserIdleSystemSleep"
kinds=$($d cli status --json | python3 -c 'import sys,json; print(",".join(r["kind"] for r in json.load(sys.stdin)["reasons"]))')
is "hook json kind" "$kinds" "hook"
hook claude '{"hook_event_name":"Stop","session_id":"s1"}'
is "claude one session left" "$(says)" "Awake: Claude Code"
$d do "pick Turn Off" >/dev/null
hook claude '{"hook_event_name":"PreToolUse","session_id":"s2"}'
is "turn off mute survives renewal" "$(says)" "Sleeping normally"
hook claude '{"hook_event_name":"UserPromptSubmit","session_id":"s2"}'
is "new prompt clears mute" "$(says)" "Awake: Claude Code"
hook claude '{"hook_event_name":"PermissionRequest","session_id":"s2"}'
is "permission request pauses turn" "$(says)" "Sleeping normally"
hook claude '{"hook_event_name":"PostToolUse","session_id":"s2"}'
is "tool use resumes after approval" "$(says)" "Awake: Claude Code"
hook claude '{"hook_event_name":"Stop","session_id":"s2"}'
is "stop ends resumed turn" "$(says)" "Sleeping normally"

# Large payload (>64 KiB) parses cleanly without truncation
big=$(python3 -c 'import json; print(json.dumps({"hook_event_name":"UserPromptSubmit","session_id":"big1","prompt":"x"*90000}))')
hook claude "$big"
is "large >64KiB hook payload works" "$(says)" "Awake: Claude Code"
hook claude '{"hook_event_name":"Stop","session_id":"big1"}'

# Skips cleanly inside T3 Code
hook codex '{"hook_event_name":"UserPromptSubmit","session_id":"t3s"}' T3CODE_THREAD_ID=1
is "hook skipped inside T3" "$(says)" "Sleeping normally"

# Crash cleanup via ancestor PID
sleep 60 & crashed=$!
hook codex '{"hook_event_name":"UserPromptSubmit","session_id":"c1"}' COFFINATE_HOOK_PID=$crashed
is "codex active" "$(says)" "Awake: Codex"
kill -9 $crashed; wait $crashed 2>/dev/null || true; sleep 0.3
is "crash releases hook" "$(says)" "Sleeping normally"

# Connect button in Settings -> AI Agents (inline confirmation, no modal dialog)
lbl=$($d do "pick Settings…" "tab AI Agents" "click connect_claude" "control hook_feedback_label" | grep '^LABEL hook_feedback_label')
is "connect inline feedback" "$(printf '%s' "$lbl" | grep -c 'Hooks installed')" 1
$d do "close-settings" >/dev/null

kill $alive 2>/dev/null || true; exec 3<&-; $d stop; exit $bad
