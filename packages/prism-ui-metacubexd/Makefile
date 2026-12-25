# SPDX-License-Identifier: GPL-2.0-only
#
# 预编译的外部控制面板 UI（MetaCubeX/metacubexd）
# Prism 运行时外部控制面板默认来自 MetaCubeX/metacubexd 的 compressed-dist.tgz，
# 原本在首次使用时下载到存储目录 /etc/prism/ui（/var/run/prism/ui 为其软链）。
# 此包在编译阶段直接把面板静态文件装入 /etc/prism/ui，固件刷入后即可离线使用。
#
# 与 prism-ctl extract_ui_archive + strip_ui_fonts 保持一致：预先删除字体文件，
# 节省固件空间；Mihomo 的 external-ui: ui 会直接加载本地 index.html。

include $(TOPDIR)/rules.mk

PKG_NAME:=prism-ui-metacubexd
PKG_VERSION:=1.281.1
PKG_RELEASE:=1
PKG_LICENSE:=MIT

PKG_SOURCE:=compressed-dist.tgz
PKG_SOURCE_URL:=https://github.com/MetaCubeX/metacubexd/releases/download/v$(PKG_VERSION)
PKG_HASH:=fc9da9bdeebfad817584379cb955d38188417a961e3ba2f0a345de1cdf9b0b1e

PKG_BUILD_DIR:=$(BUILD_DIR)/$(PKG_NAME)-$(PKG_VERSION)
# 解压到独立子目录：OpenWrt 的 .pkgdir 位于 PKG_BUILD_DIR 内部，
# 不能直接从 PKG_BUILD_DIR/. 递归复制，否则 cp 会把 .pkgdir 复制进自身。
PKG_UI_DIR:=$(PKG_BUILD_DIR)/ui

include $(INCLUDE_DIR)/package.mk

define Package/prism-ui-metacubexd
  SECTION:=net
  CATEGORY:=Network
  SUBMENU:=Web Servers/Proxies
  TITLE:=Prebuilt MetaCubeXD control panel UI for Prism
  DEPENDS:=+luci-app-prism
endef

define Package/prism-ui-metacubexd/description
  Prebuilt MetaCubeXD web control panel UI from MetaCubeX/metacubexd
  (v1.281.1, compressed-dist.tgz). Installed to /etc/prism/ui so Prism's
  Mihomo core serves the Clash API dashboard locally without downloading it
  at runtime; SPA font files are stripped at build time just like Prism's
  runtime UI installer.
endef

define Build/Prepare
	mkdir -p $(PKG_UI_DIR)
	tar -xzf $(DL_DIR)/$(PKG_SOURCE) -C $(PKG_UI_DIR)
	find $(PKG_UI_DIR) -type f \( \
		-name '*.woff2' -o -name '*.WOFF2' \
		-o -name '*.woff' -o -name '*.WOFF' \
		-o -name '*.ttf' -o -name '*.TTF' \
		-o -name '*.otf' -o -name '*.OTF' \
	\) -delete
	[ -f $(PKG_UI_DIR)/index.html ] || { \
		echo "ERROR: MetaCubeXD archive missing index.html"; exit 1; \
	}
endef

define Build/Compile
endef

define Package/prism-ui-metacubexd/install
	$(INSTALL_DIR) $(1)/etc/prism/ui
	$(CP) $(PKG_UI_DIR)/. $(1)/etc/prism/ui/
endef

$(eval $(call BuildPackage,prism-ui-metacubexd))
