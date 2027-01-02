#
# Copyright (C) 2016 MediaTek
#
# This is free software, licensed under the GNU General Public License v2.
# See /LICENSE for more information.
#

include $(TOPDIR)/rules.mk
include $(INCLUDE_DIR)/version.mk

PKG_NAME:=wifi-profile
PKG_RELEASE:=1
PKG_LICENSE:=GPL-2.0

PKG_KCONFIG:= \
	first_card \
	first_card_name \
	second_card \
	second_card_name \
	third_card \
	third_card_name \
	WIFI_NORMAL_SETTING \
	WIFI_QUICK_SETTING \
	MTK_WIFI_SKU_TYPE

PKG_CONFIG_DEPENDS:=$(foreach c, $(PKG_KCONFIG),$(if $(CONFIG_$c),CONFIG_$(c)))

PKG_CONFIG_DEPENDS += CONFIG_MTK_WIFI7_SKU_TYPE CONFIG_MTK_WARP7_MT7987 CONFIG_MTK_HWIFI_WED_SUPPORT CONFIG_MTK_WHNAT_SUPPORT CONFIG_MTK_CHIP_MT7981
include $(INCLUDE_DIR)/package.mk

define Package/wifi-profile
  SECTION:=MTK Properties
  CATEGORY:=MTK Properties
  SUBMENU:=Drivers
  DEPENDS:=+wifi-dats
  TITLE:=MTK WiFi setup scripts
  VERSION:=$(PKG_RELEASE)
  MENU:=1
endef

define Package/wifi-profile/description
  This package install wifi setup scripts.
endef

define Package/wifi-profile/config
if PACKAGE_wifi-profile
	choice
		prompt "WiFi Setting"
		default WIFI_NORMAL_SETTING
		config WIFI_NORMAL_SETTING
			bool "normal setting"

		config WIFI_QUICK_SETTING
			bool "quick setting"

		help
			This is a way to configure wifi after wifi reload(Save & Apply from UI).
			Normal setting means reloading dat file which will execute "wifi down; wifi up"
			Quick setting means executing iwpriv commands corresponding to your operation on UI.
	endchoice
endif
endef

define Package/wifi-dats
  SECTION:=MTK Properties
  CATEGORY:=MTK Properties
  SUBMENU:=Drivers
  TITLE:=MTK WiFi l1 & l2 dat files
  VERSION:=$(PKG_RELEASE)
  MENU:=1
endef

define Package/wifi-dats/description
  This package install wifi l1 and l2 dat files.
endef

define Package/wifi-dats/config
if PACKAGE_wifi-dats
	menuconfig first_card
		bool "1st card"
		default y

	if first_card
	config first_card_name
		string "1st card name"
		default "MT7981"
	endif

	menuconfig second_card
		bool "2nd card"
		default n

	if second_card
	config second_card_name
		string "2nd card name"
		default "MT7981"
	endif

	menuconfig third_card
		bool "3rd card"
		default n

	if third_card
	config third_card_name
		string "3rd card name"
		default "MT7981"
	endif
endif
endef

define Package/wifi-dats/conffiles
/etc/wireless/
endef

define Build/Compile
endef

define Package/wifi-profile/install
	$(INSTALL_DIR) $(1)/lib/wifi/
	$(INSTALL_DIR) $(1)/sbin/

	$(INSTALL_BIN) ./files/common/wifi_jedi $(1)/sbin/wifi
	$(INSTALL_BIN) ./files/common/mtwifi.lua $(1)/lib/wifi/

	if [ "$$(CONFIG_WIFI_QUICK_SETTING)" = "y" ] ; then \
		$(INSTALL_BIN) ./files/common/quick_setting.lua $(1)/lib/wifi/; \
	fi
endef

define Package/wifi-dats/install
	$(INSTALL_DIR) $(1)/etc/wireless/mediatek/
	if [ "$$(CONFIG_first_card_name)" = "MT7986" -o "$$(CONFIG_second_card_name)" = "MT7986" ] ; then \
		if [ "$$(CONFIG_MTK_WIFI_SKU_TYPE)" = "AX4200" ] ; then \
			$(INSTALL_DATA) ./files/mt7986-ax4200/* $(1)/etc/wireless/mediatek/; \
		else \
			$(INSTALL_DATA) ./files/mt7986/* $(1)/etc/wireless/mediatek/; \
		fi ; \
	fi

	if [ "$$(CONFIG_first_card_name)" = "MT7981" -o "$$(CONFIG_second_card_name)" = "MT7981" ] ; then \
		$(INSTALL_DATA) ./files/mt7981/* $(1)/etc/wireless/mediatek/; \
	fi
	$(if $(and $(CONFIG_MTK_WHNAT_SUPPORT),$(CONFIG_MTK_CHIP_MT7981)),$(SED) 's/^WHNAT=0/WHNAT=1/' $(1)/etc/wireless/mediatek/mt7981.dbdc.b*.dat)

	if [ -f "$(1)/etc/wireless/mediatek/l1profile.dat" ]; then \
		mv $(1)/etc/wireless/mediatek/l1profile.dat $(1)/etc/wireless/l1profile.dat ; \
	fi
endef

$(eval $(call BuildPackage,wifi-dats))
$(eval $(call BuildPackage,wifi-profile))

define Package/wifi7-profile
  SECTION:=net
  CATEGORY:=MTK Properties
  VERSION:=2
  TITLE:=MT7990/MT7992/MT7993 Wi-Fi 7 profiles
  DEPENDS:=@!PACKAGE_wifi-dats
endef

WIFI7_CHIP:=$(if $(CONFIG_MTK_WIFI7_BE3600),mt7993,mt7992)
WIFI7_BANDS:=b0 b1
ifeq ($(CONFIG_MTK_WIFI7_BE14000),y)
  WIFI7_CHIP:=mt7990
  WIFI7_BANDS+=b2
endif
WIFI7_DAT:=$(if $(CONFIG_MTK_WIFI7_BE5040),mt7992.5040,$(WIFI7_CHIP))

WIFI7_SRC:=./files/$(WIFI7_DAT)

define Package/wifi7-profile/install
	$(INSTALL_DIR) $(1)/etc/wireless/mediatek
	$(foreach suffix,1 $(WIFI7_BANDS),$(INSTALL_DATA) $(WIFI7_SRC)/$(WIFI7_CHIP).$(suffix).dat $(1)/etc/wireless/mediatek/;)
	$(INSTALL_DATA) ./files/$(WIFI7_CHIP)/*-sku*.dat $(1)/etc/wireless/mediatek/
	$(if $(CONFIG_MTK_WIFI7_BE14000),$(SED) 's/^\(HT_[RT]xStream\|CCKTxStream\)=.*/\1=2/' $(1)/etc/wireless/mediatek/mt7990.b0.dat)
	$(if $(CONFIG_MTK_WIFI7_BE14000),$(SED) 's/^\(HT_[RT]xStream\|CCKTxStream\)=.*/\1=3/' $(1)/etc/wireless/mediatek/mt7990.b[12].dat)
	echo "$(WIFI7_CHIP) $(if $(CONFIG_MTK_WARP7_MT7987),mt7987,mt7988)" > $(1)/etc/wireless/mediatek/hardware
	$(if $(CONFIG_MTK_HWIFI_WED_SUPPORT),$(SED) 's/^WHNAT=0/WHNAT=1/' $(1)/etc/wireless/mediatek/$(WIFI7_CHIP).1.dat)
	$(if $(CONFIG_MTK_WIFI7_BE5040),$(INSTALL_DATA) ./files/$(WIFI7_DAT)/MT7991_MT7976_EEPROM_BE5040_iPAiLNA.bin $(1)/etc/wireless/mediatek/h5000m-eeprom.bin)
	$(if $(CONFIG_MTK_WIFI7_BE14000),$(INSTALL_DATA) ./files/mt7990/MT7990_EEPROM_iFEM233.bin $(1)/etc/wireless/mediatek/)
	$(INSTALL_DATA) ./files/$(WIFI7_CHIP)/l1profile $(1)/etc/wireless/mediatek/l1profile.template
	$(LN) /tmp/mtwifi7/l1profile.dat $(1)/etc/wireless/l1profile.dat
	$(INSTALL_DIR) $(1)/lib/firmware/mediatek
	$(LN) /tmp/mtwifi7/e2p $(1)/lib/firmware/e2p
	$(LN) /etc/wireless/l1profile.dat $(1)/lib/firmware/l1profile.dat
	$(foreach f,$(WIFI7_CHIP).1.dat $(WIFI7_CHIP)-sku.dat $(WIFI7_CHIP)-sku-bf.dat,$(LN) /etc/wireless/mediatek/$(f) $(1)/lib/firmware/mediatek/;)
	$(foreach band,$(WIFI7_BANDS),$(LN) /tmp/mtwifi7/$(WIFI7_CHIP).$(band).dat $(1)/lib/firmware/mediatek/;)
endef
$(eval $(call BuildPackage,wifi7-profile))
