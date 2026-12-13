#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-only
#
# GitHub Actions runner 依赖安装脚本（ZWRT / ImmortalWrt 25.12 用）
#
# 硬钉 Ubuntu 26.04 (resolute)：workflow 里 runs-on: ubuntu-26.04，脚本不兼容
# 其它 Ubuntu / Debian 分支（bionic/focal/jammy/noble/bookworm 一律直接退出）。
#
# 相对上游 ImmortalWrt 官方脚本的差异：
#   - 只保留 resolute 的 apt 源与依赖，去掉 Debian / 其它 Ubuntu 分支判断
#   - 去掉国内网络（CHN_NET）判断与国内镜像：runner 在境外，官方源足够快
#   - 不安装 go / node：宿主 Go 由 workflow 的 actions/setup-go 提供，
#     LuCI 的 JS 压缩用 luci.mk 里的 jsmin（host C 工具），与 node 无关
#   - 不预装 upx：workflow 的 crazy-max/ghaction-upx 已经装好 upx
#   - clang / llvm / lld 仍然安装：workflow 会再用 sbwml/actions@install-llvm
#     覆盖成 /opt/clang，给 dae、mcfast 这类 eBPF 包用
#   - padjffs2 / po2lmo 预编（可选）：镜像里没有这两个 host 工具，预编可省下
#     一次源码编译；拉取失败只告警，不影响后续 make 自行编译
#
# 脚本内统一用 apt-get(8)：apt(8) 的 CLI 面向人机交互，非 tty 环境会打印
# "apt does not have a stable CLI interface" 警告，apt-get 才是脚本的安全接口。

set -euo pipefail

export DEBIAN_FRONTEND=noninteractive
export LC_ALL=C.UTF-8

# Dpkg::Use-Pty=0      关闭 dpkg 伪终端进度输出
# Acquire::Retries=3   源站抖动时自动重试，避免整个 workflow 因一次 5xx 失败
APT_OPTS=(-y -qq -o Dpkg::Use-Pty=0 -o Acquire::Retries=3)

echo "[INFO] Checking system info..."

. /etc/os-release
echo "  distro : ${PRETTY_NAME:-unknown}"
echo "  kernel : $(uname -r)"
echo "  arch   : $(uname -m)"

[ "$(uname -m)" = "x86_64" ] || { echo "[ERROR] 只支持 x86_64 runner，当前为 $(uname -m)。" >&2; exit 1; }
[ "$(id -u)" -eq 0 ] || { echo "[ERROR] 需要 root 权限运行（workflow 里用 sudo -E bash 调用）。" >&2; exit 1; }

# 26.04 及以上用了 xxd/7zip 这类新拆分包名；按 workflow 的 runs-on: ubuntu-26.04
# 硬钉 resolute，runner 换版本时这里会立刻失败，避免在别的发行版上装出一半依赖。
VERSION_CODENAME="$(. /etc/os-release && echo "${VERSION_CODENAME:-}")"
[ "$VERSION_CODENAME" = "resolute" ] || {
	echo "[ERROR] 本脚本只支持 Ubuntu 26.04 (resolute)，当前为 ${PRETTY_NAME:-$VERSION_CODENAME}。" >&2
	echo "        工作流固定 runs-on: ubuntu-26.04，改 runner 必须同步改这里。" >&2
	exit 1
}

echo "[INFO] Updating apt source lists..."
apt-get "${APT_OPTS[@]}" update || {
	echo "[WARN] apt update 失败，5 秒后重试一次..."
	sleep 5
	apt-get "${APT_OPTS[@]}" update
}

echo "[INFO] Installing dependencies..."

# 构建 OpenWrt/ImmortalWrt 所需的基础依赖。
# gcc-multilib / libc6-dev-i386：部分 host 工具（如 grub、部分 x86 代码）需要 32 位支持。
apt-get "${APT_OPTS[@]}" install \
	7zip ack antlr3 asciidoc autoconf automake autopoint binutils bison \
	build-essential bzip2 ccache clang cmake cpio curl device-tree-compiler \
	dos2unix ecj fakeroot fastjar flex gawk gcc-multilib g++-multilib \
	genisoimage gettext gperf git haveged help2man intltool jq \
	lib32gcc-s1 libc6-dev-i386 libelf-dev libfuse-dev libglib2.0-dev \
	libgmp3-dev libgnutls28-dev libltdl-dev libmpc-dev libmpfr-dev \
	libncurses-dev libpython3-dev libreadline-dev libssl-dev libtool \
	libyaml-dev lld llvm lrzsz msmtp nano ninja-build patch \
	pkgconf python3 python3-pip python3-cryptography python3-docutils \
	python3-ply python3-pyelftools python3-requests python3-setuptools \
	qemu-utils quilt re2c rsync scons sharutils squashfs-tools subversion \
	swig texinfo unzip vim wget xmlto xxd xz-utils zlib1g-dev zstd

echo "[INFO] Host compiler:"
echo "  gcc : $(gcc -dumpversion) ($(gcc -dumpmachine))"
echo "  g++ : $(g++ -dumpversion)"

# ---------------------------------------------------------------------------
# 预编 host 工具（可选，失败不影响构建）
#
# ZWRT 基于 ImmortalWrt openwrt-25.12，从 tools/ 自行编译 padjffs2 与 po2lmo；
# 这里提前编好丢进 /usr/bin，构建时会被直接复用。
# ---------------------------------------------------------------------------
TMP_DIR="$(mktemp -d)"
trap 'cd / ; rm -rf "$TMP_DIR"' EXIT
pushd "$TMP_DIR" >/dev/null

echo "[INFO] Building padjffs2 (optional)..."
if curl -fsSLO "https://raw.githubusercontent.com/openwrt/openwrt/openwrt-25.12/tools/padjffs2/src/padjffs2.c" &&
	gcc -Wall -Werror -o padjffs2 padjffs2.c; then
	strip padjffs2
	rm -f /usr/bin/padjffs2
	install -m 0755 padjffs2 /usr/bin/padjffs2
	echo "  padjffs2 -> /usr/bin/padjffs2"
else
	echo "[WARN] padjffs2 预编失败，构建时会由 tools/padjffs2 自行编译。"
fi

echo "[INFO] Building po2lmo (optional)..."
if git clone --filter=blob:none --no-checkout --depth=1 -b openwrt-25.12 \
	https://github.com/openwrt/luci.git po2lmo-src &&
	cd po2lmo-src &&
	git sparse-checkout init --cone &&
	git sparse-checkout set modules/luci-base/src &&
	git checkout &&
	cd modules/luci-base/src &&
	make po2lmo; then
	strip po2lmo
	rm -f /usr/bin/po2lmo
	install -m 0755 po2lmo /usr/bin/po2lmo
	echo "  po2lmo -> /usr/bin/po2lmo"
else
	echo "[WARN] po2lmo 预编失败，构建时会由 feeds 里的 luci-base 自行编译。"
fi

popd >/dev/null
cd /
rm -rf "$TMP_DIR"

echo "[INFO] Cleaning apt caches..."
apt-get "${APT_OPTS[@]}" autoremove --purge
apt-get -y -qq clean

echo "[INFO] Disk after install:"
df -hT / /mnt 2>/dev/null || df -hT /

echo "[SUCCESS] All dependencies have been installed."
