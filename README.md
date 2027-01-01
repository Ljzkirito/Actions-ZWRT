# Actions-ZWRT

用 GitHub Actions 云编译 **ZWRT** 固件（上游：[fxfall/ZWRT](https://github.com/fxfall/ZWRT)，默认分支 `master`）。

ZWRT 是基于 ImmortalWrt `openwrt-25.12` + Linux 7.3.8 内核，面向中兴 ZX279133 / ZX279132
（ARM64 Cortex-A53）路由与光猫（XG-PON / 10G-EPON ONU）的适配项目。

**编译目标只有一个：ZTE ZXHN F7005MV3**（`zte/zx279133` 子目标，`zte_f7005mv3` 机型）

| 项目 | 值 |
| :--- | :--- |
| 上游源码 | `https://github.com/fxfall/ZWRT` |
| 分支 | `master`（可在手动触发时通过 `Branch` 指定） |
| Target System | `ZTE SoCs` |
| Subtarget | `ZX279133 based boards` |
| Target Profile | `ZTE ZXHN F7005MV3`（`zte_f7005mv3`） |
| 内核 | Linux 7.3.x |
| 产物目录 | `bin/targets/zte/zx279133/` |

F7005MV3 硬件：ZX279133 双核 A53 / 512 MiB DDR3 / 256 MiB SPI-NAND，
10G XG-PON 或 10G-EPON 光口（GN28L96 / GN28L97 校准）+ 1× 2.5G（RTL8221B）+ 3× 1G；
分区为 `16 MiB kernel` + `233 MiB` 共享动态 UBI（`ubi0:rootfs` + `ubi0:rootfs_data`）。

## 怎么用

1. push 到本仓库（workflow 需要 `workflow_dispatch`，必须在默认分支上）；
2. Actions → **Build ZWRT** → Run workflow；
   也可等待每天北京时间 05:00 的定时编译（定时任务固定 `Cache=false`）；
3. 手动触发参数：`Cache` 是否复用 toolchain 缓存（首次仍为完整编译）、`Branch` 上游源码分支名称（默认 `master`）；
4. 每次构建会矩阵并行编译 **mini** 与 **full** 两个版本（各自独立 runner）：
   - `mini`：轻量版，不含 `luci-app-zte-iptv` 和 `luci-theme-design`；
   - `full`：完整版，包含 `luci-app-zte-iptv`（以及 Prism / SmartDNS 等全部插件）；
5. 编译完成后固件会：
   - 分别作为 artifact `ZWRT_firmware_zte_f7005mv3_<mini|full>_<时间>` 上传；
   - 发布到 Release（tag 为 `年.月.日-时分`），保留最近 10 个，旧 Release 与 workflow 运行记录自动清理。

## 更新 Prism 预编译包

在 Actions 中手动运行 **Update Prism Packages** 工作流即可：

- 查询 `v62p7w24s9-pixel/mihomo-zte`、`v62p7w24s9-pixel/sing-box-zte`、`MetaCubeX/metacubexd`
  的最新 Release；
- 自动更新 `packages/prism-core-mihomo/`、`packages/prism-core-singbox/`、
  `packages/prism-ui-metacubexd/` 下的 `PKG_VERSION`、`PKG_RELEASE`、`PKG_HASH` 与描述版本号；
- 有变化时自动提交并推送 `Update Prism prebuilt packages`，无变化则直接结束。

## 产物

| 文件 | 用途 |
| :--- | :--- |
| `zwrt-zte-zx279133-zte_f7005mv3-squashfs-sysupgrade-mini.bin` | mini 版 sysupgrade 升级包（不含 IPTV），Web / 命令行升级用 |
| `zwrt-zte-zx279133-zte_f7005mv3-squashfs-sysupgrade-full.bin` | full 版 sysupgrade 升级包（含 IPTV），Web / 命令行升级用 |
| `zwrt-zte-zx279133-zte_f7005mv3-initramfs.itb` | mini 版内存引导镜像（仅上传 mini，保持原文件名），TTL / U-Boot 下先跑起来验证灯位与网口，不写闪存 |
| `build-mini.config` / `build-full.config` | 两个版本本次编译实际使用的完整 `.config`，便于复现 |

## 目录结构

```
.github/workflows/Build_ZWRT.yml   # 固件编译工作流
.github/workflows/Update_Prism_Packages.yml  # 手动更新 Prism 预编译核心 / UI 工作流
zte_f7005mv3-mini.config            # mini 版配置（轻量，不含 IPTV）
zte_f7005mv3-full.config            # full 版配置（完整，含 IPTV）
scripts/init.sh                     # runner 依赖安装（apt）
scripts/golang.sh                   # 生成 golang 外部 bootstrap 片段（跳过五级自举）
scripts/diy.sh                      # feeds install 之后的自定义钩子（引入上游插件源、复制本地包等）
scripts/update-prism-cidr.sh        # 编译前刷新 Prism 内置区域 IPv4 地址表（IPv6 保持上游自带）
scripts/update-flowproxy-chnroute.sh # 编译前刷新 FlowProxy 内置国内 IPv4 列表 chnroute.txt
scripts/update-prism-packages.py    # 查询上游最新 Release 并更新三个 Prism 预编译包 Makefile
packages/prism-core-mihomo/         # Prism 预编译定制 Mihomo 核心（BTTL SEC）OpenWrt 包
packages/prism-core-singbox/        # Prism 预编译定制 sing-box 核心（BTTL SEC）OpenWrt 包
packages/prism-ui-metacubexd/       # Prism 预编译外部控制面板 UI（MetaCubeXD）OpenWrt 包
```

构建环境里额外备好三件工具，都不参与默认机型编译，只为以后加包时省事：

| 工具 | 来源 | 用途 |
| :--- | :--- | :--- |
| Go（oldstable） | `actions/setup-go` | 给 `golang-*` 包与编译期调用 go 的 host 工具用；`scripts/golang.sh` 把它的 GOROOT 写成 `CONFIG_GOLANG_EXTERNAL_BOOTSTRAP_ROOT` 并关掉 `GOLANG_BUILD_BOOTSTRAP`，**跳过 1.4 → 1.24 五级自举**（省 60~100 分钟） |
| LLVM 22（clang / llvm / lld） | `scripts/init.sh` 直接从 Ubuntu 26.04（resolute）官方源安装 `clang-22 / llvm-22 / lld-22` 及 dev 包并软链到 `/usr/bin` | 后期编译 eBPF 包（dae / mcfast 等），由 `CONFIG_BPF_TOOLCHAIN_HOST=y` 使用，按版本号定位 `/usr/bin/{opt,llc,llvm-dis,llvm-strip}-22` |
| UPX | `crazy-max/ghaction-upx` | 部分包在镜像阶段会调 upx 压缩，缺了会被静默跳过 |

## 改配置

机型固定在仓库根的两份配置里，工作流按矩阵 `variant` 直接 `cp zte_f7005mv3-{mini,full}.config .config`，
**不会改文件里的任何一行**。要加插件，直接改对应配置文件末尾：

```
CONFIG_TARGET_zte=y
CONFIG_TARGET_zte_zx279133=y
CONFIG_TARGET_zte_zx279133_DEVICE_zte_f7005mv3=y

# 例：追加仓库内置插件
CONFIG_PACKAGE_luci-app-prism=y
```

两个版本的差异只在配置文件中体现：

- `zte_f7005mv3-mini.config`：轻量，不含 `luci-app-zte-iptv` 和 `luci-theme-design`
  （显式写 `# CONFIG_PACKAGE_luci-app-zte-iptv is not set`、
  `# CONFIG_PACKAGE_luci-theme-design is not set`；后者因为上游 `pon-onus.mk` 的
  `DEVICE_PACKAGES` 默认会选入 Design 主题，必须显式关闭）；
- `zte_f7005mv3-full.config`：完整，含 `CONFIG_PACKAGE_luci-app-zte-iptv=y`。

workflow 的 `Prepare .config` 在 `make defconfig` 之后会校验 IPTV 选项与版本匹配
（full 必须开、mini 必须关），同时校验 `CONFIG_TARGET_zte_zx279133_DEVICE_zte_f7005mv3=y` 确实在 `.config` 里，
对不上就直接报错，不会拿错误配置往下编。

将来真要换机型：把新机型的 `.config` 放到仓库根，同时改 workflow `env` 里的
`DEVICE` 和 `CONFIG_FILE` 两个值即可（没有下拉菜单了）。

feeds 保持上游原样：`feeds.conf.default` 里钉死了 packages / luci / routing / telephony 的
commit，**不要替换**，否则编译结果脱离上游基线。要加自己的 feed 或做源码改动，写在
`scripts/diy.sh` 里。

## 刷机前必读

- 上游 TTL 刷机教程（F7005MV3）：<https://github.com/fxfall/ZWRT/blob/next/docs/ttl-flash-f7005mv3.md>
- 分区与红线总览：<https://github.com/fxfall/ZWRT/blob/next/docs/README.md>
- 首次从原厂固件切到 ZWRT 前，**先完整备份所有原厂分区**（`u-boot` / `parameter tags` /
  `wlan` / `usercfg`）。PON 的 SN、MAC 与光模块校准数据只存在这些分区里，丢了固件无法恢复。

## 说明

- 工作流骨架来自 [P3TERX/Actions-OpenWrt](https://github.com/P3TERX/Actions-OpenWrt)（MIT），
  运行器磁盘释放思路来自 [klttr/ActionsBuildOpenWRT](https://github.com/klttr/ActionsBuildOpenWRT)。
- 单次构建含交叉工具链 + 内核，4 核 runner 约 2–4 小时；workflow 单步 `timeout` 300 分钟。
- 运行器硬钉 `runs-on: ubuntu-26.04`：`scripts/init.sh` 会校验 `VERSION_CODENAME=resolute`，
  不是 26.04 直接退出。要换 runner 版本必须同时改这两个地方。
- 不再打本地补丁：工作流已去掉 patch 步骤，源码改动一律走 `scripts/diy.sh`。
- eBPF 工具链使用 `scripts/init.sh` 从 Ubuntu 26.04（resolute）官方源 universe 安装的
  宿主 LLVM 22，配置为 `CONFIG_BPF_TOOLCHAIN_HOST=y`、`CONFIG_BPF_TOOLCHAIN_HOST_PATH` 留空。
  `include/bpf.mk` 会按 `clang --version` 的主版本号找到 `/usr/bin/opt-22`、`llc-22`、
  `llvm-dis-22`、`llvm-strip-22`；workflow 在 `Prepare .config` 后校验 `BPF_TOOLCHAIN_HOST=y` 生效。
  这避免了旧 `/opt/clang` 只有不带版本号后缀的 clang 23、缺少 `opt-23` 导致的 `opt-23-not-found`。
- `scripts/golang.sh` 只产出两行片段（`# CONFIG_GOLANG_BUILD_BOOTSTRAP is not set` +
  `CONFIG_GOLANG_EXTERNAL_BOOTSTRAP_ROOT="<GOROOT>"`），由 `Prepare .config` 追加到 `.config`
  末尾。两行缺一不可：只关 `BUILD_BOOTSTRAP` 会让 `BOOTSTRAP_DIR` 为空，只写 root 则仍然走五级自举。
