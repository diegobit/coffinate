#!/bin/bash
# End-to-end tests for Quick Settings, the native 5-tab Settings window, live sync, mainMenu,
# and visual screenshot capture in Light & Dark mode.
cd "$(dirname "$0")"; d=./drive.sh; bad=0; dir=${COFFINATE_TEST_DIR:-/tmp/coffinate-test}
shots=${COFFINATE_SHOTS:-/tmp/coffinate-settings-shots}
is() { if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1: got «$2», wanted «$3»"; bad=1; fi; }
has() { if printf '%s\n' "$2" | grep -Fq "$3"; then echo "ok   $1"; else echo "FAIL $1: missing «$3» in «$2»"; bad=1; fi; }

rm -f "$dir/home/codex/hooks.json"
mkdir -p "$dir/home" "$shots"
echo '{"t3":false,"opencode":false,"sound":"Coffin Lid","triggers":[{"name":"At least 1 display","on":true,"display_sleep":false,"all":[{"Displays":{"is":"AtLeast","count":1}}]}],"drives_on":false,"drives":[{"path":"/Volumes/Backup","always":false}]}' >"$dir/home/settings.json"
$d stop
$d start COFFINATE_T3="$dir/no-t3" COFFINATE_OPENCODE="$dir/no-oc" || exit 1

# 1. Slim menu + Quick Settings + invisible mainMenu (⌘W and Edit, no ⌘Q)
menu=$($d do menu)
has "slim menu has Quick Settings" "$menu" "Quick Settings"
has "slim menu has Settings…" "$menu" "Settings…"
has "top-level quick agent toggle" "$menu" "Keep Awake While T3 Code Works"
has "Keep Awake lists While T3 Code Works" "$menu" "While T3 Code Works"
has "Keep Awake lists While OpenCode Works" "$menu" "While OpenCode Works"
has "Keep Awake lists While Claude / Codex Work…" "$menu" "While Claude / Codex Work…"
is "slim menu has no old Settings submenu" "$(printf '%s\n' "$menu" | grep -cx 'Settings')" 0
mm=$($d do mainmenu)
has "mainMenu has Close Window ⌘W" "$mm" "Close Window [w]"
has "mainMenu has Copy ⌘C" "$mm" "Copy [c]"
is "mainMenu has no ⌘Q" "$(printf '%s\n' "$mm" | grep -c '\[q\]')" 0

# 2. Singleton Settings window + 5 tabs
$d do "pick Settings…" >/dev/null
tabs=$($d do tabs)
is "5 tabs created" "$tabs" "TABS General | Sessions | AI Agents | Triggers | Drives (selected: General)"
$d do "pick Settings…" >/dev/null
wins=$($d do windows | grep -c 'CoffinateWindow visible=1')
is "singleton window (only 1)" "$wins" 1

# 3. General tab: version label, sound popup & preview buttons, shortcut record & remove
ver=$(sed -n 's/.*VERSION: str = "\([^"]*\)".*/\1/p' ../src/core/version.blood)
has "General tab shows version and Blood credit" "$($d do 'control app_version')" "text=⚰️  Coffinate $ver    ·    Built with 🩸 Blood"
has "themed sound shows Play On" "$($d do 'control sound_preview_on')" "title=Play On state=0 enabled=1 hidden=0"
has "themed sound shows Play Off" "$($d do 'control sound_preview_off')" "title=Play Off state=0 enabled=1 hidden=0"
$d do "select sound_popup Glass" >/dev/null
has "system sound switches to Preview" "$($d do 'control sound_preview_on')" "title=Preview state=0 enabled=1 hidden=0"
has "system sound hides Play Off" "$($d do 'control sound_preview_off')" "hidden=1"
$d do "select sound_popup None" >/dev/null
has "None hides preview buttons" "$($d do 'control sound_preview_on')" "hidden=1"
$d do "select sound_popup Coffin Lid" >/dev/null

has "automatic sounds off by default" "$($d do 'control automatic_sounds')" "state=0"
$d do "click automatic_sounds" >/dev/null
has "General enables automatic sounds" "$($d do 'control automatic_sounds')" "state=1"
$d do "click automatic_sounds" >/dev/null
is "automatic sounds saved" "$(jq -r .automatic_sounds "$dir/home/settings.json")" false

# 4. Sessions tab: live sync with Quick Settings & AppleScript, unified battery, Move Pointer disables Screen Saver
$d do "tab Sessions" >/dev/null
has "display_sleep starts unchecked" "$($d do 'control display_sleep')" "state=0"
$d do "pick Quick Settings/Allow Display Sleep" >/dev/null
has "Quick Settings syncs into window" "$($d do 'control display_sleep')" "state=1"
$d do "event DsOf" >/dev/null
has "AppleScript syncs into window" "$($d do 'control display_sleep')" "state=0"
has "lid note follows the default floor" "$($d do 'control lid_note')" "Sleeps below 10% on battery or when the Mac gets hot."
$d do "select battery_mode Stay awake at any level" >/dev/null
has "lid note explains no floor" "$($d do 'control lid_note')" "Sleeps when the Mac gets hot. No battery limit is set."
$d do "select battery_mode Never on battery" >/dev/null
has "lid note follows AC only" "$($d do 'control lid_note')" "Sleeps on battery or when the Mac gets hot."
is "unified battery writes end_when_unplugged" "$(grep -c '"end_when_unplugged": true' "$dir/home/settings.json")" 1
$d do "select battery_mode Stay awake down to 20%" >/dev/null
is "unified battery clears end_when_unplugged" "$(grep -c '"end_when_unplugged": false' "$dir/home/settings.json")" 1
is "unified battery sets floor 20" "$(grep -c '"battery_floor": 20' "$dir/home/settings.json")" 1
has "lid note updates immediately" "$($d do 'control lid_note')" "Sleeps below 20% on battery or when the Mac gets hot."

has "screen saver enabled initially" "$($d do 'control saver_minutes')" "enabled=1"
$d do "select pointer_minutes After 5 min" >/dev/null
has "Move Pointer disables Screen Saver popup" "$($d do 'control saver_minutes')" "enabled=0"
$d do "select pointer_minutes Never" >/dev/null
has "disabling Move Pointer re-enables Screen Saver" "$($d do 'control saver_minutes')" "enabled=1"

# 5. AI Agents tab: live status + inline hook setup feedback
$d do "pick Quick Settings/Set Up Night Shift…" >/dev/null
has "Night Shift setup opens AI Agents" "$($d do tabs)" "selected: AI Agents"
has "automatic connections heading" "$($d do 'control automatic_detection')" "text=Automatic Detection"
has "hook connections heading" "$($d do 'control terminal_agent_hooks')" "text=Terminal Agent Hooks"
has "shared delay label" "$($d do 'control grace_label')" "Keep awake after any agent finishes while you’re away"
$d do "select grace_minutes 5 min" >/dev/null
is "shared delay saved" "$(jq -r .t3_grace_minutes "$dir/home/settings.json")" 5
$d do "select grace_minutes 1 min" >/dev/null
has "Night Shift scheduled wake option" "$($d do 'control night_shift')" "Wake for scheduled T3 Code and Codex tasks state=0"
has "battery wakes disabled before setup" "$($d do 'control night_shift_on_battery')" "state=0 enabled=0"
$d do "click night_shift" >/dev/null
has "battery wakes are opt-in" "$($d do 'control night_shift_on_battery')" "state=0 enabled=1"
quick="pick Quick Settings/Night Shift on Battery"
$d do "$quick/Until I Plug Back In" >/dev/null
has "temporary allowance visible in Settings" "$($d do 'control night_shift_on_battery')" "until I plug back in) state=1 enabled=1"
is "temporary allowance stays out of saved settings" "$(jq -r .night_shift_on_battery "$dir/home/settings.json")" false
$d do "click night_shift_on_battery" >/dev/null
has "Settings can clear temporary allowance" "$($d do menu)" "[x] Off"
$d do "click night_shift_on_battery" >/dev/null
has "Settings enables persistent battery wakes" "$($d do menu)" "[x] Always"
is "battery preference saved" "$(jq -r .night_shift_on_battery "$dir/home/settings.json")" true
$d do "tab Sessions" "select battery_mode Never on battery" "tab AI Agents" >/dev/null
has "Sessions overrides battery wakes" "$($d do 'control night_shift_on_battery')" "blocked by “Never on battery” in Sessions) state=1 enabled=0"
$d do "pick Quick Settings/Night Shift on Battery (Blocked in Sessions)…" >/dev/null
has "blocked shortcut opens Sessions" "$($d do tabs)" "selected: Sessions"
$d do "select battery_mode Stay awake down to 20%" "tab AI Agents" "$quick/Off" >/dev/null
has "Quick Settings disables battery wakes" "$($d do 'control night_shift_on_battery')" "state=0 enabled=1"
has "Smart Sleep is opt-in" "$($d do 'control sleep_after_work')" "state=0 enabled=1"
$d do "click sleep_after_work" >/dev/null
is "Smart Sleep preference saved" "$(jq -r .sleep_after_work "$dir/home/settings.json")" true
$d do "click remote_wait" >/dev/null
is "remote approval option saved" "$(jq -r .remote_wait "$dir/home/settings.json")" true
$d do "click remote_wait" >/dev/null
has "T3 status Off" "$($d do 'control t3_status')" "text=Off"
$d do "click t3" >/dev/null
has "T3 status Not found when on" "$($d do 'control t3_status')" "text=Not found"
$d do "click connect_codex" >/dev/null
has "Codex hooks installed inline" "$($d do 'control hook_feedback_label')" "Hooks installed"
$d do "close-settings" "pick Settings…" "tab AI Agents" >/dev/null
has "reopening restores hook instructions" "$($d do 'control hook_feedback_label')" "Connect adds hooks to your agent’s settings and keeps existing hooks."
has "Smart Sleep remains checked" "$($d do 'control sleep_after_work')" "state=1 enabled=1"
$d do "click sleep_after_work" >/dev/null
is "Smart Sleep can be disabled" "$(jq -r .sleep_after_work "$dir/home/settings.json")" false

# 6. Capture screenshots of all 5 tabs in Light and Dark mode (plus inline trigger builder)
for tab in General Sessions "AI Agents" Triggers Drives; do
  slug=$(printf '%s' "$tab" | tr ' A-Z' '-a-z')
  $d do "tab $tab" "settingspng $shots/${slug}-light.png light" "settingspng $shots/${slug}-dark.png dark" >/dev/null
done
$d do "tab Triggers" "click add_trigger" "select trigger_kind_pop The battery is at a level" \
  "settingspng $shots/triggers-builder-dark.png dark" "settingspng $shots/triggers-builder-light.png light" \
  "click trigger_builder_cancel" "tab Drives" >/dev/null

# 7. Esc (cancelOperation:) closes window; reopening remembers last tab (Drives)
$d do cancel-settings >/dev/null
is "Esc closes Settings window" "$($d do windows | grep -c 'CoffinateWindow visible=1')" 0
$d do "pick Settings…" >/dev/null
is "reopening remembers last tab" "$($d do tabs)" "TABS General | Sessions | AI Agents | Triggers | Drives (selected: Drives)"
$d do close-settings >/dev/null
is "Close closes Settings window" "$($d do windows | grep -c 'CoffinateWindow visible=1')" 0

# 8. Empty Triggers & Drives -> Quick Settings offers Set Up… opening the right tab
$d do "pick Settings…" "tab Triggers" "click trigger_remove_0" "tab Drives" "click drive_remove_0" "close-settings" >/dev/null
menu2=$($d do menu)
has "empty triggers shows Set Up Triggers…" "$menu2" "Set Up Triggers…"
has "empty drives shows Set Up Drive Alive…" "$menu2" "Set Up Drive Alive…"
$d do "pick Quick Settings/Set Up Triggers…" >/dev/null
is "Set Up Triggers opens Triggers tab" "$($d do tabs)" "TABS General | Sessions | AI Agents | Triggers | Drives (selected: Triggers)"
$d do "close-settings" >/dev/null

$d stop
# Keep the preference from General. Remove other reasons so each change flips the icon.
jq '.t3=false | .opencode=false | .lid=false | .t3_grace_minutes=0 | .battery_floor=0 | .end_when_unplugged=false' "$dir/home/settings.json" >"$dir/quiet.json"
mv "$dir/quiet.json" "$dir/home/settings.json"
$d start COFFINATE_T3="$dir/no-t3" COFFINATE_OPENCODE="$dir/no-oc" || exit 1
geometry=$($d do icon-size)
has "closed image canvas" "$geometry" "22x18"
$d do rightclick >/dev/null
is "open icon keeps the same status button width" "$($d do icon-size)" "$geometry"
$d do rightclick >/dev/null
sounds() { $d log | sed -n 's/^sound: //p'; }
clips="CoffinateCoffinLidOn
CoffinateCoffinLidOff"
is "manual toggle plays both clips" "$(sounds)" "$clips"
agent_turn() {
  for event in UserPromptSubmit Stop; do
    printf '{"hook_event_name":"%s","session_id":"sounds"}' "$event" |
      env -u T3CODE_THREAD_ID -u T3_THREAD_ID -u T3_ACP_MCP_NODE "$d" cli hook claude
  done
}
agent_turn
is "automatic agent changes stay silent" "$(sounds)" "$clips"
$d do "pick Settings…" "tab General" "click automatic_sounds" >/dev/null
agent_turn
is "automatic changes play both clips when enabled" "$(sounds)" "$clips
$clips"
$d do 'click automatic_sounds' 'close-settings' >/dev/null
$d cli on 1s >/dev/null
sleep 1.2
$d cli status >/dev/null
has "timer still notifies" "$($d log)" "Session ended"
is "manual start plays, timer expiry stays silent" "$(sounds)" "$clips
$clips
CoffinateCoffinLidOn"
$d stop
exit $bad
