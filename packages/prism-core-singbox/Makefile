# SPDX-License-Identifier: GPL-2.0-only
#
# 预编译的 sing-box 定制核心（v62p7w24s9-pixel/sing-box-zte）
# 带 ZTE ZX279133 BTTL SEC 硬件加速等定制补丁，直接装到
# /etc/prism/core/sing-box，luci-app-prism 默认即会优先加载该路径。

include $(TOPDIR)/rules.mk

PKG_NAME:=prism-core-singbox
PKG_VERSION:=1.14.8-zxsec.2
PKG_RELEASE:=1
PKG_LICENSE:=GPL-3.0-or-later

PKG_SOURCE:=sing-box-linux-arm64-$(PKG_VERSION).gz
PKG_SOURCE_URL:=https://github.com/v62p7w24s9-pixel/sing-box-zte/releases/download/v$(PKG_VERSION)
PKG_HASH:=158bba887469a95347dc6589e763a6e1224cf509a0d0204292cfbf5a91f91503

PKG_BUILD_DIR:=$(BUILD_DIR)/$(PKG_NAME)-$(PKG_VERSION)

include $(INCLUDE_DIR)/package.mk

define Package/prism-core-singbox
  SECTION:=net
  CATEGORY:=Network
  SUBMENU:=Web Servers/Proxies
  TITLE:=Prebuilt ZTE BTTL SEC accelerated sing-box core for Prism
  DEPENDS:=@TARGET_zte_zx279133
endef

define Package/prism-core-singbox/description
  Prebuilt arm64 sing-box core from v62p7w24s9-pixel/sing-box-zte with ZTE
  ZX279133 BTTL SEC hardware crypto acceleration and Prism-specific
  adaptations. Installed to /etc/prism/core/sing-box so luci-app-prism uses
  it directly instead of downloading a core at runtime.
endef

define Build/Prepare
	mkdir -p $(PKG_BUILD_DIR)
	gzip -dc $(DL_DIR)/$(PKG_SOURCE) > $(PKG_BUILD_DIR)/sing-box
	chmod 0755 $(PKG_BUILD_DIR)/sing-box
endef

define Build/Compile
endef

define Package/prism-core-singbox/install
	$(INSTALL_DIR) $(1)/etc/prism/core
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/sing-box $(1)/etc/prism/core/sing-box
endef

$(eval $(call BuildPackage,prism-core-singbox))
