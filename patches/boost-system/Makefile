#
# Compatibility meta package: boost-system
#
# Boost.System became header-only in Boost 1.69 and upstream dropped the
# standalone boost-system package in 1.90. Some out-of-tree feeds
# (trojan, trojan-plus, rblibtorrent) still depend on it, which breaks
# apk based installs. Provide an empty stub so those dependencies resolve.
#
include $(TOPDIR)/rules.mk

PKG_NAME:=boost-system
PKG_VERSION:=1.90.0
PKG_RELEASE:=1
PKG_LICENSE:=BSL-1.0
PKG_MAINTAINER:=OpenWrt

include $(INCLUDE_DIR)/package.mk

define Package/boost-system
  SECTION:=libs
  CATEGORY:=Libraries
  TITLE:=Boost.System compatibility stub
  DEPENDS:=+boost
  PKGARCH:=all
endef

define Package/boost-system/description
 Compatibility meta package. Boost.System is header-only since 1.69 and is
 shipped inside the boost package, so this stub only pulls it in.
endef

define Build/Compile
endef

define Package/boost-system/install
	$(INSTALL_DIR) $(1)/usr/share/doc/boost-system
	$(INSTALL_DATA) ./files/README $(1)/usr/share/doc/boost-system/README
endef

$(eval $(call BuildPackage,boost-system))
