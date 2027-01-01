#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-only
#
# 编译前刷新插件内置的国内 IPv4 直连地址表（来源：mayaxcn/china-ip-list）：
#   1. luci-app-prism    -> package/fxfall/luci-app-prism/root/etc/prism/cn_ipv4.txt
#      运行时会安装到设备 /etc/prism/cn_ipv4.txt（编译前替换初始副本）
#   2. luci-app-flowproxy -> package/fxfall/luci-app-flowproxy/root/usr/share/flowproxy/chnroute.txt
#      运行时会安装到设备 /usr/share/flowproxy/chnroute.txt（chnroute_dst_ip_v4 初始列表）
#
# IPv6 列表（cn_ipv6.txt / chnroute6.txt）保持上游源码树自带版本或由设备运行时
# 按需更新，不在编译时处理。
#
# 下载优先级：GitHub Raw（CI runner 在境外，直连最快），失败时回退 jsDelivr CDN
# 与 jsDelivr 备用域名。下载或校验失败时保留仓库自带版本，只告警不中断构建。
#
# 用法：
#   bash scripts/update-cn-cidr.sh [ZWRT源码树根目录]
# 未传根目录时使用当前目录（workflow 里先 cd "$SRC_DIR"）。
# 可用环境变量 CN_CHN4_URL 覆盖首个下载地址。

set -u

SRC_ROOT="${1:-$(pwd)}"
WORK_DIR="$(mktemp -d)" || {
	echo "::warning title=CN CIDR::mktemp 失败，跳过国内 IPv4 地址表更新"
	exit 0
}
trap 'rm -rf "$WORK_DIR"' EXIT

# 统一按合法 IPv4 / CIDR 过滤，顺便去掉 CR、首尾空白、空行和注释。
# 与 FlowProxy ipv4_addr 集合清洗规则一致；Prism cn_ipv4.txt 同样使用该格式。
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

# 兼容旧的单插件覆盖变量，优先使用通用的 CN_CHN4_URL
OVERRIDE_URL="${CN_CHN4_URL:-${PRISM_CHN4_URL:-${FLOWPROXY_CHN4_URL:-}}}"
V4_URLS=(
	"$OVERRIDE_URL"
	"https://raw.githubusercontent.com/mayaxcn/china-ip-list/master/chnroute.txt"
	"https://testingcf.jsdelivr.net/gh/mayaxcn/china-ip-list@master/chnroute.txt"
	"https://cdn.jsdelivr.net/gh/mayaxcn/china-ip-list@master/chnroute.txt"
)

# 下载一次，清洗后供所有目标复用
download_clean() {
	local raw="$WORK_DIR/cn_ipv4.raw"
	local clean="$WORK_DIR/cn_ipv4.clean"
	local url cnt

	for url in "${V4_URLS[@]}"; do
		[ -n "$url" ] || continue
		rm -f "$raw" "$clean"

		if ! curl -fsSL --connect-timeout 15 --max-time 120 \
		     --retry 2 --retry-delay 2 "$url" -o "$raw" 2>/dev/null; then
			echo "[cn-cidr] 下载失败 $url"
			continue
		fi

		# 防止 CDN/代理返回 HTML 错误页被当成表内容
		if LC_ALL=C grep -qiE '<!doctype[[:space:]]+html|<html' "$raw"; then
			echo "[cn-cidr] 返回 HTML 错误页 $url"
			continue
		fi

		awk "$V4_AWK" "$raw" > "$clean" || continue
		cnt="$(wc -l < "$clean" | tr -d ' ')"
		if [ "${cnt:-0}" -lt 200 ]; then
			echo "[cn-cidr] 有效行数不足（${cnt:-0} < 200）$url"
			continue
		fi

		echo "[cn-cidr] 下载并校验通过：$cnt 条（$url）"
		return 0
	done

	echo "::warning title=CN CIDR::国内 IPv4 列表更新失败，保留所有原有文件"
	return 1
}

# $1=显示名 $2=目标文件 $3=最少有效条数
update_target() {
	local label="$1" target="$2" min_lines="$3"
	local clean="$WORK_DIR/cn_ipv4.clean"
	local dir old_cnt=0 new_cnt

	dir="$(dirname "$target")"
	if [ ! -d "$dir" ]; then
		echo "::warning title=CN CIDR::未找到 $dir，跳过 $label 更新"
		return 0
	fi

	[ -s "$target" ] && old_cnt="$(wc -l < "$target" | tr -d ' ')"
	new_cnt="$(wc -l < "$clean" | tr -d ' ')"
	if [ "${new_cnt:-0}" -lt "$min_lines" ]; then
		echo "::warning title=CN CIDR::$label 有效行数不足（${new_cnt:-0} < ${min_lines}），保留原有文件"
		return 1
	fi

	if cp -f "$clean" "${target}.tmp.$$" && mv -f "${target}.tmp.$$" "$target"; then
		echo "[cn-cidr] $label: 已更新 $old_cnt -> $new_cnt 条"
		return 0
	fi
	rm -f "${target}.tmp.$$"
	echo "::warning title=CN CIDR::$label 写入失败，保留原有文件"
	return 1
}

if download_clean; then
	update_target "Prism cn_ipv4.txt" \
		"$SRC_ROOT/package/fxfall/luci-app-prism/root/etc/prism/cn_ipv4.txt" 200 || true
	update_target "FlowProxy chnroute.txt" \
		"$SRC_ROOT/package/fxfall/luci-app-flowproxy/root/usr/share/flowproxy/chnroute.txt" 500 || true
fi
