include $(TOPDIR)/rules.mk

PKG_NAME:=mtwifi7-cfg
PKG_RELEASE:=12
include $(INCLUDE_DIR)/package.mk

define Package/mtwifi7-cfg
  SECTION:=net
  CATEGORY:=MTK Properties
  TITLE:=MTWiFi7 netifd and hostapd configuration
  DEPENDS:=@(PACKAGE_kmod-mt7990||PACKAGE_kmod-mt7992||PACKAGE_kmod-mt7993) kmod-mtk_pci kmod-connac_if kmod-mt_hwifi kmod-mt_wifi7 \
	+wifi-scripts +mtwifi7-hostapd +wpad-openssl +lua +lua-cjson +mwctl +iw +wireless-regdb
endef

define Build/Compile
endef

define Package/mtwifi7-cfg/install
	$(INSTALL_DIR) $(1)/lib/netifd/wireless $(1)/lib/wifi $(1)/usr/lib/lua/mtwifi7
	$(INSTALL_BIN) ./files/mtwifi7.sh $(1)/lib/netifd/wireless/
	$(INSTALL_DATA) ./files/detect.sh $(1)/lib/wifi/mtwifi7.sh
	$(INSTALL_DATA) ./files/*.lua $(1)/usr/lib/lua/mtwifi7/
endef

$(eval $(call BuildPackage,mtwifi7-cfg))
