# All four packages use the same SoC/SKU. Extract only this package's objects.
PKG_BUILD_DIR:=$(KERNEL_BUILD_DIR)/$(PKG_NAME)
WIFI7_DIR:=$(TOPDIR)/package/mtk/drivers/wifi7-prebuilt
WIFI7_SOC:=$(if $(CONFIG_MTK_WARP7_MT7987),mt7987,mt7988)
WIFI7_SKU:=$(subst BE,be,$(call qstrip,$(CONFIG_MTK_WIFI7_SKU_TYPE)))
WIFI7_SET:=$(WIFI7_SOC)-$(WIFI7_SKU)
PKG_BUILD_PARALLEL:=1
PKG_PREPARED_DEPENDS+=CONFIG_MTK_WARP7_MT7987 CONFIG_MTK_WIFI7_SKU_TYPE
PKG_CONFIG_DEPENDS+=$(sort $(filter CONFIG_MTK_WIFI7_% CONFIG_MTK_HWIFI_% CONFIG_MTK_WIFI_OSAL_%,$(.VARIABLES)))
STAMP_CONFIGURED_DEPENDS+=$(LINUX_DIR)/.config $(TOPDIR)/package/kernel/mac80211/Makefile
PKG_FILE_DEPENDS+=$(WIFI7_DIR)/$(WIFI7_SET).tar.zst $(WIFI7_DIR)/SHA256SUMS \
	$(WIFI7_DIR)/abi.json $(WIFI7_DIR)/prepare.py $(WIFI7_DIR).mk

include $(INCLUDE_DIR)/package.mk

define Build/Prepare
	python3 $(WIFI7_DIR)/prepare.py $(WIFI7_SET) $(PKG_NAME) $(PKG_BUILD_DIR)
endef

define Build/Configure
	python3 $(WIFI7_DIR)/prepare.py $(WIFI7_SET) --check $(TOPDIR) $(LINUX_DIR)
endef

define Build/Compile
	+$(KERNEL_MAKE) $(PKG_JOBS) M="$(PKG_BUILD_DIR)" \
		KBUILD_EXTRA_SYMBOLS="$(foreach pkg,$(WIFI7_SYMBOLS),$(PKG_SYMVERS_DIR)/$(pkg).symvers)" modules
endef
