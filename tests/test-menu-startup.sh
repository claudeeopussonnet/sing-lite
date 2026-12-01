#!/usr/bin/env bash
# Exercise startup maintenance and the status display with isolated files and services.
source "$(dirname "${BASH_SOURCE[0]}")/helpers.sh"

launcher="$TEST_TMP/local script.sh"
installed="$TEST_TMP/installed script.sh"
shortcut="$TEST_TMP/sing-lite.sh"
_current_script_path() { printf '%s\n' "$launcher"; }
_system_script_path() { printf '%s\n' "$shortcut"; }
_sync_shortcut_links() { [[ "$1" == "$shortcut" ]] || forbidden _sync_shortcut_links "$@"; }
write_script() { printf '#!/bin/bash\nreadonly VERSION="%s"\n# %s\n' "$2" "$3" >"$1"; }

ln -s "$installed" "$shortcut"
write_script "$launcher" 1.2.0 initial
_auto_update_system_script
cmp "$launcher" "$installed"
[[ -L "$shortcut" && "$(stat -c %a "$installed")" == 755 ]] || fail 'initial sync replaced the link or set the wrong mode'
cp "$installed" "$TEST_TMP/original"
for version in 1.1.9 1.2.0; do
    write_script "$launcher" "$version" different
    _auto_update_system_script || fail 'automatic sync failed for an older or equal copy'
    create_shortcut || fail 'shortcut creation failed with the existing script'
    cmp "$TEST_TMP/original" "$installed"
done
write_script "$launcher" 1.08.0 newer
_auto_update_system_script || fail 'could not sync a newer script'
cmp "$launcher" "$installed"
cp "$installed" "$TEST_TMP/original"
write_script "$launcher" 1.9.0 invalid
printf 'if\n' >>"$launcher"
if _auto_update_system_script >/dev/null 2>&1; then fail 'invalid script was accepted'; fi
cmp "$TEST_TMP/original" "$installed"
[[ -z "$(find "$TEST_TMP" -name '*.update.*' -print -quit)" ]] || fail 'failed sync left staging files'
printf 'ok - shortcut sync protects newer and equal versions and atomically installs verified syntax\n'

init_db
rewrite_db '.singbox = {
    "vless-singbox": {port: 443, uuid: "legacy-id"},
    "ss2022": [{port: 8443, password: "legacy-password"}, {port: 9443, password: "untouched", users: []}]
} | .xray.vless = {port: 4443, uuid: "xray-id"} |
    .snell["snell-v5-official"] = {port: 5555} |
    .routing_rules = [{id: "restrict-cn", outbound: "block"}]'
db_migrate_to_multiuser
assert_json '.singbox["vless-singbox"].users[0].uuid == "legacy-id" and
             .singbox.ss2022[0].users[0].uuid == "legacy-password" and
             .singbox.ss2022[1].users == [] and
             .xray.vless.users[0].uuid == "xray-id" and
             (.snell["snell-v5-official"] | has("users") | not)' "$DB_FILE"
# Input can be compact and still be semantically unchanged.
jq -c '.meta.updated = "preserve-this"' "$DB_FILE" >"$TEST_TMP/compact"
cat "$TEST_TMP/compact" >"$DB_FILE"
db_inode=$(stat -c %i "$DB_FILE")
db_migrate_to_multiuser
cmp "$TEST_TMP/compact" "$DB_FILE"
[[ "$(stat -c %i "$DB_FILE")" == "$db_inode" ]] || fail 'unchanged database was replaced'
printf 'ok - migration updates legacy object and array records once and leaves the current database intact\n'

rewrite_db '.singbox.socks = false | .singbox["snell-v6-singbox"] = null'
jq() { printf 'jq\n' >>"$TEST_TMP/jq.calls"; command jq "$@"; }
svc() {
    printf '%s\n' "$*" >>"$TEST_TMP/svc.calls"
    [[ "$*" == 'status sing-singbox' ]]
}
show_status >"$TEST_TMP/status"
[[ "$(wc -l <"$TEST_TMP/jq.calls")" == 2 ]] || fail 'status repeated database queries'
[[ "$(cat "$TEST_TMP/svc.calls")" == $'status sing-singbox\nstatus sing-xray\nstatus vless-snell-v5-official' ]] ||
    fail 'status did not query each service once'
[[ "$_INSTALLED_CACHE" == $'vless-singbox\nss2022\nvless\nsnell-v5-official' ]] || fail 'installed protocols changed'
grep -q '部分运行 (2/4)' "$TEST_TMP/status" || fail 'partial status did not count protocols'
grep -q '8443,9443' "$TEST_TMP/status" || fail 'multiple ports missing'
grep -q '访问限制' "$TEST_TMP/status" || fail 'access restriction status missing'
touch "$CFG/paused"
: >"$TEST_TMP/svc.calls"
show_status >"$TEST_TMP/status"
[[ ! -s "$TEST_TMP/svc.calls" ]] || fail 'paused menu queried services'
grep -q '已暂停' "$TEST_TMP/status" || fail 'paused status missing'
unset -f jq
printf 'ok - status shares one protocol snapshot, preserves ports and counts, and checks each service once\n'

cron_file="$TEST_TMP/crontab"
cron_fail=false
crontab() {
    case "$1" in
        -l) printf 'read\n' >>"$TEST_TMP/cron.events"; cat "$cron_file" ;;
        -) printf 'write\n' >>"$TEST_TMP/cron.events"; [[ "$cron_fail" == false ]] && cat >"$cron_file" ;;
        *) forbidden crontab "$@" ;;
    esac
}
ensure_cron_service_running() { printf 'ensure\n' >>"$TEST_TMP/cron.events"; }
tg_job=$(_scheduled_job_line tg-user-bot "$shortcut")
expire_job=$(_scheduled_job_line check-expire "$shortcut")
cat >"$cron_file" <<'EOF'
MAILTO=admin
# Documentation for jobs # check-expire

15 2 * * * echo check-expire
* * * * * bash old-script --tg-bot-poll # tg-user-bot
0 3 * * * bash old-script --check-expire # check-expire
0 3 * * * bash another-old-script --check-expire # check-expire
* * * * * bash old-script --sync-traffic # sync-traffic

EOF
cp "$cron_file" "$TEST_TMP/cron.before"
cron_fail=true
if repair_scheduled_jobs >/dev/null 2>&1; then fail 'failed crontab write reported success'; fi
cmp "$TEST_TMP/cron.before" "$cron_file"
cron_fail=false
: >"$TEST_TMP/cron.events"
repair_scheduled_jobs
[[ "$(cat "$TEST_TMP/cron.events")" == $'read\nwrite\nensure' ]] || fail 'cron migration did not use one read and one write'
printf 'MAILTO=admin\n# Documentation for jobs # check-expire\n\n15 2 * * * echo check-expire\n%s\n%s\n\n' \
    "$tg_job" "$expire_job" >"$TEST_TMP/cron.expected"
cmp "$TEST_TMP/cron.expected" "$cron_file"
: >"$TEST_TMP/cron.events"
repair_scheduled_jobs
[[ "$(cat "$TEST_TMP/cron.events")" == $'read\nensure' ]] || fail 'unchanged crontab was written again'
cmp "$TEST_TMP/cron.expected" "$cron_file"
rm "$cron_file"
: >"$TEST_TMP/cron.events"
repair_scheduled_jobs
[[ "$(cat "$TEST_TMP/cron.events")" == 'read' && ! -e "$cron_file" ]] || fail 'cron repair installed unrequested jobs'
printf 'ok - cron repair writes only when jobs change and preserves unrelated entries and service checks\n'

# Verify single-jq batch protocol queries and single-jq atomic DB writes.
jq() { printf 'jq\n' >>"$TEST_TMP/jq.calls"; command jq "$@"; }
: >"$TEST_TMP/jq.calls"
[[ "$(get_installed_protocols)" == $'vless-singbox\nss2022\nvless\nsnell-v5-official' ]] || fail 'batched installed protocols mismatch'
[[ "$(wc -l <"$TEST_TMP/jq.calls")" == 1 ]] || fail 'get_installed_protocols spawned multiple jq calls'
: >"$TEST_TMP/jq.calls"
[[ "$(get_singbox_protocols)" == $'vless-singbox\nss2022' ]] || fail 'batched sing-box protocols mismatch'
[[ "$(wc -l <"$TEST_TMP/jq.calls")" == 1 ]] || fail 'get_singbox_protocols spawned multiple jq calls'
: >"$TEST_TMP/jq.calls"
[[ "$(get_xray_protocols)" == 'vless' ]] || fail 'batched xray protocols mismatch'
[[ "$(wc -l <"$TEST_TMP/jq.calls")" == 1 ]] || fail 'get_xray_protocols spawned multiple jq calls'
: >"$TEST_TMP/jq.calls"
_db_apply '.meta.perf_check = "ok"' || fail '_db_apply single-jq write failed'
[[ "$(wc -l <"$TEST_TMP/jq.calls")" == 1 ]] || fail '_db_apply ran more than one jq process'
unset -f jq
assert_json '.meta.perf_check == "ok" and (.meta.updated | length > 0)' "$DB_FILE"
printf 'ok - protocol queries and _db_apply execute in a single jq invocation\n'

# Verify Antigravity MIHOYO gradient logo modes (including LC_ALL=C UTF-8 safety) and NO_COLOR fallback.
for mode in truecolor 256 16 none; do
    LC_ALL=C SING_COLOR_MODE="$mode" _logo >"$TEST_TMP/logo.out" 2>"$TEST_TMP/logo.$mode"
    [[ ! -s "$TEST_TMP/logo.out" ]] || fail "logo wrote to stdout in $mode mode"
    grep -Fq '█' "$TEST_TMP/logo.$mode" || fail "logo missing block glyphs in $mode mode"
done
grep -Fq $'\033[38;2;' "$TEST_TMP/logo.truecolor" || fail 'truecolor logo missing 24-bit SGR escapes'
grep -Fq $'\033[38;5;' "$TEST_TMP/logo.256" || fail '256-color logo missing 256-color SGR escapes'
if grep -Fq $'\033[' "$TEST_TMP/logo.none"; then fail 'none mode logo emitted ANSI escapes'; fi
NO_COLOR=1 SING_COLOR_MODE=truecolor _logo 2>"$TEST_TMP/logo.nocolor"
if grep -Fq $'\033[' "$TEST_TMP/logo.nocolor"; then fail 'NO_COLOR did not suppress ANSI escapes'; fi
printf 'ok - Antigravity MIHOYO gradient logo renders cleanly across truecolor, 256, 16 and NO_COLOR modes\n'

# Verify startup consistency check skips redundant validation when config is fresh and service is running.
rm -f "$CFG/paused"
printf '{"inbounds":[]}\n' >"$CFG/singbox.json"
touch -d '2026-01-01 00:00:00' "$DB_FILE"
touch -d '2026-01-01 00:01:00' "$CFG/singbox.json"
: >"$TEST_TMP/validate.calls"
validate_singbox_config() { printf 'validate\n' >>"$TEST_TMP/validate.calls"; return 0; }
svc() { [[ "$*" == 'status sing-singbox' ]]; }
ensure_singbox_runtime_consistency
[[ ! -s "$TEST_TMP/validate.calls" ]] || fail 'fresh running sing-box config triggered redundant validation'
touch -d '2026-01-01 00:02:00' "$DB_FILE"
ensure_singbox_runtime_consistency
[[ "$(wc -l <"$TEST_TMP/validate.calls")" == 1 ]] || fail 'stale sing-box config skipped validation'
printf 'ok - runtime consistency fast-path skips validation for fresh running configs and validates stale ones\n'
