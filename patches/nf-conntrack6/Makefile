#
# Compatibility stub for the legacy kmod-nf-conntrack6 dependency.
#
# Since Linux 5.0 the IPv6 connection tracking code is built into
# nf_conntrack itself, so the separate kmod-nf-conntrack6 package was
# dropped from OpenWrt. A few out-of-tree packages (jool, openvswitch,
# small8 firewall) still declare a dependency on it, which breaks
# installing packages that pull in uci-firewall (e.g. dockerd) on
# kernels >= 5.0. This stub provides the name and pulls in
# kmod-nf-conntrack, which already implements IPv6 conntrack.
#

include $(TOPDIR)/rules.mk

PKG_NAME:=kmod-nf-conntrack6
PKG_RELEASE:=1

include $(INCLUDE_DIR)/package.mk

define Package/kmod-nf-conntrack6
  SECTION:=kernel
  CATEGORY:=Kernel modules
  SUBMENU:=Netfilter Extensions
  TITLE:=IPv6 connection tracking (compatibility stub)
  DEPENDS:=+kmod-nf-conntrack
  PKGARCH:=all
endef

define Package/kmod-nf-conntrack6/description
  Compatibility package kept so that legacy dependencies keep resolving.
  IPv6 connection tracking is provided by kmod-nf-conntrack on Linux 5.0+.
endef

define Build/Compile
endef

define Package/kmod-nf-conntrack6/install
	$(INSTALL_DIR) $(1)/usr/share/doc/kmod-nf-conntrack6
	$(INSTALL_DATA) ./files/README $(1)/usr/share/doc/kmod-nf-conntrack6/README
endef

$(eval $(call BuildPackage,kmod-nf-conntrack6))
