# sing-lite

## 安装

```bash
curl -fL https://raw.githubusercontent.com/claudeeopussonnet/sing-lite/main/vless-server.sh -o sing-lite.sh
bash sing-lite.sh
```

安装后运行 `vless` 打开管理菜单，查看运行状态、彩色编号节点和端口。菜单顶部采用反重力多色阶渐变 `MIHOYO` 方块字 Logo 与分区卡片布局，自动适配 TrueColor、256 色、16 色及 `NO_COLOR`（可通过环境变量 `SING_COLOR_MODE=truecolor|256|16|none` 指定色彩模式）。更新后会将本脚本创建的旧 `sing` 快捷入口切换为 `vless`。子菜单使用简洁标题和 `[1]`、`[10]`、`[A]` 等对齐的选项。输入序号或字母选择操作，提示含「默认」时可直接按回车。`[0]` 用于返回、取消或在主菜单退出。分享页按节点分块展示名称、内核、地址、分享链接、Surge 配置和二维码；用户分享与订阅页采用相同排版，链接和配置独立成行，方便直接复制。

为保证 `vless` 主菜单秒开，启动界面时不发起阻塞式远程脚本下载；运行 `vless update` 可直接实时检查 `main` 分支的稳定版脚本，有新版本时会提示确认。测试版可用 `vless --update-dev` 检查，也可以在 `vless` 菜单的「检查脚本更新」中选择渠道。通过临时入口运行、原脚本已移除或其目录无法创建暂存文件时，更新会使用已安装的管理脚本（默认路径为 `/usr/local/bin/sing-lite.sh`）。成功后会显示更新目标并保留对应的 `.bak` 备份，可用 `vless` 重新打开。脚本更新无需配置目录，继承的 `TMPDIR` 无法创建下载文件时会改用 `/tmp`。

从本地副本打开管理菜单或安装协议时，只有版本号更高的副本才会自动替换已安装的管理脚本。要试用同版本的开发分支内容，可运行 `vless --update-dev`。

同版本重新安装脚本可用 `vless update --force`（稳定版）或 `vless --update-dev --force`（测试版），也可在「检查脚本更新」中选择强制更新。仍需确认覆盖，保留下载校验和 `.bak` 备份，稳定版不会覆盖更高版本。若只需重装核心，在「核心版本管理」中选择对应核心，再选择「[3] 强制重装当前版本」。

## nftables 端口转发

以 root 身份打开 `vless` →「端口转发」→「[2] nftables 转发」。首次进入会下载并校验 `nft.sh`，安装到 `/etc/sing-lite/tools/nft-forward/nft.sh`，并创建 `/usr/local/bin/nftm`。以后直接输入 `nftm` 即可启动，按 `0` 退出（兼容原来的 `7`），从菜单进入也会复用本地脚本。选择「[3] 更新并打开 nftm」可重新下载，校验失败会保留原脚本。

也可以独立下载并运行，首次启动后即可删除下载的文件。新版会将指向本工具的旧快捷链接 `sing-nftm` 迁移到 `nftm`，保留其他同名文件。

```bash
curl -fL https://raw.githubusercontent.com/claudeeopussonnet/sing-lite/main/nft.sh -o nft.sh && bash -n nft.sh && bash nft.sh
```

## 支持协议

SS2022 AES 单密钥端口在打开菜单、重建配置和升级核心后继续使用原密码。主动添加用户后，该端口切换为多用户认证，客户端需使用 `服务端密钥:用户密钥`。请在落地服务器的「订阅管理」中刷新订阅，再让客户端重新拉取。

如果旧版升级后已切换成双段密码，脚本会保留现有认证方式。要让原单段密码重新生效，可进入「用户管理」→「[k] 恢复 SS2022 原单段密码」，选择端口并确认。此操作仅适用于旧版复制服务端密钥生成的单个默认账号，恢复后双段密码失效，请同步更新订阅。已正常使用双段密码的客户端无需恢复。

| 内核 | 协议 |
| --- | --- |
| sing-box | VLESS REALITY、SS2022、Shadowsocks、SOCKS5、Hysteria2、TUIC v5、AnyTLS、Naive、SS2022 + ShadowTLS v3、Snell v5/v6 |
| Xray 官方 | VLESS REALITY + Vision、VLESS Encryption、VLESS XHTTP + REALITY（可选 Encryption） |
| Surge 原厂 | Snell v5/v6 |

安装 VLESS 时可选择模式和内核；REALITY 默认使用 Xray，也可选择 sing-box，已有实例保持原内核。Xray 使用独立的 `sing-xray` 服务与 `/etc/sing-lite/xray.json`，支持多端口、用户管理、分享链接、订阅和独立分类分流，无需安装 sing-box。两个内核分别保存分流规则、选择出口和调整顺序，未配置 Xray 分流或流量未匹配时默认直连。内核版本管理支持实时查询和安装 Xray 稳定版、测试版，下载校验或服务启动失败会回滚核心、配置与规则资源指向。

安装协议时按 TCP／UDP 分别检查端口。例如 Hysteria2 或 TUIC 可与 VLESS 共用 `443` 端口号，同为 UDP 的 Hysteria2 与 TUIC 仍会冲突。Shadowsocks 和 SOCKS5 按 TCP 与 UDP 检查。

安装或覆盖 Hysteria2 实例时，可按端口启用 Salamander，默认关闭。启用后，分享链接、二维码、Clash 和 Surge 订阅都会带上混淆密码，普通 HTTP/3 客户端无法访问该 UDP 端口的伪装页面。Surge 的 `salamander-password` 需要 Mac 6.4.3 或更新版本。已有实例可在覆盖端口时启用。

新装或覆盖 REALITY 实例时，如 SNI 与已安装的 CA 证书域名一致，默认使用本机 Nginx 的 `127.0.0.1:8443` 作为握手目标。该端口需要留给回落服务，Xray 也可手动指定其他目标。Xray 26.9.8 起生成的 REALITY 分享链接和适用的 Clash 订阅会包含 mihomo 的 ML-KEM 兼容选项。mihomo 1.19.31 起支持从链接读取该选项。升级后可在订阅管理中刷新已发布的订阅。

Xray 用户增删、启停与配置更新使用同一事务；验证或重启失败会恢复用户状态、配置和分享文件，到期禁用失败后仍可重试。已停止的服务在修改用户时保持停止。

安装、新增或替换 VLESS ENC 端口时，可选择启用 Vision 流控，提示 `[y/N]`，默认关闭。同一端口的用户共享该设置，旧配置保持关闭；重新配置端口时可重新选择。Vision 可减少符合条件的内层 TLS 1.3 流量的重复加解密开销，ENC 本身不依赖它；开启后仍为 RAW TCP + ENC，不启用外层 TLS。服务端与客户端的 `flow=xtls-rprx-vision` 必须匹配，脚本会同步生成分享链接、二维码、用户分享和 Surge 配置及订阅，客户端应重新导入更新后的配置。

Surge 自 iOS 6.0.0 / Mac 6.12.0 起支持 VLESS。脚本提供普通 REALITY、VLESS Encryption、XHTTP + REALITY（包括叠加 Encryption）的通用分享链接、可粘贴到 `[Proxy]` 的 Surge 配置行和 Surge 订阅。按 [Surge 官方文档](https://manual.nssurge.com/policies/vless.html) 输出 `username`、`flow`、`sni`、`reality-public-key`、`reality-short-id`、`encryption` 和 `xhttp-*` 字段；XHTTP 支持四种模式，外部同类链接保留路径、Host 和模式。外部 WS / HTTPUpgrade / gRPC、普通 TLS、高级 XHTTP `extra` 和 `downloadSettings` 暂不转换为 Surge，跳过时会说明原因。Clash 订阅中的 VLESS 仍仅导出未叠加 Encryption 的 RAW REALITY。

分享链接、二维码、用户分享和订阅统一使用地区 emoji 与大写简称，例如 `🇯🇵 REALITY-443`、`🇯🇵 ENC-8443`、`🇯🇵 XHTTP-2053`、`🇯🇵 SNELL6-443`。多用户附加大写用户名，重名时补实现标识或编号；名称中的大小写转换不影响实际账户名、密码、密钥和路径。地区按连接服务器地址查询，外部域名先解析 IPv4，再解析 IPv6；无法确定地区时使用 `🌐`。外部节点导出时重新命名，原始导入内容保留；SOCKS5 分享使用支持备注的 `socks5://` URI。

## 规则策略

进入 `vless` 的「分流管理」时选择内核；只安装一个内核就直接进入，同时安装两个时可通过「切换内核」切换。sing-box 和 Xray 使用相同的简洁布局，标题显示当前内核，规则列表、配置检查和查看配置均对应当前内核，不再混合展示两套规则。分类统一显示为 AI、YouTube、X 等名称，链式出口直接显示节点名，默认不再显示 `[ALL]`；sing-box 中明确设置的 IP 版本限制或优先级仍会显示。

两个内核都通过「配置分流规则 → 设置规则」选择分类和出口，也可删除、调整顺序；选择链式出口时按编号选择节点，无需输入节点名称，输入 `0` 返回。sing-box 的直连出口和访问限制放在「更多设置」。设置、删除或排序完成后自动保存并生效，无需额外应用；检查或重启失败时恢复原配置，已停止的服务保持停止。「检查配置」只读校验所选内核的现有配置，不启动服务；实际流量是否按预期分流仍需从客户端验证。

在「分流管理」中，两个内核共用相同的操作编号。`[3]` 配置分流规则，`[4]` 打开规则集管理，`[5]` 检查配置，`[6]` 查看配置。sing-box 另有 `[7]` 更多设置。同时安装两个内核时可以按 `9` 切换。

「规则集管理」按分类显示规则来源和本地校验状态。同一分类的多个文件合并为一行，任一文件缺失或校验失败时会显示「无效或缺失」。页面还显示最近一次手动或定时检查的时间和结果，以及启用自动更新后的下次执行时间。

- **[1] 立即更新规则集** 会忽略 24 小时缓存，立即刷新所选内核当前使用的规则。sing-box 将 Sukka 和 Yuu 的 JSON 下载到私有暂存目录，校验并编译为 SRS 后再替换本地文件。下载或编译失败时保留原文件，配置校验或重启失败时回滚。没有启用定时任务时，生成配置仍会按需检查 24 小时缓存。
- **[2] 关闭自动更新 / 开启自动更新** 根据当前状态显示下一步操作，同时作用于两个内核。
- **使用 systemd 时自动更新默认开启**。安装 sing-box 或 Xray 后自动启用，已有部署升级后首次进入 `vless` 主菜单时会补装定时任务。通过「规则集管理」关闭后，添加协议、再次进入菜单或升级都会保留关闭选择。`sing-lite-rules.timer` 每天按服务器本地时间在 04:00 至 05:00 随机执行一次，错过时可补跑。定时检查跳过未使用的规则，规则内容未变化或服务已停止时不重启。关闭或卸载时移除定时任务。Alpine/OpenRC 可使用手动更新。
- 使用 `vless --update-rules` 可立即执行与定时器相同的检查。一个内核更新失败时仍会检查另一个，命令最终返回非零。可用 `journalctl -u sing-lite-rules.service` 查看定时执行日志。

在两个内核的「设置规则」中都可以输入 `c` 添加自定义域名。例如输入 `example.com,example.org` 并选择出口，这条规则会匹配两个域名及其子域名。每个内核独立保存规则、出口选择和优先级，可添加多条、删除或调整顺序。sing-box 的自定义规则还支持 IP 和 Sukka 规则集。

WARP 和链式节点池由两个内核共享，管理页会标明「共享出口」；分流规则和优先级仍分别保存。Xray 界面不提供 sing-box 的负载均衡组或其他专属设置。

通过分享链接添加链式节点后，可选择「立即将此节点用于分流」。同时安装 sing-box 和 Xray 时，先选择目标内核。只安装一个内核时直接进入设置。选择分流分类后，刚添加的节点会作为该规则的出口。取消设置或规则应用失败时，节点仍保存在共享节点池中。

Xray 五类预设统一使用 [Loyalsoldier/v2ray-rules-dat](https://github.com/Loyalsoldier/v2ray-rules-dat/releases) 发布的成品 `geosite.dat` 和 `geoip.dat`：

| 分类（默认优先级） | 域名规则 | IP 规则 |
| --- | --- | --- |
| AI | `geosite:category-ai-!cn` | 无 |
| YouTube | `geosite:youtube` | 无 |
| X | `geosite:twitter` | `geoip:twitter` |
| Google | `geosite:google` | 默认不使用 |
| 国内流量 | `geosite:cn`（直连、WARP 或链式节点） | `geoip:cn` |

Xray 的「国内流量 → 拦截」仅匹配 `geoip:cn` 中的中国大陆 IPv4 和 IPv6 网段。这样可避免因域名同时收录在 Google 和 `geosite:cn` 而触发拦截。已有拦截规则在重新保存或重建 Xray 配置后采用此行为。 [233boy/Xray 服务端配置](https://github.com/233boy/Xray/blob/main/src/core.sh#L426-L432)

Xray 全局先输出域名规则（site 块），包括自定义域名和预设域名，再输出 X 和国内的独立 IP 规则（ip 块），non_ip 块为空；各块内部遵循所选优先级。新增自定义域名默认放在首位，可通过「调整顺序」移动。AI、YouTube 必须排在 Google 之前，无效排序会给出中文说明。五类预设同时覆盖 IPv4、IPv6。启用 HTTP、TLS、QUIC 域名嗅探，`routeOnly` 保留原始连接目标；`IPOnDemand` 在域名未命中且进入 IP 匹配阶段时解析域名，内置 DNS 使用系统解析器。

升级 Xray 时，脚本会根据已有节点和分流规则重新生成链式出站及官方 WARP 的 SOCKS 出站，使用 26.11.9 和 26.12.22 均支持的扁平 `settings` 格式。无需重新添加节点。

每类出口可选择直连、拦截、WARP 或链式节点。国内流量也由用户选择出口，只有选择拦截才阻断。WARP 复用现有账户：官方客户端使用本机 SOCKS5，WGCF 使用 Xray 原生 WireGuard 出站和用户态网络栈。共享节点池中的 SOCKS5、HTTP、Shadowsocks、VMess、VLESS、Trojan 可转换为原生 Xray 出站；认证、TLS、REALITY、流控和传输参数必须完整表达，否则拒绝选择或应用并说明原因。此功能沿用现有导入格式，不接入 Xray 负载均衡组或用户级路由。节点改名、覆盖、删除及 WARP 账户或模式变更会维护引用；涉及两个内核时，任何配置检查或重启失败均恢复原数据库、配置、资源指向和运行状态，原先停止的服务保持停止。

首次应用 Xray 预设分流时，从同一发布版本下载两份 DAT 及 SHA-256 文件，在私有暂存目录完成校验并使用官方 Xray 检查全部五类标签，通过 `/etc/sing-lite/xray-rules` 原子切换资源目录。仅配置自定义域名时无需下载 DAT。应用预设配置时，规则超过 24 小时会尝试刷新；也可在 Xray 分流界面手动更新。自动刷新失败时会提示并继续使用通过校验的旧规则；首次下载失败、旧规则无效或手动更新失败会拒绝应用。远程版本查询不使用持久缓存。

sing-box 继续使用以下规则源，其规则和顺序不迁移到 Xray：

| 分类 | 规则来源 |
| --- | --- |
| AI、Stream、Stream JP | [Sukka](https://ruleset.skk.moe/) 的 `non_ip`、`ip` 规则 |
| 广告屏蔽 | Sukka 的 `domainset/reject`、`non_ip/reject`、`ip/reject` |
| 国内流量 | Sukka 的 `non_ip/domestic`、`ip/china_ip` |
| YouTube、Google | [Yuu518/sing-box-rules](https://github.com/Yuu518/sing-box-rules/tree/rule_set/rule_set_site) 的 site 域名规则 |
| Twitter | Yuu 的 `rule_set_site/twitter.json` 和 `rule_set_ip/twitter.json`，分别放在 `site`、`ip` 阶段 |
| 自定义、所有流量 | 自定义域名/IP/规则集及兜底规则 |

全局匹配顺序为 `site（含 domainset）→ non_ip → ip → 所有流量`，各块内部保持分流优先级。YouTube、Google、Twitter 的 `rule_set_site` 均放在第一块；为兼容已有配置，其规则集标签保留 `yuu-non-ip-*` 名称。默认 Stream JP 优先于 Stream，YouTube 优先于 Google。支持直连、WARP 和链式代理出口；URLTest 选择最低延迟节点，Selector 固定选择首节点。
