#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-only
#
# 自定义改动钩子，由 workflow 在「feeds install 完成之后、make defconfig 之前」执行。
# 工作目录就是源码树（$GITHUB_WORKSPACE/ZWRT）。
#
# 默认什么都不做：ZWRT 的 feeds.conf.default 已经钉死 packages / luci / routing /
# telephony 的 commit，直接改它会让编译结果脱离上游基线，所以不建议替换整份 feeds。
#
# 常用改法（需要时自行取消注释）：

set -e

echo "[diy] cwd=$(pwd)"

# ---------------------------------------------------------------------------
# 上游仓库地址（换镜像或换分支改这里）
# ---------------------------------------------------------------------------
HONK_REPO="https://github.com/kenzok8/openwrt-honk"
DAEDE_REPO="https://github.com/kenzok8/openwrt-daede"
NIKKI_REPO="https://github.com/nikkinikki-org/OpenWrt-nikki"

git clone --depth=1 "$HONK_REPO" package/honk
git clone --depth=1 "$DAEDE_REPO" package/daede
rm -rf package/honk/{ci,docs,scripts,.github}
rm -rf package/daede/{ci,docs,scripts,.github}
rm -rf package/network/services/dae
rm -rf feeds/packages/net/{dae,daed,honk}
rm -rf feeds/luci/applications/{luci-app-dae,luci-app-daed,luci-app-honk}
git clone --depth=1 "$NIKKI_REPO" package/nikki
rm -rf feeds/packages/net/{mihomo*,nikki}
rm -rf feeds/luci/applications/luci-app-nikki

# ---------------------------------------------------------------------------
# 本地预编译包：Prism 定制 BTTL SEC 硬件加速核心与外部控制面板 UI
# ---------------------------------------------------------------------------
# Actions-ZWRT 仓库根下 packages/ 里维护预编译核心 / UI 的 OpenWrt 包定义，
# 克隆下来的 ZWRT 源码树本身没有它们；复制进 package/ 后 make defconfig
# 会扫描并把配置里勾选的 prism-core-* / prism-ui-* 纳入固件。
LOCAL_PKG_SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")/../packages" && pwd)"
for pkg in prism-core-mihomo prism-core-singbox prism-ui-metacubexd; do
  rm -rf "package/$pkg"
  cp -a "$LOCAL_PKG_SRC/$pkg" "package/$pkg"
done
echo "[diy] 已复制本地包: prism-core-mihomo prism-core-singbox prism-ui-metacubexd"

# ---------------------------------------------------------------------------
# 无条件替换：SmartDNS / Argon 主题 / Go / Rust
# ---------------------------------------------------------------------------
# 替换 SmartDNS：换成预编译的 smartdns-lite（含 WebUI），并清掉 feeds 里同名的旧 LuCI
git clone --depth=1 -b lite https://github.com/Ljzkirito/smartdns-openwrt package/smartdns-custom
rm -rf feeds/luci/applications/luci-app-smartdns
rm -rf feeds/packages/net/smartdns

# 替换 luci-theme-argon：feeds 里版本偏旧，改用上游 master
rm -rf feeds/luci/themes/luci-theme-argon && echo "removed feeds/luci/themes/luci-theme-argon"
git clone https://github.com/jerrykuku/luci-theme-argon.git feeds/luci/themes/luci-theme-argon
# 去掉可能存在的 argon 配置页，避免与本仓库配置集冲突
if [ -d feeds/luci/applications/luci-app-argon-config ]; then
  echo "Found luci-app-argon-config, removing ..."
  rm -rf feeds/luci/applications/luci-app-argon-config
fi

# 换 Go 最新工具链
rm -rf feeds/packages/lang/golang && echo "Update golang latest version"
git clone --depth=1 https://github.com/sbwml/packages_lang_golang feeds/packages/lang/golang

# 换 Rust 工具链：上游定期清理LLVM artifacts使得llvm.download-ci-llvm = true失败
rm -rf feeds/packages/lang/rust && echo "Update rust latest version"
git clone https://github.com/sbwml/packages_lang_rust feeds/packages/lang/rust

find package/feeds -xtype l -delete 2>/dev/null || true
echo "[diy] done"
