#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/helpers.sh"

_err() { :; }
_warn() { :; }
systemctl() { [[ "$*" == daemon-reload ]] || forbidden systemctl "$@"; }
create_singbox_service() { :; }
create_xray_service() { :; }
_wait_for_singbox_ready() { :; }
_wait_for_owned_service() { :; }
svc() {
    [[ "$2" == sing-singbox || "$2" == sing-xray ]] || forbidden svc "$@"
    case "$1" in
        status|enabled) return 1 ;;
        enable|start|disable|stop) return 0 ;;
        *) forbidden svc "$@" ;;
    esac
}
xray() { [[ "$*" == 'run -test -format json -c '* ]] && jq empty "${@: -1}"; }

mkdir -p "$CFG/certs"
openssl req -new -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -days 1 \
    -subj '/CN=fixture.example' -keyout "$CFG/certs/server.key" -out "$CFG/certs/server.crt" 2>/dev/null
keys=""
if [[ -n "${SING_TEST_SINGBOX_BIN:-}" ]]; then
    keys=$("$SING_TEST_SINGBOX_BIN" generate reality-keypair)
fi
private_key=$(sed -n 's/^PrivateKey: //p' <<<"$keys")
public_key=$(sed -n 's/^PublicKey: //p' <<<"$keys")
private_key="${private_key:-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA}"
public_key="${public_key:-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA}"
uuid=11111111-1111-4111-8111-111111111111
tcp=$(jq -nc --arg uuid "$uuid" --arg priv "$private_key" --arg pub "$public_key" '
    {port:45443,uuid:$uuid,private_key:$priv,public_key:$pub,sni:"fixture.example",short_id:"abcd",
     transport:"raw",security_mode:"reality"}')
hy2='{"port":45443,"password":"user-pass","sni":"fixture.example","obfs_password":"test+%,key"}'
legacy_hy2='{"port":45444,"password":"older-pass","sni":"fixture.example"}'

init_db
_apply_singbox_vless_config "$hy2" add '' hy2 >/dev/null
_apply_xray_config "$tcp" add '' vless >/dev/null
assert_json '.xray.vless[0].port == .singbox.hy2[0].port' "$DB_FILE"
if is_internal_port_occupied 45443 vless-xhttp >/dev/null &&
   is_internal_port_occupied 45443 tuic >/dev/null &&
   is_internal_port_occupied 45443 ss2022 >/dev/null; then :; else fail 'missed a TCP, UDP, or dual-transport conflict'; fi
if _apply_singbox_vless_config "$hy2" add '' hy2 >/dev/null; then fail 'accepted a second UDP listener'; fi
if _apply_xray_config "$tcp" add '' vless >/dev/null; then fail 'accepted a second TCP listener'; fi
rewrite_db '.xray={} | .singbox={}'
_apply_xray_config "$tcp" add '' vless >/dev/null
_apply_singbox_vless_config "$hy2" add '' hy2 >/dev/null
_apply_singbox_vless_config "$legacy_hy2" add '' hy2 >/dev/null
assert_json '.inbounds | any(.listen_port == 45443 and .obfs == {type:"salamander",password:"test+%,key"}) and
    any(.listen_port == 45444 and (has("obfs") | not))'
if is_internal_port_occupied 45444 subscription >/dev/null; then fail 'UDP-only record blocked TCP subscriptions'; fi
_apply_singbox_vless_config "$(jq '.port=45444' <<<"$tcp")" add '' vless-singbox >/dev/null
assert_json '[.inbounds[] | select(.listen_port == 45444) | .type] | sort == ["hysteria2","vless"]'
ss() {
    case "$1" in
        -tln) printf '%s\n' 'LISTEN 0 512 127.0.0.1:45555 0.0.0.0:*' ;;
        -uln) printf '%s\n' 'UNCONN 0 0 [::]:45556 [::]:*' ;;
        -tuln) printf '%s\n' 'tcp LISTEN 0 512 127.0.0.1:45555 0.0.0.0:*' ;;
        *) forbidden ss "$@" ;;
    esac
}
_system_port_occupied 45555 vless || fail 'missed a TCP socket'
_system_port_occupied 45555 ss2022 || fail 'missed a socket in dual-transport output'
_system_port_occupied 45556 hy2 || fail 'missed an IPv6 UDP socket'
if _system_port_occupied 45555 hy2 || _system_port_occupied 45556 subscription; then fail 'rejected a non-overlapping socket'; fi
_write_sub_info 11111111-1111-4111-8111-111111111111 45557 fixture.example true
_system_port_occupied 45557 vless || fail 'missed the configured subscription TCP port'
if _system_port_occupied 45557 hy2; then fail 'subscription TCP port blocked a UDP listener'; fi
recommend_port() { printf '45666\n'; }
[[ "$(ask_port hy2 <<<45555)" == 45555 && "$(ask_port vless <<<45556)" == 45556 ]] || fail 'wizard rejected transport sharing'
printf 'ok - TCP/UDP port sharing works in both install orders, across cores, and within sing-box\n'

get_connection_addresses() { printf '|2001:db8::1\n'; }
gen_v2ray_sub hy2 | base64 -d >"$TEST_TMP/hy2.links"
link=$(awk '/:45443\?/ {print}' "$TEST_TMP/hy2.links")
[[ "$link" == *'@[2001:db8::1]:45443?'* ]] || fail 'IPv6 share was not bracketed'
jq -e '.obfs_password == "test+%,key" and .password == "user-pass"' <<<"$(parse_hy2_link "$link")" >/dev/null
if grep -E ':45444\?.*obfs' "$TEST_TMP/hy2.links" >/dev/null; then fail 'legacy link enables obfuscation'; fi
grep -qi 'obfs-password=test%2b%25%2ckey' "$CFG/hy2.join" || fail 'JOIN lost the Salamander option'
grep -q '    obfs-password: "test+%,key"' <<<"$(gen_clash_sub hy2)" || fail 'Clash lost the Salamander password'
grep -q 'salamander-password="test+%,key"' <<<"$(gen_surge_sub hy2)" || fail 'Surge lost the Salamander password'
_gen_user_share_link singbox hy2 user-pass default 45443 >"$TEST_TMP/user-link"
grep -q 'obfs=salamander' "$TEST_TMP/user-link" || fail 'user share lost the Salamander option'
printf 'ok - Salamander is per port and consistent across server config, JOIN, user shares and subscriptions\n'

get_connection_addresses() { printf '192.0.2.1|\n'; }
mkdir -p "$CFG/bin"
cat >"$CFG/bin/xray" <<'X'
#!/bin/bash
printf 'Xray 26.9.8 (mock)\n'
X
chmod 700 "$CFG/bin/xray"
gen_v2ray_sub | base64 -d >"$TEST_TMP/real.links"
grep -Eq ':45443\?.*support-x25519mlkem768=true' "$TEST_TMP/real.links" || fail 'new Xray link missing ML-KEM'
if grep -Eq 'vless://.*:45444\?.*support-x25519mlkem768' "$TEST_TMP/real.links"; then fail 'sing-box link has Xray ML-KEM tag'; fi
gen_clash_sub vless >"$TEST_TMP/real.yaml"
grep -q '      support-x25519mlkem768: true' "$TEST_TMP/real.yaml"
regenerate_xray_protocol_join_info vless
grep -q 'support-x25519mlkem768=true' "$CFG/vless.join"
external=$(grep '^vless://.*:45443?' "$TEST_TMP/real.links")
external="${external/support-x25519mlkem768=true/support-x25519mlkem768=false}"
grep -q 'support-x25519mlkem768: false' <<<"$(external_link_to_clash "$external")"
sed -i 's/26\.9\.8/26.9.7/' "$CFG/bin/xray"
if grep -q 'support-x25519mlkem768:' <<<"$(gen_clash_sub vless)"; then fail 'old Xray unexpectedly got ML-KEM option'; fi
printf 'ok - version-gated REALITY links, mihomo YAML and imported explicit options\n'

printf '%s\n' fixture.example >"$CFG/cert_domain"
real_cert=true
_is_real_cert() { [[ "$real_cert" == true ]]; }
[[ "$(_reality_default_target FIXTURE.example)" == 127.0.0.1:8443 ]] || fail 'matching certificate did not select loopback'
[[ "$(_reality_default_target other.example)" == other.example:443 ]] || fail 'nonmatching SNI used loopback'
real_cert=false
[[ "$(_reality_default_target fixture.example)" == fixture.example:443 ]] || fail 'self-signed certificate used loopback'
real_cert=true
(
    gen_uuid() { printf '%s\n' "$uuid"; }
    gen_xray_reality_keys() { printf '{"private_key":"priv","public_key":"pub"}\n'; }
    ask_sni_config() { printf '%s\n' "$1"; }
    gen_sid() { printf '%s\n' abcd; }
    _ensure_nginx_https_for_reality() { printf '%s\n' "$1" >>"$TEST_TMP/reality-nginx"; }
    _apply_xray_config() { printf '%s\n' "$1" >"$TEST_TMP/xr-record"; }
    _apply_singbox_vless_config() { printf '%s\n' "$1" >"$TEST_TMP/sb-record"; }
    configure_xray_vless vless 45600 <<< $'\n'
    assert_json '.sni == "fixture.example" and .dest == "127.0.0.1:8443"' "$TEST_TMP/xr-record"
    configure_xray_vless vless-xhttp 45600 <<< $'other.example:443\nn\n/x\nauto'
    assert_json '.dest == "other.example:443"' "$TEST_TMP/xr-record"
    gen_vless_singbox_server_config "$uuid" 45601 "$private_key" "$public_key" abcd fixture.example
    assert_json '.reality_server == "127.0.0.1" and .reality_port == 8443' "$TEST_TMP/sb-record"
    [[ "$(cat "$TEST_TMP/reality-nginx")" == $'fixture.example\nfixture.example' ]] || fail 'unexpected backend setup'
    _ensure_nginx_https_for_reality() { return 1; }
    cp "$TEST_TMP/sb-record" "$TEST_TMP/old-record"
    if gen_vless_singbox_server_config "$uuid" 45601 "$private_key" "$public_key" abcd fixture.example; then
        fail 'failed fallback setup reported success'
    fi
    cmp "$TEST_TMP/old-record" "$TEST_TMP/sb-record"
)
(
    site_fixture="$TEST_TMP/sing-reality-https.conf"
    _reality_nginx_site_path() { printf '%s\n' "$site_fixture"; }
    _system_port_occupied() { return 1; }
    _reality_nginx_ready() { [[ -f "$TEST_TMP/nginx-ready" ]]; }
    nginx_ok=false
    nginx() { [[ "$1" != -t || "$nginx_ok" == true ]]; }
    svc() {
        [[ "$2" == nginx ]] || forbidden svc "$@"
        case "$1" in
            status) [[ -f "$TEST_TMP/nginx-ready" ]] ;;
            start) touch "$TEST_TMP/nginx-ready" ;;
            *) forbidden svc "$@" ;;
        esac
    }
    printf '%s\n' 'previous nginx site' >"$site_fixture"
    if _ensure_nginx_https_for_reality fixture.example; then fail 'invalid Nginx config reported success'; fi
    grep -qx 'previous nginx site' "$site_fixture" || fail 'Nginx config was not restored'
    nginx_ok=true
    _ensure_nginx_https_for_reality fixture.example
    grep -q 'listen 127.0.0.1:8443 ssl http2;' "$site_fixture"
    _ensure_nginx_https_for_reality fixture.example
)
printf 'ok - both REALITY wizards choose the verified local TLS site and keep explicit Xray targets\n'
