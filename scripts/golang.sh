#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-only
#
# 把 actions/setup-go 装好的宿主 Go 指定为 golang 包的「外部 bootstrap 根」，
# 跳过 1.4 → 1.17.13 → 1.20.14 → 1.22.x → 1.24.x 的五级自举，
# 一次干净构建能省 60~100 分钟。
#
# 用法：
#   bash scripts/golang.sh <输出文件> [GOROOT]
#   bash scripts/golang.sh /runner/_temp/toolchain.config /opt/hostedtoolcache/go/1.24.13/x64
#
# 输出文件只含两行，由 workflow 的 Prepare .config 追加到 .config 末尾：
#   # CONFIG_GOLANG_BUILD_BOOTSTRAP is not set
#   CONFIG_GOLANG_EXTERNAL_BOOTSTRAP_ROOT="<GOROOT>"
#
# 为什么两行都要写：feeds 里 lang/golang/golang-version.mk 是
#   ifeq ($(CONFIG_GOLANG_BUILD_BOOTSTRAP),y)
#     BOOTSTRAP_DIR:=$(HOST_GO_PREFIX)/lib/go-<GO_BOOTSTRAP_VERSION>
#   else
#     BOOTSTRAP_DIR:=$(CONFIG_GOLANG_EXTERNAL_BOOTSTRAP_ROOT)
#   endif
# 只写 EXTERNAL_ROOT 而不关 BUILD_BOOTSTRAP → 仍然走五级自举链（只省掉 1.4 第一步）；
# 只关 BUILD_BOOTSTRAP 而不写 root → BOOTSTRAP_DIR 为空，golang1.27 编不过。
# 两行齐了，golang-bootstrap 变成空包（host-compile 是空目标），
# golang1.27 直接拿宿主 Go 当 GOROOT_BOOTSTRAP 编一遍就完事。

set -euo pipefail

OUT="${1:-}"
GOROOT_DIR="${2:-${GOLANG_BOOTSTRAP_ROOT:-}}"

[ -n "$OUT" ] || { echo "用法: $0 <输出文件> [GOROOT]" >&2; exit 1; }

if [ -z "$GOROOT_DIR" ]; then
	GOROOT_DIR="$(go env GOROOT 2>/dev/null || true)"
fi
[ -n "$GOROOT_DIR" ] || {
	echo "[ERROR] 拿不到 GOROOT：传第二个参数，或先让 go 在 PATH 里。" >&2
	exit 1
}
[ -x "$GOROOT_DIR/bin/go" ] || {
	echo "[ERROR] $GOROOT_DIR/bin/go 不可执行，不是可用的 Go 树。" >&2
	exit 1
}

echo "[INFO] host go: $("$GOROOT_DIR/bin/go" version)"

mkdir -p "$(dirname "$OUT")"
cat > "$OUT" <<EOF
# 宿主 Go 作为 golang 包的外部 bootstrap 根（跳过五级自举）
# CONFIG_GOLANG_BUILD_BOOTSTRAP is not set
CONFIG_GOLANG_EXTERNAL_BOOTSTRAP_ROOT="$GOROOT_DIR"
EOF

echo "[INFO] wrote $OUT:"
cat "$OUT"
