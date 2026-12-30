#!/bin/bash
# OpenCode, Claude Desktop and ChatGPT sensors against made-up databases, services and assertions.
cd "$(dirname "$0")"; d=./drive.sh; bad=0; dir=${COFFINATE_TEST_DIR:-/tmp/coffinate-test}
oc=$dir/opencode; af=$dir/assertions.txt
is() { if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1: got «$2», wanted «$3»"; bad=1; fi; }
says() { $d do menu | awk '/^-$/{exit} {sub(/  \(text\)$/,""); print}'; }
sql() { sqlite3 "$oc/opencode.db" "$1"; }
svc() { printf '{"pid":%s,"url":"http://127.0.0.1:49374","password":"secret"}\n' "$1" >"$oc/service.json"; }
begin() { $d start COFFINATE_T3="$dir/no-t3" COFFINATE_OPENCODE="$oc" COFFINATE_ASSERTIONS="$af"; for _ in $(seq 40); do $d cli status >/dev/null && break; sleep 0.05; done; }

mkdir -p "$dir/home" "$oc"; rm -f "$oc"/* "$af"
echo '{"t3":false,"t3_grace_minutes":0}' >"$dir/home/settings.json"
$d stop; begin; is "all quiet when absent" "$(says)" "Sleeping normally"

# 1. OpenCode: read-only SQLite + WAL wake + suspended exclusion + dead service + Desktop fallback
sql "PRAGMA journal_mode=WAL; CREATE TABLE session_v2(id TEXT, time_busy INTEGER, time_idle INTEGER, time_suspended INTEGER);
 INSERT INTO session_v2 VALUES('a',200,100,NULL),('b',200,NULL,NULL),('c',200,300,NULL),('d',200,100,250);" >/dev/null
sleep 60 & alive=$!; svc $alive
exec 3< <(sqlite3 "$oc/opencode.db" "SELECT 1; SELECT 1 FROM (WITH RECURSIVE x(n) AS (SELECT 1) SELECT n FROM x);" ".shell sleep 25"); sleep 0.2
begin; is "opencode two active sessions" "$(says)" "Awake: OpenCode, 2 sessions"; is "opencode held" "$($d held)" "held: PreventUserIdleSystemSleep"
sql "UPDATE session_v2 SET time_idle=250 WHERE id IN ('a','b')"
begin; is "opencode finished" "$(says)" "Sleeping normally"; is "opencode released" "$($d held)" "held: none"
sleep 1; sql "UPDATE session_v2 SET time_busy=400 WHERE id='a'"; echo "     (waiting for the pause between OpenCode readings)"
sleep 21.5; is "opencode noticed via WAL" "$($d held)" "held: PreventUserIdleSystemSleep"
$d do "pick Turn Off" >/dev/null; is "opencode muted by hand" "$($d held)" "held: none"
svc 99999999; begin; is "opencode service dead" "$(says)" "Sleeping normally"
svc $alive; sql "ALTER TABLE session_v2 RENAME COLUMN time_busy TO busy_at"
begin; is "opencode schema changed" "$(says)" "Sleeping normally
⚠︎ OpenCode's state can't be read: no such column: time_busy"; is "nothing held on unreadable" "$($d held)" "held: none"
printf 'ai.opencode.desktop 1\n' >"$af"
begin; is "opencode desktop assertion fallback" "$(says)" "Awake: OpenCode"; is "fallback held" "$($d held)" "held: PreventUserIdleSystemSleep"
rm -f "$oc"/* "$af"

# 2. Claude Desktop and ChatGPT via macOS power assertions
printf 'com.anthropic.claudefordesktop 0\ncom.openai.codex 0\n' >"$af"
begin; is "claude and chatgpt idle" "$(says)" "Sleeping normally"
printf 'com.anthropic.claudefordesktop 1\n' >"$af"
begin; is "claude asserting" "$(says)" "Awake: Claude Desktop"; is "claude held" "$($d held)" "held: PreventUserIdleSystemSleep"
printf 'com.anthropic.claudefordesktop 1\ncom.openai.codex 1\n' >"$af"
begin; is "claude and chatgpt both" "$(says)" "Awake: Claude Desktop
   Claude Desktop
   ChatGPT"
kinds=$($d cli status --json | python3 -c 'import sys,json; print(",".join(r["kind"] for r in json.load(sys.stdin)["reasons"]))')
is "status json kinds" "$kinds" "claude,chatgpt"
printf 'com.openai.chat 1\n' >"$af"
begin; is "chatgpt legacy bundle id" "$(says)" "Awake: ChatGPT"
$d do "pick Stay Awake While Working/ChatGPT" >/dev/null
is "chatgpt toggled off in menu" "$(says)" "Sleeping normally"; is "released after toggle" "$($d held)" "held: none"

# 3. GitHub Copilot (VS Code / Insiders), Cursor and Antigravity (App / IDE)
printf 'com.microsoft.VSCode 1\ncom.todesktop.230313mzl4w4u92 1\ncom.google.antigravity 1\n' >"$af"
begin; is "copilot cursor antigravity all" "$(says)" "Awake: GitHub Copilot
   GitHub Copilot
   Cursor
   Antigravity"
kinds=$($d cli status --json | python3 -c 'import sys,json; print(",".join(r["kind"] for r in json.load(sys.stdin)["reasons"]))')
is "status json new kinds" "$kinds" "copilot,cursor,antigravity"
printf 'com.microsoft.VSCodeInsiders 1\ncom.google.antigravity-ide 1\n' >"$af"
begin; kinds=$($d cli status --json | python3 -c 'import sys,json; print(",".join(r["kind"] for r in json.load(sys.stdin)["reasons"]))')
is "insiders and antigravity-ide" "$kinds" "copilot,antigravity"
$d do "pick Stay Awake While Working/GitHub Copilot" "pick Stay Awake While Working/Antigravity" >/dev/null
is "toggled off copilot and antigravity" "$(says)" "Sleeping normally"; is "released after toggles" "$($d held)" "held: none"

kill $alive; exec 3<&-; $d stop; exit $bad
