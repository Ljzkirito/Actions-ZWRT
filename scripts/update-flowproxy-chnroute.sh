#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-only
#
# 编译前刷新 luci-app-flowproxy 内置的国内 IPv4 直连列表（chnroute.txt）。
#
# 上游源码树里的初始文件：
#   package/fxfall/luci-app-flowproxy/root/usr/share/flowproxy/chnroute.txt
# 运行时会安装到设备 /usr/share/flowproxy/chnroute.txt，并作为 nftables 集合
# chnroute_dst_ip_v4 的初始数据；这里在编译阶段直接替换源码树里的副本，
# 使新刷入的固件自带最新的国内 IPv4 列表。IPv6 列表（chnroute6.txt）由设备
# 运行时按需下载，不在编译时处理。
#
# 源与 FlowProxy 运行时 update_service_ips.sh 的默认源一致
# （mayaxcn/china-ip-list）：
#   默认 GitHub Raw（CI runner 在境外，直连最快），失败时回退 jsDelivr CDN
#   与 jsDelivr 备用域名。
# 下载或校验失败时保留仓库自带版本，只告警不中断构建。
#
# 用法：
#   bash scripts/update-flowproxy-chnroute.sh [ZWRT源码树根目录]
# 未传根目录时使用当前目录（workflow 里先 cd "$SRC_DIR"）。
# 可用环境变量 FLOWPROXY_CHN4_URL 覆盖首个下载地址。

set -u

SRC_ROOT="${1:-$(pwd)}"
TARGET_DIR="$SRC_ROOT/package/fxfall/luci-app-flowproxy/root/usr/share/flowproxy"
TARGET="$TARGET_DIR/chnroute.txt"

if [ ! -d "$TARGET_DIR" ]; then
	echo "::warning title=FlowProxy chnroute::未找到 $TARGET_DIR，跳过国内 IPv4 列表更新"
	exit 0
fi

WORK_DIR="$(mktemp -d)" || {
	echo "::warning title=FlowProxy chnroute::mktemp 失败，跳过国内 IPv4 列表更新"
	exit 0
}
trap 'rm -rf "$WORK_DIR"' EXIT

# 与 FlowProxy 的 ipv4_addr 集合清洗规则保持一致：只保留合法 IPv4 / CIDR，
# 去掉 CR、首尾空白、空行和注释；有效条目数下限对齐 update_service_ips.sh 的
# chnroute_dst_ip_v4 min_entries=500。
V4_AWK='
function valid_ipv4_cidr(s,   n, p, i, o, m) {
	n = split(s, p, "/")
	if (n < 1 || n > 2 || p[1] == "") return 0
	if (n == 2) {
		if (p[2] !~ /^[0-9]+$/ || p[2] + 0 > 32) return 0
	}
	m = split(p[1], o, ".")
	if (m != 4) return 0
	for (i = 1; i <= 4; i++) {
		if (o[i] !~ /^[0-9]+$/ || o[i] + 0 > 255) return 0
		if (length(o[i]) > 1 && substr(o[i], 1, 1) == "0") return 0
	}
	return 1
}
{
	sub(/\r$/, "")
	gsub(/^[[:space:]]+|[[:space:]]+$/, "")
	if ($0 == "" || $0 ~ /^#/) next
	if (!valid_ipv4_cidr($0)) next
	print
}'
V4_MIN=500

V4_URLS=(
	"${FLOWPROXY_CHN4_URL:-https://raw.githubusercontent.com/mayaxcn/china-ip-list/master/chnroute.txt}"
	"https://testingcf.jsdelivr.net/gh/mayaxcn/china-ip-list@master/chnroute.txt"
	"https://cdn.jsdelivr.net/gh/mayaxcn/china-ip-list@master/chnroute.txt"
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
			echo "[flowproxy-chnroute] $label: 下载失败 $url"
			continue
		fi

		# 防止 CDN/代理返回 HTML 错误页被当成表内容
		if LC_ALL=C grep -qiE '<!doctype[[:space:]]+html|<html' "$raw"; then
			echo "[flowproxy-chnroute] $label: 返回 HTML 错误页 $url"
			continue
		fi

		awk "$awk_prog" "$raw" > "$clean" || continue
		new_cnt="$(wc -l < "$clean" | tr -d ' ')"
		if [ "${new_cnt:-0}" -lt "$min_lines" ]; then
			echo "[flowproxy-chnroute] $label: 有效行数不足（${new_cnt:-0} < ${min_lines}）$url"
			continue
		fi

		if cp -f "$clean" "${target}.tmp.$$" && mv -f "${target}.tmp.$$" "$target"; then
			echo "[flowproxy-chnroute] $label: 已更新 $old_cnt -> $new_cnt 条（$url）"
			return 0
		fi
		rm -f "${target}.tmp.$$"
	done

	echo "::warning title=FlowProxy chnroute::$label 更新失败，保留原有列表"
	return 1
}

update_table "chnroute.txt" "$TARGET" "$V4_AWK" "$V4_MIN" "${V4_URLS[@]}" || true
