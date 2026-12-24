# SPDX-License-Identifier: GPL-2.0-only
#
# 预编译的 sing-box 定制核心（v62p7w24s9-pixel/sing-box-zte）
# 带 ZTE ZX279133/ZX279132 BTTL SEC 硬件卸载等定制补丁，安装到标准路径
# /usr/bin/sing-box-zxsec，并建立软链 /etc/prism/core/sing-box ->
# /usr/bin/sing-box-zxsec，luci-app-prism 默认即会优先加载该路径
# （ZWRT 的 zx279133 subtarget 同时覆盖 ZX279133 与 ZX279132）。

include $(TOPDIR)/rules.mk

PKG_NAME:=prism-core-singbox
# 上游发布标签为 v<PKG_VERSION>-zxsec.<PKG_RELEASE>；包版本为 <PKG_VERSION>-r<PKG_RELEASE>
PKG_VERSION:=1.14.8
PKG_RELEASE:=2
PKG_LICENSE:=GPL-3.0-or-later

PKG_SOURCE:=sing-box-linux-arm64-$(PKG_VERSION)-zxsec.$(PKG_RELEASE).gz
PKG_SOURCE_URL:=https://github.com/v62p7w24s9-pixel/sing-box-zte/releases/download/v$(PKG_VERSION)-zxsec.$(PKG_RELEASE)
PKG_HASH:=158bba887469a95347dc6589e763a6e1224cf509a0d0204292cfbf5a91f91503

PKG_BUILD_DIR:=$(BUILD_DIR)/$(PKG_NAME)-$(PKG_VERSION)-zxsec.$(PKG_RELEASE)

include $(INCLUDE_DIR)/package.mk

define Package/prism-core-singbox
  SECTION:=net
  CATEGORY:=Network
  SUBMENU:=Web Servers/Proxies
  TITLE:=Prebuilt ZTE ZX279133/ZX279132 BTTL SEC accelerated sing-box core for Prism
  DEPENDS:=@TARGET_zte_zx279133
endef

define Package/prism-core-singbox/description
  Prebuilt arm64 sing-box core from v62p7w24s9-pixel/sing-box-zte
  (v1.14.8-zxsec.2, static, with_quic, with_utls, with_clash_api,
  with_zxsec_slim; uncompressed ELF inside .gz for file-backed demand
  paging) with ZTE ZX279133/ZX279132 BTTL SEC hardware offload for
  crypto/tls, uTLS, Reality, TLS 1.3 KeyUpdate, VLESS Vision direct
  release, VMess and Shadowsocks/SS-2022, plus AES-GCM priority on
  non-FEAT_AES Cortex-A53, adaptive GOGC/GOMEMLIMIT low-memory tuning,
  native system TUN stack and Clash API /zxsec telemetry. Installed to
  /usr/bin/sing-box-zxsec with /etc/prism/core/sing-box symlinked to it so
  luci-app-prism uses it directly instead of downloading a core at runtime.
endef

define Build/Prepare
	mkdir -p $(PKG_BUILD_DIR)
	gzip -dc $(DL_DIR)/$(PKG_SOURCE) > $(PKG_BUILD_DIR)/sing-box
	chmod 0755 $(PKG_BUILD_DIR)/sing-box
endef

define Build/Compile
endef

define Package/prism-core-singbox/install
	$(INSTALL_DIR) $(1)/usr/bin
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/sing-box $(1)/usr/bin/sing-box-zxsec
	$(INSTALL_DIR) $(1)/etc/prism/core
	$(LN) /usr/bin/sing-box-zxsec $(1)/etc/prism/core/sing-box
endef

$(eval $(call BuildPackage,prism-core-singbox))
