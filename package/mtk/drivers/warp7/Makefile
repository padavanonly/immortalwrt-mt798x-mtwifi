include $(TOPDIR)/rules.mk
include $(INCLUDE_DIR)/kernel.mk

PKG_NAME:=warp7
PKG_VERSION:=2026.06.24~ecfd83af
WIFI7_SYMBOLS:=
include $(TOPDIR)/package/mtk/drivers/wifi7-prebuilt.mk

define KernelPackage/warp7
  CATEGORY:=MTK Properties
  SUBMENU:=Drivers
  TITLE:=MediaTek MT7987/MT7988 WARP for MT7990/MT7992/MT7993
  DEPENDS:=@TARGET_mediatek_filogic
  CONFLICTS:=kmod-warp
  FILES:=$(PKG_BUILD_DIR)/mtk_warp.ko
  AUTOLOAD:=$(call AutoLoad,60,mtk_warp)
endef

define KernelPackage/warp7/config
  config MTK_WARP7_MT7987
	bool
	depends on PACKAGE_kmod-warp7
	default y if TARGET_mediatek_filogic_DEVICE_bananapi_bpi-r4-lite
	default y if TARGET_mediatek_filogic_DEVICE_glinet_gl-mt3600be
	default y if TARGET_mediatek_filogic_DEVICE_hiveton_h5000m
	default y if TARGET_mediatek_filogic_DEVICE_mediatek_mt7987a-rfb
	default y if TARGET_mediatek_filogic_DEVICE_routerich_be7200
endef

ifneq ($(CONFIG_MTK_WARP7_MT7987),y)
define KernelPackage/warp7/install
	$(INSTALL_DIR) $(1)/lib/firmware
	$(INSTALL_DATA) ./firmware/7988_WOCPU*_RAM_CODE_release.bin $(1)/lib/firmware/
endef
endif

$(eval $(call KernelPackage,warp7))
