# SPDX-License-Identifier: GPL-2.0-only
include $(TOPDIR)/rules.mk

PKG_NAME:=mtwifi7-hostapd
PKG_RELEASE:=1
PKG_SOURCE_URL:=https://w1.fi/hostap.git
PKG_SOURCE_PROTO:=git
PKG_SOURCE_DATE:=2022-07-29
PKG_SOURCE_VERSION:=b704dc72ef824dfdd96674b90179b274d1d38105
PKG_SOURCE_SUBDIR=hostapd-$(PKG_VERSION)
PKG_MIRROR_HASH:=55c79779bbcd50a7f330290022c4f8de0fe261d54de47fc681af744ca6446c45
PKG_BUILD_DIR=$(BUILD_DIR)/$(PKG_NAME)/$(PKG_SOURCE_SUBDIR)
PKG_LICENSE:=BSD-3-Clause
PKG_BUILD_PARALLEL:=1
PKG_ASLR_PIE_REGULAR:=1
PKG_CONFIG_DEPENDS:=CONFIG_MTK_WIFI7_CFG80211_SUPPORT CONFIG_WPA_MSG_MIN_PRIORITY

include $(INCLUDE_DIR)/package.mk

define Package/mtwifi7-hostapd
  SECTION:=net
  CATEGORY:=MTK Properties
  TITLE:=MediaTek Wi-Fi 7 SoftAP hostapd (OP25)
  DEPENDS:=+libnl-tiny +libubus +libubox +libopenssl +libopenssl-legacy
endef

# Keep system wpad for mac80211 and the global control socket.
define Build/Configure
	$(CP) ./files/hostapd-full.config $(PKG_BUILD_DIR)/hostapd/.config
endef

TARGET_CPPFLAGS += -I$(STAGING_DIR)/usr/include/libnl-tiny \
	-I$(PKG_BUILD_DIR)/src/crypto -I$(PKG_BUILD_DIR)/src/drivers \
	-I$(PKG_BUILD_DIR)/wpa_supplicant \
	-DCONFIG_LIBNL20 -D_GNU_SOURCE \
	$(if $(CONFIG_MTK_WIFI7_CFG80211_SUPPORT),-DRT_CFG80211_SUPPORT) \
	$(if $(CONFIG_WPA_MSG_MIN_PRIORITY),-DCONFIG_MSG_MIN_PRIORITY=$(CONFIG_WPA_MSG_MIN_PRIORITY))
TARGET_CFLAGS += -ffunction-sections -fdata-sections
TARGET_LDFLAGS += -Wl,--gc-sections -lubox -lubus -lm -lnl-tiny -lssl -lcrypto

define Build/Compile
	+CFLAGS="$(TARGET_CPPFLAGS) $(TARGET_CFLAGS)" \
	$(MAKE) $(PKG_JOBS) -C $(PKG_BUILD_DIR)/hostapd \
		$(TARGET_CONFIGURE_OPTS) \
		CONFIG_DRIVER_NL80211=y CONFIG_LIBNL_TINY=y CONFIG_ACS=y CONFIG_TLS=openssl \
		CONFIG_SAE=y CONFIG_OWE=y CONFIG_SUITEB192=y CONFIG_AP=y CONFIG_MESH=y \
		LIBS="$(TARGET_LDFLAGS)" AR="$(TARGET_CROSS)gcc-ar" BCHECK= \
		hostapd hostapd_cli
endef

define Package/mtwifi7-hostapd/install
	$(INSTALL_DIR) $(1)/usr/libexec/mtwifi7
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/hostapd/hostapd $(1)/usr/libexec/mtwifi7/
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/hostapd/hostapd_cli $(1)/usr/libexec/mtwifi7/
endef

$(eval $(call BuildPackage,mtwifi7-hostapd))
