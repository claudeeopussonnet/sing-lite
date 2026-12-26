# sing-lite

用于安装和管理 sing-box、Xray 和 Snell 的中文交互式脚本。

## 安装

以 root 身份登录 Linux 服务器，确保已安装 Bash 4.1+、curl 和 jq，然后执行以下命令。

```bash
curl -fsSL https://raw.githubusercontent.com/claudeeopussonnet/sing-lite/main/vless-server.sh -o sing-lite.sh && bash sing-lite.sh
```

1. 在主菜单输入 `1`，选择「安装协议」。
2. 选择需要的协议，按提示设置端口并完成安装。
3. 在服务器防火墙和云平台安全组中放行所选协议需要的端口。

安装完成后，运行 `vless` 即可重新打开管理菜单。使用 systemd 时，分流规则默认每天在北京时间 04:00–05:00 自动更新一次。
