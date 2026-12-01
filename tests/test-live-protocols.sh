#!/usr/bin/env bash
# Optional end-to-end test with official binaries, local TCP/UDP listeners and no system services.
source "$(dirname "${BASH_SOURCE[0]}")/helpers.sh"
if [[ ! -x "${SING_LIVE_XRAY_BIN:-}" || ! -x "${SING_LIVE_MIHOMO_BIN:-}" || ! -x "${SING_TEST_SINGBOX_BIN:-}" ]]; then
    printf 'SKIP loopback tests: set SING_LIVE_XRAY_BIN, SING_LIVE_MIHOMO_BIN and SING_TEST_SINGBOX_BIN\n'
    exit 0
fi

get_connection_addresses() { printf '127.0.0.1|\n'; }
read -r shared_port tls_port http_port proxy_port < <(python3 - <<'PY'
import socket
from contextlib import ExitStack

with ExitStack() as stack:
    sockets = [stack.enter_context(socket.socket()) for _ in range(4)]
    for listener in sockets:
        listener.bind(('127.0.0.1', 0))
    ports = [listener.getsockname()[1] for listener in sockets]
    stack.enter_context(socket.socket(type=socket.SOCK_DGRAM)).bind(('127.0.0.1', ports[0]))
    print(*ports)
PY
)
mkdir -p "$CFG/certs" "$CFG/bin" "$TEST_TMP/mihomo"
ln -s "$SING_LIVE_XRAY_BIN" "$CFG/bin/xray"
openssl req -new -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -days 1 \
    -subj '/CN=fixture.example' -addext 'subjectAltName=DNS:fixture.example' \
    -keyout "$CFG/certs/server.key" -out "$CFG/certs/server.crt" 2>/dev/null
keys=$(gen_xray_reality_keys) || fail 'could not generate Xray keys'
uuid=$(cat /proc/sys/kernel/random/uuid)
jq -n --argjson port "$shared_port" --argjson tls "$tls_port" --argjson keys "$keys" --arg uuid "$uuid" '
    {singbox:{hy2:{port:$port,sni:"fixture.example",password:"fixture-password",obfs_password:"fixture-salamander"}},
     snell:{}, xray:{vless:($keys + {port:$port,uuid:$uuid,sni:"fixture.example",short_id:"abcd",
          dest:("127.0.0.1:" + ($tls | tostring)),transport:"raw",security_mode:"reality"})}}
' >"$DB_FILE"
generate_singbox_config
generate_xray_config
# Xray's default private-IP protection stays enabled in production. Permit only the
# disposable HTTP fixture in this local test.
jq --argjson port "$http_port" '.outbounds[0].settings.finalRules = [
    {action:"allow",network:"tcp",ip:["127.0.0.1/32"],port:$port}
]' "$CFG/xray.json" >"$TEST_TMP/xray-local.json"
for protocol in vless hy2; do
    gen_clash_sub "$protocol" | sed -e "s/^mixed-port: .*/mixed-port: $proxy_port/" \
        -e '/^  - GEOIP,CN,DIRECT$/d' >"$TEST_TMP/$protocol.yaml"
done
gen_v2ray_sub vless >"$TEST_TMP/mihomo/vless-uri.txt"
cat >"$TEST_TMP/vless-uri.yaml" <<YAML
mixed-port: $proxy_port
allow-lan: false
mode: rule
proxy-providers:
  generated:
    type: file
    path: ./vless-uri.txt
proxy-groups:
  - name: Proxy
    type: select
    use: [generated]
rules:
  - MATCH,Proxy
YAML

python3 - "$TEST_TMP" "$CFG" "$SING_LIVE_XRAY_BIN" "$SING_TEST_SINGBOX_BIN" "$SING_LIVE_MIHOMO_BIN" \
    "$tls_port" "$http_port" "$proxy_port" <<'PY'
import contextlib
import pathlib
import subprocess
import sys
import time

temp, cfg, xray, singbox, mihomo, tls_port, http_port, proxy_port = sys.argv[1:]
temp = pathlib.Path(temp)
cfg = pathlib.Path(cfg)
(temp / 'index.html').write_text('sing-lite loopback fixture')

@contextlib.contextmanager
def run(name, *args):
    with (temp / (name + '.log')).open('w') as log:
        proc = subprocess.Popen(args, cwd=temp, stdout=log, stderr=log, stdin=subprocess.DEVNULL)
        try:
            yield proc
        finally:
            if proc.poll() is None:
                proc.terminate()
                try:
                    proc.wait(timeout=3)
                except subprocess.TimeoutExpired:
                    proc.kill()
                    proc.wait()

try:
    with contextlib.ExitStack() as stack:
        stack.enter_context(run('test-http', sys.executable, '-m', 'http.server', http_port, '--bind', '127.0.0.1'))
        stack.enter_context(run('target-tls', 'openssl', 's_server', '-accept', f'127.0.0.1:{tls_port}',
                                '-tls1_3', '-alpn', 'h2', '-www', '-cert', cfg / 'certs/server.crt',
                                '-key', cfg / 'certs/server.key'))
        xray_proc = stack.enter_context(run('server-xray', xray, 'run', '-c', temp / 'xray-local.json'))
        sing_proc = stack.enter_context(run('server-sing-box', singbox, 'run', '-c', cfg / 'singbox.json'))
        for config in ('vless', 'vless-uri', 'hy2'):
            with run('client-' + config, mihomo, '-d', temp / 'mihomo', '-f', temp / (config + '.yaml')) as client:
                for _ in range(20):
                    if any(proc.poll() is not None for proc in (xray_proc, sing_proc, client)):
                        raise AssertionError(f'{config}: server or client exited')
                    response = subprocess.run(
                        ['curl', '-fsS', '--noproxy', '', '--socks5-hostname', '127.0.0.1:' + proxy_port,
                         '--max-time', '1', f'http://127.0.0.1:{http_port}/'],
                        capture_output=True, text=True)
                    if response.returncode == 0 and response.stdout == 'sing-lite loopback fixture':
                        break
                    time.sleep(0.15)
                else:
                    raise AssertionError(f'{config}: {response.stderr}')
            print(f'ok - live {config} client reached the loopback HTTP origin', flush=True)
except Exception:
    for log in sorted(temp.glob('*.log')):
        print(log.name, log.read_text()[-4000:], file=sys.stderr)
    raise
PY
