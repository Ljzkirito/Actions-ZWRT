# SPDX-License-Identifier: GPL-2.0-only
#
# 预编译的 Mihomo 定制核心（v62p7w24s9-pixel/mihomo-zte）
# 带 ZTE ZX279133/ZX279132 BTTL SEC 全算法硬件卸载等定制补丁，安装到标准路径
# /usr/bin/mihomo-zxsec，并建立软链 /etc/prism/core/mihomo ->
# /usr/bin/mihomo-zxsec，luci-app-prism 默认即会优先加载该路径
# （ZWRT 的 zx279133 subtarget 同时覆盖 ZX279133 与 ZX279132）。
# 上游资产是 UPX 压缩过的 ELF；编译阶段用宿主 upx -d 脱壳后再安装，避免
# 运行时自解压占用内存，并支持 file-backed demand paging。

include $(TOPDIR)/rules.mk

PKG_NAME:=prism-core-mihomo
# 上游发布标签为 v<PKG_VERSION>-zxsec.<PKG_RELEASE>；包版本为 <PKG_VERSION>-r<PKG_RELEASE>
PKG_VERSION:=1.19.34
PKG_RELEASE:=5
PKG_LICENSE:=GPL-3.0-only

PKG_SOURCE:=mihomo-linux-arm64-v$(PKG_VERSION)-zxsec.$(PKG_RELEASE).gz
PKG_SOURCE_URL:=https://github.com/v62p7w24s9-pixel/mihomo-zte/releases/download/v$(PKG_VERSION)-zxsec.$(PKG_RELEASE)
PKG_HASH:=7ec63a1d8c813b3fea314e4a2080713f8868135aefe3d3be314cb9f0031c907c

PKG_BUILD_DIR:=$(BUILD_DIR)/$(PKG_NAME)-$(PKG_VERSION)-zxsec.$(PKG_RELEASE)

include $(INCLUDE_DIR)/package.mk

define Package/prism-core-mihomo
  SECTION:=net
  CATEGORY:=Network
  SUBMENU:=Web Servers/Proxies
  TITLE:=Prebuilt ZTE ZX279133/ZX279132 BTTL SEC accelerated Mihomo core for Prism
  DEPENDS:=@TARGET_zte_zx279133
endef

define Package/prism-core-mihomo/description
  Prebuilt arm64 Mihomo core from v62p7w24s9-pixel/mihomo-zte
  (v1.19.34-zxsec.5, static, with_gvisor) with ZTE ZX279133/ZX279132 BTTL
  SEC full-algorithm hardware offload (AES-128/192/256-GCM, AES-128-CCM,
  AES-CTR, AES-CBC, HMAC-SHA256), TLS 1.3 KeyUpdate re-upgrade, VLESS
  Vision direct release, AES cipher priority on non-FEAT_AES ARM64 and
  /zxsec telemetry API. The upstream UPX packer is removed at build time
  (upx -d) to avoid runtime self-extraction memory overhead. Installed to
  /usr/bin/mihomo-zxsec with /etc/prism/core/mihomo symlinked to it so
  luci-app-prism uses it directly instead of downloading a core at runtime.
endef

define Build/Prepare
	mkdir -p $(PKG_BUILD_DIR)
	gzip -dc $(DL_DIR)/$(PKG_SOURCE) > $(PKG_BUILD_DIR)/mihomo
	command -v upx >/dev/null 2>&1 || { \
		echo "ERROR: host upx not found (needed to unpack UPX-packed mihomo-zte)"; \
		exit 1; \
	}
	upx -d -q $(PKG_BUILD_DIR)/mihomo
	chmod 0755 $(PKG_BUILD_DIR)/mihomo
endef

define Build/Compile
endef

define Package/prism-core-mihomo/install
	$(INSTALL_DIR) $(1)/usr/bin
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/mihomo $(1)/usr/bin/mihomo-zxsec
	$(INSTALL_DIR) $(1)/etc/prism/core
	$(LN) /usr/bin/mihomo-zxsec $(1)/etc/prism/core/mihomo
endef

$(eval $(call BuildPackage,prism-core-mihomo))
