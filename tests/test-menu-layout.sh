#!/usr/bin/env bash
# Render real controls without loading the installer or accessing live services.
set -eo pipefail
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export SING_TEST_CFG="$tmp/config" SING_TEST_SYSTEMD_DIR="$tmp/systemd" SING_TEST_OPENRC_DIR="$tmp/openrc"
mkdir -p "$SING_TEST_CFG/ruleset-src" "$SING_TEST_SYSTEMD_DIR" "$SING_TEST_OPENRC_DIR"
source "$root/vless-server.sh"
_log() { :; }
systemctl() { echo 'unexpected systemctl' >&2; exit 91; }
svc() { echo 'unexpected service operation' >&2; exit 92; }
DISTRO=debian
export NO_COLOR=1
{
    _menu_header "选择协议"
    _item 1 "sing-box ${D}（默认）${NC}"
    _item 10 "Snell v6"
    _item a "所有流量"
    _menu_footer
} >"$tmp/plain" 2>&1
grep -Fxq '  [1]  sing-box （默认）' "$tmp/plain"
grep -Fxq '  [10] Snell v6' "$tmp/plain"
grep -Fxq '  [A]  所有流量' "$tmp/plain"
grep -Fxq '  [0]  返回' "$tmp/plain"
[[ $(grep -c '───' "$tmp/plain") == 3 ]]
if grep -q $'\033' "$tmp/plain"; then exit 1; fi
for mode in truecolor 256 16; do
    (unset NO_COLOR; SING_COLOR_MODE="$mode"; _item 1 "选择规则") 2>"$tmp/$mode"
    grep -q $'\033' "$tmp/$mode"
done
_menu_prompt choice '' '^[0-2]$' <<< $'bad\n\n2' 2>"$tmp/errors"
[[ "$choice" == 2 && $(grep -c 无效选择 "$tmp/errors") == 2 ]]
if _menu_prompt choice 1 </dev/null; then exit 1; fi
_menu_confirm answer 确认 y/N <<< $'invalid\nn' 2>>"$tmp/errors"
[[ "$answer" == n ]]
echo '{"route":{"rule_set":[{"type":"local","tag":"yuu-ip-twitter"},{"type":"local","tag":"yuu-non-ip-twitter"},{"type":"local","tag":"skk-ip-ai"}]}}' >"$CFG/singbox.json"
for tag in yuu-ip-twitter yuu-non-ip-twitter skk-ip-ai; do echo '{}' >"$CFG/ruleset-src/$tag.json"; done
_singbox_sukka_ai_cache_valid() { [[ "$1" != yuu-ip-twitter ]]; }
_manage_rule_updates singbox <<<0 >"$tmp/rules" 2>&1
grep -q 'AI .*Sukka .*正常' "$tmp/rules"
grep -q 'X（Twitter） .*Yuu .*无效或缺失' "$tmp/rules"
[[ $(grep -c 'Yuu' "$tmp/rules") == 1 ]]
grep -q '\[2\]  开启自动更新' "$tmp/rules"
_rule_timer_enabled() { return 0; }
systemctl() { [[ "$1" == show ]] && echo n/a; }
_manage_rule_updates singbox <<<0 >"$tmp/enabled" 2>&1
grep -q '\[2\]  关闭自动更新' "$tmp/enabled"
DISTRO=alpine _manage_rule_updates singbox <<<0 >"$tmp/alpine" 2>&1
if grep -q '\[2\]' "$tmp/alpine"; then exit 1; fi
echo 'ok - real menu layout, color modes, invalid input, aggregate rule health and timer actions'

# Cancellation must not exit the whole manager or fall back to self-signing.
check_domain_dns() { return 1; }
gen_self_cert() { exit 92; }
install_acme_tool() { exit 93; }
if configure_anytls_certificate <<< $'2\nexample.com\n0' >"$tmp/cancel" 2>&1; then exit 1; fi
[[ ! -e "$CFG/.nginx_port_tmp" && ! -e "$CFG/cert_domain" ]]
if ask_cert_config example.com <<<0 >"$tmp/cert" 2>&1; then exit 1; fi
if ask_sni_config example.com <<<0 >"$tmp/sni" 2>&1; then exit 1; fi
[[ "$(ask_sni_config example.com <<<'' 2>"$tmp/default")" == example.com ]]
[[ "$(ask_sni_config example.com <<< $'2\ncustom.example' 2>"$tmp/custom")" == custom.example ]]
echo 'ok - certificate cancellation and SNI choices preserve clean output'
