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

# 1) 追加一个自定义 feed（例如 kenzok8 的插件集），然后重新 install 该 feed
#    echo 'src-git kenzok8 https://github.com/kenzok8/openwrt-packages.git' >> feeds.conf.default
#    ./scripts/feeds update kenzok8
#    ./scripts/feeds install -a -p kenzok8

# 2) 删除不想要的默认包（改的是源码树里的 Package/install，或直接改 .config）
#    sed -i '/luci-app-zte-sqm/d' target/linux/zte/image/pon-onus.mk

# 3) 打补丁 / 改源码：现在没有独立的 patch 步骤，直接在这里 patch -p1 或 sed
#    patch -p1 --batch --forward < /path/to/0001-xxx.patch

# 4) 固定版本号 / 发行标识
#    sed -i 's/^VERSION_NUMBER:=.*/VERSION_NUMBER:=25.12-SNAPSHOT/' include/version.mk

# ---------------------------------------------------------------------------
# 上游仓库地址（换镜像或换分支改这里）
# ---------------------------------------------------------------------------
SMALL_REPO="https://github.com/kenzok8/small"

# ---------------------------------------------------------------------------
# 删掉 feeds 中与本地克隆重复的包
# ---------------------------------------------------------------------------
# feeds install -a 会把 feeds 里的包软链到 package/feeds/<feed>/<pkg>。本地再
# 克隆一份同名包，就会出现两个 Makefile 提供同一个包名，构建时随机取其中一个，
# 所以先删掉 feeds 里的那份，再清掉指向它的失效软链（-xtype l）。
remove_feed_duplicates() {
  local repo_dir="$1" pkgdir pkgname
  if [ -d "$repo_dir" ]; then
    for pkgdir in "$repo_dir"/*/; do
      [ -f "$pkgdir/Makefile" ] || continue
      pkgname=$(basename "$pkgdir")
      [ -n "$pkgname" ] || continue
      find feeds -type d -name "$pkgname" -prune \
        -exec sh -c '[ -f "$1/Makefile" ] && rm -rf "$1" && echo "removed $1"' _ {} \; 2>/dev/null || true
    done
  fi
  # 清掉 feeds install -a 留下、已经指向被删目录的软链。
  find package/feeds -xtype l -delete 2>/dev/null || true
}

# ---------------------------------------------------------------------------
# 引入 kenzok8/small 插件源
# ---------------------------------------------------------------------------
# 直接克隆进 package/ 下（构建会递归扫描 package/），不需要再 feeds install。
# 与 feeds 重名的包会删掉 feeds 里的那份，保证本地这份是唯一的一份。
rm -rf package/small
git clone --depth=1 "$SMALL_REPO" package/small
remove_feed_duplicates package/small
echo "[diy] 已引入 kenzok8/small: $(find package/small -mindepth 2 -maxdepth 2 -name Makefile | wc -l) 个包"

# ---------------------------------------------------------------------------
# 本地预编译包：Prism 定制 BTTL SEC 硬件加速核心
# ---------------------------------------------------------------------------
# Actions-ZWRT 仓库根下 packages/ 里维护预编译核心的 OpenWrt 包定义，
# 克隆下来的 ZWRT 源码树本身没有它们；复制进 package/ 后 make defconfig
# 会扫描并把配置里勾选的 prism-core-* 纳入固件。
LOCAL_PKG_SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")/../packages" && pwd)"
for pkg in prism-core-mihomo prism-core-singbox; do
  rm -rf "package/$pkg"
  cp -a "$LOCAL_PKG_SRC/$pkg" "package/$pkg"
done
echo "[diy] 已复制本地包: prism-core-mihomo prism-core-singbox"

# ---------------------------------------------------------------------------
# 无条件替换：SmartDNS / Argon 主题 / Rust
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
  find package/feeds -xtype l -delete 2>/dev/null || true
fi

# 换 Rust 工具链：上游定期清理LLVM artifacts使得llvm.download-ci-llvm = true失败
rm -rf feeds/packages/lang/rust && echo "Update rust latest version"
git clone https://github.com/sbwml/packages_lang_rust feeds/packages/lang/rust

echo "[diy] done"
