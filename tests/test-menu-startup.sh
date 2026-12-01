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
