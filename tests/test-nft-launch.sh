#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/helpers.sh"

dir="$CFG/tools/nft-forward"
script="$dir/nft.sh"
shortcut="$TEST_TMP/bin/nftm"
legacy="$TEST_TMP/bin/sing-nftm"
mkdir -p "$dir" "$TEST_TMP/bin"
# 只保留真实的快捷命令安装逻辑，替换系统路径和入口。
sed -e '/^# ============== 入口 ==============/,$d' \
    -e "s|^INSTALL_DIR=.*|INSTALL_DIR=\"$dir\"|" \
    -e "s|^SHORTCUT_PATH=.*|SHORTCUT_PATH=\"$shortcut\"|" \
    "$TEST_ROOT/nft.sh" > "$TEST_TMP/download"
cat >> "$TEST_TMP/download" <<'EOF'
log_action() { :; }
install_shortcut
echo started >> "$TEST_TMP/starts"
EOF
export TEST_TMP
curl() {
    echo download >> "$TEST_TMP/requests"
    cp "$TEST_TMP/download" "${!#}"
}
_verify_github_blob() { [[ "$3" == nft.sh && ${reject:-0} == 0 ]]; }
printf 'SHORTCUT_NAME="sing-nftm"\n' > "$script"
chmod 700 "$script"
ln -s "$script" "$legacy"
run_nftables_port_forwarding
[[ -L "$shortcut" && "$shortcut" -ef "$script" && ! -L "$legacy" ]]
"$shortcut"
run_nftables_port_forwarding
[[ $(wc -l < "$TEST_TMP/requests") == 1 && $(wc -l < "$TEST_TMP/starts") == 3 ]]

cp "$script" "$TEST_TMP/original"
echo '# new version' >> "$TEST_TMP/download"
if reject=1 run_nftables_port_forwarding update; then exit 1; fi
cmp "$script" "$TEST_TMP/original"
run_nftables_port_forwarding update
cmp "$shortcut" "$TEST_TMP/download"

rm "$shortcut" "$script"
echo unrelated > "$shortcut"
ln -s unrelated "$legacy"
bash "$TEST_TMP/download"
cmp "$script" "$TEST_TMP/download"
[[ $(cat "$shortcut") == unrelated && $(readlink "$legacy") == unrelated ]]
echo 'ok - nftm shortcut, migration, offline startup and verified updates'
