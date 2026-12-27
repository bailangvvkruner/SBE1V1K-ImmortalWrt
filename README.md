# SBE1V1K / RTQ7300T 满血 OpenWrt 固件

面向 **Askey Spectrum SBE1V1K（RTQ7300T / EBE1V1K）** 的完整功能 ImmortalWrt/OpenWrt 构建仓库：
IPQ9570 + 3× QCN9274（ath12k，Wi‑Fi 7 三频），8 GB eMMC，2×1G + 1×2.5G LAN，1×10G WAN，
PWM 机箱风扇、PWM RGB 状态灯、4 组 PHY 端口灯。

> 基线：`VIKINGYFY/immortalwrt` 的 `owrt` 分支，固定提交
> `b02886bdd49254bf9f7427d0eb9221cf088ed217`（Linux 6.18.68，ath12k 固件 `774f0cc`，
> `cma=320M`，QCOM PPE 硬件加速/PPPoE/VLAN/flowtable，Wi‑Fi 7 MLO）。

本仓库只保存 **SBE1V1K 的设备差异、补丁、overlay、配置与 CI**，不重复提交上游源码。
所有修改都可以通过 `scripts/apply.sh` 叠加到上游源码树，升级上游时只需更新固定提交并重放补丁。

## 已包含的功能

### 网络 / 硬件加速
- **QCOM PPE + EDMA 主线驱动**：IPv4/IPv6 flowtable 硬件卸载、PPPoE（含 VLAN 上的 PPPoE）、
  VLAN/QinQ、隧道、虚拟端口、Direct Switch、PPE QoS（`luci-app-qca-ppe-qos`）。
- **PPPoE PMTU 修正**（`patches/kernel/0708`）：PPPoE 封装占用 8 字节，flow path MTU 扣减
  `PPPOE_SES_HLEN`，避免 1493–1500 字节包被硬件当超长帧丢弃。
- **10G WAN RTL8261BE / 2.5G LAN QCA8081 / 1G LAN QCA8075**：
  - VK 基线已含 RTL8261C/D LED、SerDes lane polarity、复位/EEE 修正；
  - 设备 DTS 增加 `qcom,tx-drive-strength-milliwatt = <300>`（避免 QSGMII 通道 CRC 错误）；
  - 增加 QCA8081 hibernation 关闭补丁（`0710`）与 active-high LED 极性补丁（`0712`）。
- **大分区 GPT sysupgrade 修正**（`patches/0003`）：HTTP U-Boot “large” 布局的 `kernel` 分区
  与主线 `0:HLOS` 自动识别，避免 sysupgrade 只写 rootfs 不写内核导致变砖。

### 端口 LED
- 参考 Kenneth Kasilag / Crescentm 的 SBE1V1K 工作，DTS 描述 QCA8081、QCA8075、RTL8261BE 的 LED，
  `board.d/01_leds` 设置 netdev trigger 并下放到 PHY 硬件：
  - lan1：2.5G 绿 / 1G 绿+黄 / 100M 黄；
  - lan2/lan3：1G 绿 / 100M·10M 黄；
  - wan：10G/5G/2.5G 绿 / 1G·100M 琥珀。
- 状态灯仍为 VK 基线的 PWM RGB（blue/red/green），由 `ledctl` 控制。

### 风扇与 RGB 状态灯
- 移植 `xmj1018/IPQ95XX-CI` 的 `fanctl` / `ledctl` 后端与 LuCI 大界面（`风扇控制`、`RGB 状态灯`），
  板级守卫只匹配 `askey,sbe1v1k`：
  - 风扇：内核 thermal 自动 / 手动 / 关闭 / 温度曲线，过温兜底，RPM 转速（若驱动提供 `fan1_input`）；
  - RGB：静态 / 呼吸 / 闪烁 / 彩虹，颜色、亮度、速度可调。

### 无线
- 三频默认 AP：`SBE1V1K-2.4G`、`SBE1V1K-5.2G`（或 `-5.8G`，取决于默认信道）、`SBE1V1K-6G`，
  默认密钥 `12345678`（来自 `/etc/config/router-tool` 的出厂输入）。
- 首次启动自动添加 **三链路 AP MLD**：`SBE1V1K-MLO`（radio0+radio1+radio2，SAE/WPA3，PMF 必须，
  `mlo=1`），由 `/usr/libexec/sbe1v1k-wifi-init` 在三个 radio 配置就绪后写入。
- 无线延迟启动自愈：等待三个 radio 配置 → 若启用 radio 未全部 up，最多重载 8 次（每次 15 秒）；
  解决 ath12k 首 PHY 注册后仍需加载校准/固件、hostapd 抢跑的问题。
- VK 基线已含：`108` 未知 DMA ring caps 跳过、`142` regd 完成事件、`701` DT MAC、
  `908` WMI endpoints 按 PHY 能力限制、`935` 信道切换前停 AP、PPE VP 帧网络头设置等 95 个 ath12k 补丁。
- 默认 `country=US`（VK/mac80211.uc 默认），6 GHz 可用；在非美国地区使用请自行在 LuCI 改为当地
  国家代码并遵守当地法规（CN 下 6 GHz 不可用）。
- 三频信道固定（`99-sbe1v1k-wireless-channels`）：6G ch73 EHT320、5G ch36 EHT80（非 DFS，免 60 秒 CAC）、
  2.4G ch6 EHT20；避免 ACS 选到 DFS 信道导致 5G/6G 长时间不可见。
- 启动参数增加 `panic=10 sysrq_always_enabled=1`（`patches/0004`）：内核 panic 10 秒后自动复位，
  便于串口 guardian 捕获 U-Boot；内核完全早期挂死仍受 chainloader 关闭 APSS watchdog 限制。
- **新固件 5 分钟 LuCI/HTTP 看门狗**（`overlay/usr/bin/luci-watchdog.sh`、`/etc/init.d/luci-watchdog`）：
  启动后 300 秒内没有任何访问本机 80/443 端口（LuCI/HTTP）的 TCP 连接时自动 `reboot -f`；
  检测到访问即解除本次启动的门限。使用 conntrack + `/proc/net/tcp`，短连接也能被捕获。

### 应用 / 存储 / 诊断
- LuCI：Argon 主题、中文语言、Package Manager、iStore（`luci-app-store`）、File Manager、TTYD、
  ACME、Docker（Dockerman）、Aria2、Samba4、DDNS、UPnP、SQM、nlbwmon、Statistics、SmartDNS、
  Adblock Fast、WireGuard、WOL、Commands、Router Tool。
- 存储：`block-mount`、`kmod-fs-f2fs`、`e2fsprogs`、`f2fs-tools`、`lsblk`、`fdisk`、`parted`。
- 诊断：`bash`、`curl`、`htop`、`jq`、`nano-full`、`openssh-sftp-server`、`xz-utils`、
  `ethtool-full`、`iperf3`、`pciutils`、`tcpdump-mini`。
- 按 SBE1V1K 实际硬件禁用未引出的 USB3 控制器包（`kmod-usb3` / `kmod-usb-dwc3*`）。

## 默认值

| 项目 | 默认值 |
|---|---|
| LAN IP | `192.168.10.2/24`，网关/DNS `192.168.10.1`；关闭 LAN DHCP/DHCPv6/RA/NDP |
| 主机名 | `SBE1V1K`（仅当仍是 `OWRT`/`OpenWrt` 时改写） |
| root 密码 | 空（首次登录请立即设置） |
| 2.4G / 5G / 6G SSID | `SBE1V1K-2.4G` / `SBE1V1K-5.2G` 或 `-5.8G` / `SBE1V1K-6G` |
| MLO SSID | `SBE1V1K-MLO`（SAE，密钥 `12345678`） |
| Wi‑Fi 密钥 | `12345678`（WPA2/WPA3 混合；6G/MLO 为 SAE） |
| 国家代码 | `US`（可改；请遵守当地法规） |
| 风扇 | `curve`，曲线 `40:20,50:35,65:60,80:100`，过温 92°C 全速 |
| RGB 状态灯 | 静态 `#1e90ff`，亮度 100 |
| 升级 | 自动识别 `kernel` 或 `0:HLOS` 分区（large GPT / 主线 GPT 均支持） |

这些默认值只在首次启动/升级后仍为通用默认时生效；用户改过的 LAN IP/主机名不会被覆盖。

## 目录结构

```
config/                sbe1v1k.seed / packages.list / sbe1v1k.config
overlay/               直接叠加到 OpenWrt 根文件系统的文件
  etc/config/          fan, led, router-tool 出厂配置
  etc/init.d/          fanctl, ledctl, sbe1v1k-wifi-init
  etc/uci-defaults/    99-sbe1v1k-defaults, 99-sbe1v1k-enable-services
  usr/sbin/            fanctl, ledctl
  usr/libexec/         sbe1v1k-wifi-init
  www/luci-static/...  fan.js, led.js
  usr/share/luci/...   menu.d / acl.d
patches/               目标树补丁（DTS、board.d、platform.sh）
patches/kernel/        qualcommbe/patches-6.18 内核补丁
patches/ath12k/        mac80211/patches/ath12k 补丁（当前为空，VK 已含）
scripts/apply.sh       把本仓库叠加到上游源码
scripts/build.sh       本地/CI 一键构建
.github/workflows/     GitHub Actions 构建与 Release
```

## 构建

### 本地 / 远程 Linux

```sh
# 1) 获取固定上游源码（或使用已有 VK owrt 树）
mkdir -p openwrt
curl -fL -o /tmp/vk.tar.gz \
  https://github.com/VIKINGYFY/immortalwrt/archive/b02886bdd49254bf9f7427d0eb9221cf088ed217.tar.gz
tar -xzf /tmp/vk.tar.gz --strip-components=1 -C openwrt

# 2) 叠加本仓库
./scripts/apply.sh "$PWD/openwrt"

# 3) feeds + 配置 + 编译
cd openwrt
./scripts/feeds update -a
./scripts/feeds install -a
cp ../config/sbe1v1k.config .config
make defconfig
make -j"$(nproc)" V=s
```

产物位于 `openwrt/bin/targets/qualcommbe/ipq95xx/`：
`*askey_sbe1v1k*squashfs-sysupgrade.bin`、`*askey_sbe1v1k*initramfs-uImage.itb`、manifest、sha256sums。

> 以 root 编译时请设置 `FORCE_UNSAFE_CONFIGURE=1`（容器内构建必需）。

### GitHub Actions

推送 `v*` 标签或手动触发 `Build SBE1V1K Full Image`：
- 自动下载固定上游源码 → 应用本仓库补丁/overlay → feeds → 编译；
- 上传 sysupgrade/initramfs/manifest 到 workflow artifact；
- 标签构建自动创建 GitHub Release。

## 刷机说明

- **已运行 OpenWrt/ImmortalWrt**：LuCI → 系统 → 备份/升级，选择
  `*askey_sbe1v1k*squashfs-sysupgrade.bin`，**不要勾选保留配置**（从其他固件首次迁移时），
  或命令行 `sysupgrade -n <image>`。本仓库的 `platform.sh` 同时支持主线 GPT（`0:HLOS`）和
  HTTP U-Boot “large” GPT（`kernel` 分区）。
- **原厂固件首次刷入**：需先通过 U-Boot HTTP 恢复/串口刷入支持该布局的 U-Boot 与 OpenWrt 工厂镜像
  （参考 `yjy116/Immortalwrt-CI-SBE1V1K`、`yahuisme/sbe1v1k-immortalwrt` 的首刷文档与
  `sbe1v1k-chainloader`）。本仓库不修改 bootloader 分区。
- 刷入后访问 `http://192.168.2.1`，首次登录设置 root 密码。

## 来源与致谢

- **VIKINGYFY/immortalwrt `owrt`**：主线 6.18 基线、CMA、PPE、ath12k、固件与默认包。
- **LS3434/openwrt-sbe1v1k**：PPPoE/VLAN/MTU 修复、QSGMII TX drive、PHY LED 与 SBE1V1K 实测。
- **Crescentm/sbe1v1k-firmware**：QCA8075/RTL8261BE LED 节点、QCA8081 hibernation / LED 极性补丁。
- **Kenneth Kasilag（hurrian/openwrt-w1700k）**：SBE1V1K PHY LED 初始工作。
- **xmj1018/IPQ95XX-CI**：fanctl/ledctl 及 LuCI 大界面、large GPT sysupgrade 修正。
- **rothdren-lion/gwrt-immortalwrt**：ath12k 延迟启动/自愈思路。
- **Dedrimer/SBE1V1K**：满血包清单与构建脚本参考。
- **xiayuya12、yahuisme、OneNAS-space、OLGTX303、Hirsi-He、yjy116、yefeng8771** 等公开 SBE1V1K 仓库。

## 已知限制 / 待实机验证

- CI 只做构建验证；无线 MLO、PPPoE on VLAN、10G 协商、风扇/灯光、sysupgrade 需在 SBE1V1K 实机复测。
- 不含 QSDK/NSS 路线（claus778/Hirsi-He 等），本仓库基于主线 6.18 PPE；NSS 满血需整体切换 QSDK。
- 不含 Bluetooth LE（roooccc/SBE1V1K-Lite 的 cpcd/固件方案）与 USB3（硬件未引出）。
- 默认 `country=US` 仅为沿用上游/发布说明；请按所在地法规修改。

## 已构建并验证的产物

2026-12-24 在远程 Docker 构建机（`owbuild-builder:bookworm`，Linux 6.18.68，`USE_APK=y`）完整编译通过，
产物已上传至 GitHub Release：[`v20261224`](https://github.com/bailangvvkruner/SBE1V1K-ImmortalWrt/releases/tag/v20261224)（本地 `dist/` 保留同一份，不提交到 git）：

| 文件 | 大小 | SHA-256 |
|---|---:|---|
| `immortalwrt-qualcommbe-ipq95xx-askey_sbe1v1k-squashfs-sysupgrade.bin` | 101 MB | `346bce546248f5199e6306685e25762d43946e05f0f0fc6e6b242c0390c25b09` |
| `immortalwrt-qualcommbe-ipq95xx-askey_sbe1v1k-squashfs-factory.bin` | 95 MB | `971aeadd8bfdbf05519bcd57aa2ba2fdfe22e1dc06c3c79813be244a8a38d60f` |
| `immortalwrt-qualcommbe-ipq95xx-askey_sbe1v1k-initramfs-uImage.itb` | 103 MB | `c4d89b9bf966ff72447cd9f457a066480f96f45e2833816295f333e51e202e5b` |

构建根文件系统中已确认存在：`fanctl` / `ledctl` 及 LuCI 视图与 ACL、`sbe1v1k-wifi-init`、
`99-sbe1v1k-defaults`、`etc/config/{fan,led,router-tool}`、`01_leds` 端口灯规则、
`platform.sh` 的 `kernel`/`0:HLOS` 分区检测、DTS 端口 LED/`tx-drive-strength-milliwatt`、
内核 `PPPOE_SES_HLEN` 扣减及 QCA8081 hibernation/LED 极性补丁；manifest 包含 Docker、
iStore、Argon、中文语言包、Samba4、SmartDNS、WireGuard、PPE QoS 等。

> 本地离线/受限网络编译时，`scripts/patch-feeds.sh` 会替换 feeds 中 dockerd/docker 的
> `git-short-commit.sh`（原脚本在 Build/Prepare 阶段执行 `git fetch` 访问 GitHub 校验提交），
> 改为从包 Makefile 读取已固定的提交号；`scripts/apply.sh` 还会在无 `.git` 的源码包中写入
> `version` 文件，避免 apk 拒绝 `~unknown` 版本号。
