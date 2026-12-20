# SPDX-License-Identifier: GPL-2.0-only

include $(TOPDIR)/rules.mk

PKG_NAME:=smp_util
PKG_LICENSE:=GPL-2.0-only
PKG_VERSION:=1
PKG_RELEASE:=1

include $(INCLUDE_DIR)/package.mk

define Package/smp_util
  SECTION:=MTK Properties
  CATEGORY:=MTK Properties
  SUBMENU:=Applications
  TITLE:=MediaTek mtwifi SMP/RPS tuning utility
  DEPENDS:=+mtwifi-cfg
endef

define Package/smp_util/description
  Tune Ethernet and Wi-Fi IRQ affinity and RPS for MediaTek mtwifi builds.
endef

define Build/Compile
endef

define Package/smp_util/install
	$(INSTALL_DIR) $(1)/sbin $(1)/etc/init.d $(1)/etc/uci-defaults $(1)/etc/hotplug.d/net
	$(INSTALL_BIN) ./files/smp.sh $(1)/sbin/smp.sh
	$(INSTALL_BIN) ./files/smp.init $(1)/etc/init.d/smp
	$(INSTALL_BIN) ./files/99-smp $(1)/etc/uci-defaults/99-smp
	$(INSTALL_BIN) ./files/99-smp-hotplug $(1)/etc/hotplug.d/net/99-smp
endef

$(eval $(call BuildPackage,smp_util))
