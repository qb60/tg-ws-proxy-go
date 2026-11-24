include $(TOPDIR)/rules.mk

LUCI_TITLE:=LuCI support for Telegram WS Proxy (Go)
LUCI_DEPENDS:=+luci-base +tg-ws-proxy-go
LUCI_PKGARCH:=all
LUCI_MINIFY_JS:=0
PKG_VERSION:=$(TG_PACKAGE_VERSION)
PKG_RELEASE:=1
PKG_LICENSE:=MIT

include $(TOPDIR)/feeds/luci/luci.mk

# call BuildPackage via luci.mk so the SDK discovers this recipe.
