# All rights reserved.
#
# This is free software, licensed under the GNU General Public License v2.
# See /LICENSE for more information.

include $(TOPDIR)/rules.mk
include $(INCLUDE_DIR)/kernel.mk

PKG_NAME:=mt_wifi7
PKG_VERSION:=2026.06.05~93834f26
PKG_BUILD_DEPENDS:=mt_wifi_osal
WIFI7_SYMBOLS:=mac80211 mt_wifi_osal
include $(TOPDIR)/package/mtk/drivers/wifi7-prebuilt.mk

define KernelPackage/mt_wifi7
  CATEGORY:=MTK Properties
  TITLE:=MTK wifi7 AP driver
  DEPENDS:=+wifi7-profile @!PACKAGE_kmod-mt_wifi \
	+lua \
	+blkid \
	+MTK_WIFI7_OSAL_SUPPORT:kmod-mt_wifi_osal \
	+MTK_WIFI7_CFG80211_SUPPORT:kmod-cfg80211 \
	+@MTK_WIFI7_DOT11_VHT_AC:DRIVER_11AC_SUPPORT \
	+@MTK_WIFI7_DOT11_HE_AX:DRIVER_11AX_SUPPORT  \
	+@MTK_WIFI7_DOT11_EHT_BE:DRIVER_11BE_SUPPORT
  FILES:=$(PKG_BUILD_DIR)/mt_wifi.ko
  AUTOLOAD:=$(call AutoLoad,61,mt_wifi)
  SUBMENU:=Drivers
  MENU:=1
endef

define KernelPackage/mt_wifi7/config
	source "$(SOURCE)/config.in"
endef

define KernelPackage/mt_wifi7/install
	$(INSTALL_DIR) $(1)/etc/init.d
	$(INSTALL_BIN) ./files/wifi_e2p.init $(1)/etc/init.d/wifi_e2p
	$(INSTALL_DIR) $(1)/usr/lib/lua/mtwifi7
	$(INSTALL_DATA) ./files/nvmem.lua $(1)/usr/lib/lua/mtwifi7/
endef

$(eval $(call KernelPackage,mt_wifi7))
