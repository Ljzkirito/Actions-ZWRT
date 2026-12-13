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

echo "[diy] done (no-op by default)"
