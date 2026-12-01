include $(TOPDIR)/rules.mk

PKG_NAME:=tg-ws-proxy-go
PKG_VERSION:=$(TG_PACKAGE_VERSION)
PKG_RELEASE:=1
PKG_LICENSE:=MIT
PKG_LICENSE_FILES:=LICENSE

include $(INCLUDE_DIR)/package.mk

define Package/tg-ws-proxy-go
  SECTION:=net
  CATEGORY:=Network
  TITLE:=Telegram WS Proxy (Go)
  DEPENDS:=+ca-bundle
endef

define Package/tg-ws-proxy-go/conffiles
/etc/config/tg-ws-proxy-go
endef

# The workflow cross-compiles the Go binary from this checkout before packaging.
define Build/Prepare
	$(INSTALL_DIR) $(PKG_BUILD_DIR)
	$(INSTALL_BIN) ./files/tg-ws-proxy-go $(PKG_BUILD_DIR)/
	$(INSTALL_DATA) ./LICENSE $(PKG_BUILD_DIR)/
endef

define Build/Compile
endef

define Package/tg-ws-proxy-go/install
	$(INSTALL_DIR) $(1)/usr/bin $(1)/etc/init.d $(1)/etc/config
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/tg-ws-proxy-go $(1)/usr/bin/
	$(INSTALL_BIN) ./files/service.init $(1)/etc/init.d/tg-ws-proxy-go
	$(INSTALL_DATA) ./files/service.config $(1)/etc/config/tg-ws-proxy-go
	chmod 0600 $(1)/etc/config/tg-ws-proxy-go
	$(INSTALL_DIR) $(1)/usr/share/licenses/tg-ws-proxy-go
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/LICENSE $(1)/usr/share/licenses/tg-ws-proxy-go/
endef

$(eval $(call BuildPackage,tg-ws-proxy-go))
