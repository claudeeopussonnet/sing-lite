#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/helpers.sh"
_system_script_path() { echo "$TEST_ROOT/vless-server.sh"; }
systemctl() {
    echo "$*" >>"$TEST_TMP/systemctl"
    case "$1" in
        enable) [[ "${broken:-false}" == false ]] ;;
        show)
            if [[ "$2" == *.timer ]]; then echo "Sun 2026-12-27 04:32:18 UTC"
            elif [[ ! -e "$TEST_TMP/waited" ]]; then touch "$TEST_TMP/waited"; echo activating
            else echo inactive; fi ;;
    esac
}
_ensure_default_rule_timer
[[ ! -e "$TEST_TMP/systemctl" ]]
echo '{}' >"$CFG/singbox.json"
DISTRO=alpine _ensure_default_rule_timer
[[ ! -e "$TEST_TMP/systemctl" ]]
_ensure_default_rule_timer
_ensure_default_rule_timer
[[ $(grep -c '^enable --now' "$TEST_TMP/systemctl") == 1 ]]
_rule_timer_enabled
grep -q 'RandomizedDelaySec=1h' "$SYSTEMD_DIR/sing-lite-rules.timer"
grep -q -- '--update-rules' "$SYSTEMD_DIR/sing-lite-rules.service"
TZ=UTC _show_rule_status singbox >"$TEST_TMP/status"
grep -q '2026-12-27 04:32:18' "$TEST_TMP/status"
_toggle_rule_timer
[[ -f "$CFG/rules-auto.disabled" ]]
_ensure_default_rule_timer
[[ ! -e "$SYSTEMD_DIR/sing-lite-rules.timer" ]]
[[ -e "$TEST_TMP/waited" ]]
grep -q 'disable --now sing-lite-rules.timer' "$TEST_TMP/systemctl"
broken=true
if _toggle_rule_timer; then fail 'failed timer enable accepted'; fi
[[ ! -e "$SYSTEMD_DIR/sing-lite-rules.timer" && ! -e "$SYSTEMD_DIR/sing-lite-rules.service" ]]
[[ -f "$CFG/rules-auto.disabled" ]]
broken=false
_toggle_rule_timer
_rule_timer_enabled
[[ ! -e "$CFG/rules-auto.disabled" ]]
_remove_rule_timer
rm "$CFG/singbox.json"
echo '{}' >"$CFG/xray.json"
_ensure_default_rule_timer
_rule_timer_enabled
echo '{}' | tee "$CFG/singbox.json" >"$CFG/xray.json"
_refresh_rules() { echo "$1" >>"$TEST_TMP/cores"; [[ "$1" == xray ]]; }
if _run_rule_updates; then fail 'lost first failure'; fi
[[ "$(cat "$TEST_TMP/cores")" == $'singbox\nxray' ]]
echo 'ok - timer lifecycle and independent core updates'
