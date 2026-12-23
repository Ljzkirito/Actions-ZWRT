#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-only
#
# 编译前刷新 luci-app-prism 内置的区域 IPv4 路由表与 IPv6 前缀表。
#
# 上游源码树里的初始文件：
#   package/fxfall/luci-app-prism/root/etc/prism/cn_ipv4.txt
#   package/fxfall/luci-app-prism/root/etc/prism/cn_ipv6.txt
# 运行时会安装到设备 /etc/prism/ 下；这里在编译阶段直接替换源码树里的
# 初始副本，使新刷入的固件自带最新的区域直连地址表。
#
# 源与 Prism 运行时 update-chnroute 的默认源一致（mayaxcn/china-ip-list）：
#   默认 GitHub Raw（CI runner 在境外，直连最快），失败时回退 jsDelivr CDN
#   与 jsDelivr 备用域名。
# 任一文件下载或校验失败时保留仓库自带版本，只告警不中断构建。
#
# 用法：
#   bash scripts/update-prism-cidr.sh [ZWRT源码树根目录]
# 未传根目录时使用当前目录（workflow 里先 cd "$SRC_DIR"）。
# 可用环境变量 PRISM_CHN4_URL / PRISM_CHN6_URL 覆盖首个下载地址。

set -u

SRC_ROOT="${1:-$(pwd)}"
TARGET_DIR="$SRC_ROOT/package/fxfall/luci-app-prism/root/etc/prism"
V4_TARGET="$TARGET_DIR/cn_ipv4.txt"
V6_TARGET="$TARGET_DIR/cn_ipv6.txt"

if [ ! -d "$TARGET_DIR" ]; then
	echo "::warning title=Prism CIDR::未找到 $TARGET_DIR，跳过区域地址表更新"
	exit 0
fi

WORK_DIR="$(mktemp -d)" || {
	echo "::warning title=Prism CIDR::mktemp 失败，跳过区域地址表更新"
	exit 0
}
trap 'rm -rf "$WORK_DIR"' EXIT

# 与 prism-ctl update_chnroute 的过滤/数量校验保持一致
V4_AWK='/^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+(\/[0-9]+)?[[:space:]]*$/ { gsub(/[[:space:]]+/, ""); print }'
V6_AWK='/^[0-9A-Fa-f:]+\/[0-9]+[[:space:]]*$/ { gsub(/[[:space:]]+/, ""); print }'
V4_MIN=200
V6_MIN=20

V4_URLS=(
	"${PRISM_CHN4_URL:-https://raw.githubusercontent.com/mayaxcn/china-ip-list/master/chnroute.txt}"
	"https://testingcf.jsdelivr.net/gh/mayaxcn/china-ip-list@master/chnroute.txt"
	"https://cdn.jsdelivr.net/gh/mayaxcn/china-ip-list@master/chnroute.txt"
)
V6_URLS=(
	"${PRISM_CHN6_URL:-https://raw.githubusercontent.com/mayaxcn/china-ip-list/master/chnroute_v6.txt}"
	"https://testingcf.jsdelivr.net/gh/mayaxcn/china-ip-list@master/chnroute_v6.txt"
	"https://cdn.jsdelivr.net/gh/mayaxcn/china-ip-list@master/chnroute_v6.txt"
)

update_table() {
	local label="$1" target="$2" awk_prog="$3" min_lines="$4"
	shift 4
	local raw="$WORK_DIR/$label.raw"
	local clean="$WORK_DIR/$label.clean"
	local url old_cnt=0 new_cnt=0

	[ -s "$target" ] && old_cnt="$(wc -l < "$target" | tr -d ' ')"

	for url in "$@"; do
		[ -n "$url" ] || continue
		rm -f "$raw" "$clean"

		if ! curl -fsSL --connect-timeout 15 --max-time 120 \
		     --retry 2 --retry-delay 2 "$url" -o "$raw" 2>/dev/null; then
			echo "[prism-cidr] $label: 下载失败 $url"
			continue
		fi

		# 防止 CDN/代理返回 HTML 错误页被当成表内容
		if LC_ALL=C grep -qiE '<!doctype[[:space:]]+html|<html' "$raw"; then
			echo "[prism-cidr] $label: 返回 HTML 错误页 $url"
			continue
		fi

		awk "$awk_prog" "$raw" > "$clean" || continue
		new_cnt="$(wc -l < "$clean" | tr -d ' ')"
		if [ "${new_cnt:-0}" -lt "$min_lines" ]; then
			echo "[prism-cidr] $label: 有效行数不足（${new_cnt:-0} < ${min_lines}）$url"
			continue
		fi

		if cp -f "$clean" "${target}.tmp.$$" && mv -f "${target}.tmp.$$" "$target"; then
			echo "[prism-cidr] $label: 已更新 $old_cnt -> $new_cnt 条（$url）"
			return 0
		fi
		rm -f "${target}.tmp.$$"
	done

	echo "::warning title=Prism CIDR::$label 更新失败，保留原有地址表"
	return 1
}

update_table "cn_ipv4.txt" "$V4_TARGET" "$V4_AWK" "$V4_MIN" "${V4_URLS[@]}" || true
update_table "cn_ipv6.txt" "$V6_TARGET" "$V6_AWK" "$V6_MIN" "${V6_URLS[@]}" || true
