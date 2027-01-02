# All rights reserved.
#
# This is free software, licensed under the GNU General Public License v2.
# See /LICENSE for more information.

include $(TOPDIR)/rules.mk
include $(INCLUDE_DIR)/kernel.mk

PKG_NAME:=mt_hwifi
PKG_VERSION:=2026.06.05~93834f26
PKG_RELEASE:=1
PKG_BUILD_DEPENDS:=warp7 mt_wifi7
WIFI7_SYMBOLS:=mac80211 mt_wifi_osal warp7 mt_wifi7
include $(TOPDIR)/package/mtk/drivers/wifi7-prebuilt.mk

define KernelPackage/mt_hwifi
	CATEGORY:=MTK Properties
	TITLE:=MediaTek HW abstraction layer driver
	DEPENDS:=+kmod-mt_wifi7 +MTK_WIFI7_OSAL_SUPPORT:kmod-mt_wifi_osal
	FILES:=$(PKG_BUILD_DIR)/mtk_hwifi.ko
	AUTOLOAD:=$(call AutoLoad,62,mtk_hwifi)
	SUBMENU:=Drivers
	MENU:=1
endef

define KernelPackage/mt_hwifi/description
	Provide HW abstraction layer for CONNAC3/5 interface, mac80211 driver
endef

define KernelPackage/mt_hwifi/config
	source "$(SOURCE)/config.in"
endef

define KernelPackage/mtk_pci
	CATEGORY:=MTK Properties
	TITLE:=MediaTek HWIFI PCI driver
	DEPENDS:=kmod-mt_hwifi @MTK_HWIFI_PCI_SUPPORT +MTK_WIFI7_OSAL_SUPPORT:kmod-mt_wifi_osal
	FILES+=$(PKG_BUILD_DIR)/mtk_pci.ko
	AUTOLOAD:=$(call AutoLoad,63,mtk_pci)
	SUBMENU:=Drivers
endef

define KernelPackage/connac_if
	CATEGORY:=MTK Properties
	TITLE:=MediaTek HWIFI CONNAC3/5 interface layer driver
	DEPENDS:=kmod-mt_hwifi @MTK_HWIFI_CONNAC_IF_SUPPORT
	FILES+=$(PKG_BUILD_DIR)/connac_if.ko
	AUTOLOAD:=$(call AutoLoad,63,connac_if)
	SUBMENU:=Drivers
endef

define KernelPackage/mt7990
	CATEGORY:=MTK Properties
	TITLE:=MediaTek HWIFI MT7990/MT7991 driver
	DEPENDS:=kmod-mt_hwifi @MTK_HWIFI_MT7990
	FILES:=$(PKG_BUILD_DIR)/mt7990.ko $(PKG_BUILD_DIR)/mt7991.ko
	SUBMENU:=Drivers
endef

define KernelPackage/mt7990/install
	$(INSTALL_DIR) $(1)/etc/modules.d
	$(LN) /tmp/mtwifi7/modules $(1)/etc/modules.d/66-mt7990
endef

define KernelPackage/mt7992
	CATEGORY:=MTK Properties
	TITLE:=MediaTek HWIFI MT7992 driver
	DEPENDS:=kmod-mt_hwifi @MTK_HWIFI_MT7992
	FILES+=$(PKG_BUILD_DIR)/mt7992.ko
	FILES+=$(PKG_BUILD_DIR)/mt799a.ko
	SUBMENU:=Drivers
endef

# S07wifi_e2p writes the matching PCI topology before S10boot runs kmodloader.
define KernelPackage/mt7992/install
	$(INSTALL_DIR) $(1)/etc/modules.d
	$(LN) /tmp/mtwifi7/modules $(1)/etc/modules.d/66-mt7992
endef

define KernelPackage/mt7992_dbg
	CATEGORY:=MTK Properties
	TITLE:=MediaTek HWIFI MT7992 Debug driver
	DEPENDS:=kmod-mt7992 kmod-mtk_pci @MTK_HWIFI_MT7992
	FILES+=$(PKG_BUILD_DIR)/mt7992_dbg.ko
	SUBMENU:=Drivers
	DEFAULT:=PACKAGE_kmod-mt7992
endef

define KernelPackage/mt7993
	CATEGORY:=MTK Properties
	TITLE:=MediaTek HWIFI MT7993 driver
	DEPENDS:=kmod-mt_hwifi @MTK_HWIFI_MT7993
	FILES+=$(PKG_BUILD_DIR)/mt7993.ko
	FILES+=$(PKG_BUILD_DIR)/mt799b.ko
	SUBMENU:=Drivers
endef

# S07wifi_e2p writes the matching PCI topology before S10boot runs kmodloader.
define KernelPackage/mt7993/install
	$(INSTALL_DIR) $(1)/etc/modules.d
	$(LN) /tmp/mtwifi7/modules $(1)/etc/modules.d/66-mt7993
endef

define KernelPackage/mt7993_dbg
	CATEGORY:=MTK Properties
	TITLE:=MediaTek HWIFI MT7993 Debug driver
	DEPENDS:=kmod-mt7993 kmod-mtk_pci @MTK_HWIFI_MT7993
	FILES+=$(PKG_BUILD_DIR)/mt7993_dbg.ko
	SUBMENU:=Drivers
	DEFAULT:=PACKAGE_kmod-mt7993
endef

define KernelPackage/mtk_wed
	CATEGORY:=MTK Properties
	SUBMENU:=Drivers
	TITLE:=MediaTek HWIFI WED interface
	DEPENDS:=kmod-mt_hwifi kmod-warp7 @MTK_HWIFI_WED_SUPPORT
	FILES:=$(PKG_BUILD_DIR)/mtk_wed.ko
	AUTOLOAD:=$(call AutoLoad,64,mtk_wed)
endef

# The MT7992 loader requests 1_1 names even for BE5040 (2_1).
WIFI7_FW:=WIFI_MT7992_WACPU_RAM_CODE_1_1.bin WIFI_MT7992_PHY_RAM_CODE_1_1.bin \
	WIFI_MT7992_PATCH_MCU_1_1_hdr.bin WIFI_RAM_CODE_MT7992_1_1_TESTMODE.bin WIFI_RAM_CODE_MT7992_1_1.bin
WIFI7_FW_DIR:=mt7992
ifeq ($(CONFIG_MTK_WIFI7_BE14000),y)
  WIFI7_FW_DIR:=mt7990
  WIFI7_FW:=$(subst MT7992,MT7990,$(WIFI7_FW))
endif
ifeq ($(CONFIG_MTK_WIFI7_BE3600),y)
  WIFI7_FW_DIR:=mt7993
  WIFI7_FW:=WIFI_MT7993_PATCH_MCU_1_1_hdr.bin WIFI_RAM_CODE_MT7993_1_1.bin WIFI_RAM_CODE_MT7993_1_1_TESTMODE.bin
endif

define KernelPackage/mt_hwifi/install
	$(INSTALL_DIR) $(1)/lib/firmware
	$(foreach f,$(WIFI7_FW),$(INSTALL_DATA) ./firmware/$(WIFI7_FW_DIR)/$(if $(CONFIG_MTK_WIFI7_BE5040),$(subst _1_1,_2_1,$(f)),$(f)) $(1)/lib/firmware/$(f) || exit 1;)
endef

$(eval $(call KernelPackage,mt_hwifi))
$(eval $(call KernelPackage,mtk_pci))
$(eval $(call KernelPackage,connac_if))
$(eval $(call KernelPackage,mtk_wed))
$(eval $(call KernelPackage,mt7990))
$(eval $(call KernelPackage,mt7992))
$(eval $(call KernelPackage,mt7992_dbg))
$(eval $(call KernelPackage,mt7993))
$(eval $(call KernelPackage,mt7993_dbg))
