# Actions-ZWRT

用 GitHub Actions 云编译 **ZWRT** 固件（上游：[fxfall/ZWRT](https://github.com/fxfall/ZWRT)，分支 `next`）。

ZWRT 是基于 ImmortalWrt `openwrt-25.12` + Linux 7.3.8 内核，面向中兴 ZX279133 / ZX279132
（ARM64 Cortex-A53）路由与光猫（XG-PON / 10G-EPON ONU）的适配项目。

**默认编译目标：ZTE ZXHN F7005MV3**（`zte/zx279133` 子目标，`zte_f7005mv3` 机型）

| 项目 | 值 |
| :--- | :--- |
| 上游源码 | `https://github.com/fxfall/ZWRT` |
| 分支 | `next`（ZWRT v4.0 / ZFP V4.0 主线） |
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
3. 参数：
   - `DEVICE`：默认 `zte_f7005mv3`，下拉里也可以选同 target 的其他机型（F7005TV3、G7615AV5、G7615V2、SR1010、SG350H…）；
   - `Cache`：是否复用 toolchain 缓存，首次仍为完整编译；
4. 编译完成后固件会：
   - 作为 artifact `ZWRT_firmware_<DEVICE>_<时间>` 上传；
   - 发布到 Release（tag 为 `年.月.日-时分`），保留最近 10 个，旧 Release 与 workflow 运行记录自动清理。

## 产物

| 文件 | 用途 |
| :--- | :--- |
| `zwrt-zte-zx279133-<device>-squashfs-sysupgrade.bin` | sysupgrade 升级包（tar 封装），Web / 命令行升级用 |
| `zwrt-zte-zx279133-<device>-initramfs.itb` | 内存引导镜像，TTL / U-Boot 下先跑起来验证灯位与网口，不写闪存 |
| `build.config` | 本次编译实际使用的完整 `.config`，便于复现 |

## 目录结构

```
.github/workflows/Build_ZWRT.yml   # 唯一的编译工作流
configs/<DEVICE>.config             # 一个机型一个文件（15 份），文件名 = DEVICE 输入
scripts/init.sh                     # runner 依赖安装（apt + 预编 padjffs2/po2lmo）
scripts/golang.sh                   # 生成 golang 外部 bootstrap 片段（跳过五级自举）
scripts/diy.sh                      # feeds install 之后的自定义钩子（默认空操作）
```

构建环境里额外备好三件工具，都不参与默认机型编译，只为以后加包时省事：

| 工具 | 来源 | 用途 |
| :--- | :--- | :--- |
| Go（oldstable） | `actions/setup-go` | 给 `golang-*` 包与编译期调用 go 的 host 工具用；`scripts/golang.sh` 把它的 GOROOT 写成 `CONFIG_GOLANG_EXTERNAL_BOOTSTRAP_ROOT` 并关掉 `GOLANG_BUILD_BOOTSTRAP`，**跳过 1.4 → 1.24 五级自举**（省 60~100 分钟） |
| LLVM / clang | `sbwml/actions@install-llvm` → `/opt/clang` | 后期编译 eBPF 包（dae / mcfast 等），由 `CONFIG_BPF_TOOLCHAIN_HOST_PATH` 指过去 |
| UPX | `crazy-max/ghaction-upx` | 部分包在镜像阶段会调 upx 压缩，缺了会被静默跳过 |

## 改配置

**一个机型一个文件**：`configs/` 下每个 `<Target Profile>.config` 对应一个机型，工作流按
`DEVICE` 直接 `cp configs/<DEVICE>.config .config`，**不会改文件里的任何一行**。
要加插件，直接改对应机型文件的末尾：

```
CONFIG_TARGET_zte=y
CONFIG_TARGET_zte_zx279133=y
CONFIG_TARGET_zte_zx279133_DEVICE_zte_f7005mv3=y

# 例：追加仓库内置插件
CONFIG_PACKAGE_luci-app-zte-iptv=y
CONFIG_PACKAGE_luci-app-prism=y
```

新增机型 = 往 `configs/` 加一个 `<Profile>.config`，再把它加到 workflow 的 `DEVICE` 下拉选项里。
文件缺失或 `DEVICE_` 行与文件名不一致时，`make defconfig` 之后的校验会直接报错，不会编出别的设备的固件。

feeds 保持上游原样：`feeds.conf.default` 里钉死了 packages / luci / routing / telephony 的
commit，**不要替换**，否则编译结果脱离上游基线。要加自己的 feed 或做源码改动，写在
`scripts/diy.sh` 里。

## 刷机前必读

- 上游按机型的 TTL 刷机教程：<https://github.com/fxfall/ZWRT/blob/next/docs/ttl-flash-f7005mv3.md>
- 分区与红线总览：<https://github.com/fxfall/ZWRT/blob/next/docs/README.md>
- 首次从原厂固件切到 ZWRT 前，**先完整备份所有原厂分区**（`u-boot` / `parameter tags` /
  `wlan` / `usercfg`）。PON 的 SN、MAC 与光模块校准数据只存在这些分区里，丢了固件无法恢复。
- 上游提醒：`G7615` / `G7715V5` 目前只出 `initramfs.itb`（仅内存引导），不要当 sysupgrade 刷。

## 说明

- 工作流骨架来自 [P3TERX/Actions-OpenWrt](https://github.com/P3TERX/Actions-OpenWrt)（MIT），
  运行器磁盘释放思路来自 [klttr/ActionsBuildOpenWRT](https://github.com/klttr/ActionsBuildOpenWRT)。
- 单次构建含交叉工具链 + 内核，4 核 runner 约 2–4 小时；workflow 单步 `timeout` 300 分钟。
- 运行器硬钉 `runs-on: ubuntu-26.04`：`scripts/init.sh` 会校验 `VERSION_CODENAME=resolute`，
  不是 26.04 直接退出。要换 runner 版本必须同时改这两个地方。
- 不再打本地补丁：工作流已去掉 patch 步骤，源码改动一律走 `scripts/diy.sh`。
- `scripts/golang.sh` 只产出两行片段（`# CONFIG_GOLANG_BUILD_BOOTSTRAP is not set` +
  `CONFIG_GOLANG_EXTERNAL_BOOTSTRAP_ROOT="<GOROOT>"`），由 `Prepare .config` 追加到 `.config`
  末尾。两行缺一不可：只关 `BUILD_BOOTSTRAP` 会让 `BOOTSTRAP_DIR` 为空，只写 root 则仍然走五级自举。
