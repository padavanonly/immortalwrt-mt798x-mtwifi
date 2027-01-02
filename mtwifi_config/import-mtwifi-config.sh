#!/bin/sh

set -eu

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
TOPDIR=$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)
CONFIG_FILE="$TOPDIR/.config"

usage() {
	echo "Usage: $0 {mt7981|mt7986|mt7986-ipa|be3600|be5040|be6800|be7200|be14000|/path/to/reference.config}"
}

[ "$#" -eq 1 ] || {
	usage
	exit 1
}

OVERLAY=
case "$1" in
	mt7981|7981|7981512)
		REFERENCE="$SCRIPT_DIR/7981.config"
		;;
	mt7986|7986)
		REFERENCE="$SCRIPT_DIR/7986.config"
		;;
	mt7986-ipa|7986ipa)
		REFERENCE="$SCRIPT_DIR/7986ipa.config"
		;;
	be14000|BE14000|be14) OVERLAY="$SCRIPT_DIR/be14000.config" ;;
	be3600|BE3600|7993|mt7993) OVERLAY="$SCRIPT_DIR/be3600.config" ;;
	be5040|BE5040|7992-5040|mt7992-5040) OVERLAY="$SCRIPT_DIR/be5040.config" ;;
	be6800|BE6800|be7200|BE7200|7992|mt7992|7dr7299) OVERLAY="$SCRIPT_DIR/be7200.config" ;;
	*)
		REFERENCE="$1"
		if [ "$(CDPATH= cd -- "$(dirname "$1")" 2>/dev/null && pwd)" = "$SCRIPT_DIR" ]; then
			case "${1##*/}" in
				be14000.config) OVERLAY="$SCRIPT_DIR/be14000.config" ;;
				be3600.config|7993.config) OVERLAY="$SCRIPT_DIR/be3600.config" ;;
				be5040.config|7992-5040.config) OVERLAY="$SCRIPT_DIR/be5040.config" ;;
				be7200.config|7992.config) OVERLAY="$SCRIPT_DIR/be7200.config" ;;
			esac
		fi
		;;
esac
if [ -n "$OVERLAY" ]; then
	REFERENCE="$SCRIPT_DIR/wifi7-common.config"
fi

[ -f "$CONFIG_FILE" ] || {
	echo "Missing $CONFIG_FILE" >&2
	exit 1
}
[ -f "$REFERENCE" ] || {
	echo "Missing reference config: $REFERENCE" >&2
	exit 1
}

grep -q '^CONFIG_TARGET_mediatek_filogic=y' "$CONFIG_FILE" || {
	echo "The current config is not for mediatek/filogic" >&2
	exit 1
}

mkdir -p "$TOPDIR/tmp"
FRAGMENT=$(mktemp "$TOPDIR/tmp/mtwifi-config.fragment.XXXXXX")
MERGED=$(mktemp "$TOPDIR/tmp/mtwifi-config.merged.XXXXXX")
trap 'rm -f "$FRAGMENT" "$MERGED"' EXIT INT TERM

if grep -q '^CONFIG_MTK_WIFI7_DRIVER=y' "$REFERENCE"; then
	# LuCI lives in a separate feed. Keep the native wireless view patch
	# available after a fresh feed checkout, without requiring LuCI on headless builds.
	luci_net="$TOPDIR/feeds/luci/modules/luci-mod-network"
	if [ -f "$luci_net/Makefile" ]; then
		mkdir -p "$luci_net/patches"
		cp "$SCRIPT_DIR/910-mtwifi7-native-wireless.patch" "$luci_net/patches/"
	fi
	if [ -n "$OVERLAY" ]; then
		"$TOPDIR/scripts/kconfig.pl" + "$REFERENCE" "$OVERLAY" > "$FRAGMENT"
	else
		cp "$REFERENCE" "$FRAGMENT"
	fi
	chip=mt7992
	sku=BE7200
	if grep -q '^CONFIG_MTK_WIFI7_BE14000=y' "$FRAGMENT"; then
		chip=mt7990
		sku=BE14000
	elif grep -q '^CONFIG_MTK_WIFI7_BE3600=y' "$FRAGMENT"; then
		chip=mt7993
		sku=BE3600
	elif grep -q '^CONFIG_MTK_WIFI7_BE5040=y' "$FRAGMENT"; then
		sku=BE5040
	fi
	DISABLED_PACKAGES="kmod-mt_wifi kmod-conninfra kmod-warp
		mtwifi-cfg mtwifi-wapp luci-app-mtwifi-cfg
		wifi-profile wifi-dats wpad-basic-mbedtls wpad-basic-openssl wpad-mbedtls"
	for other in mt7990 mt7992 mt7993; do
		[ "$other" = "$chip" ] && continue
		DISABLED_PACKAGES="$DISABLED_PACKAGES kmod-$other"
		[ "$other" = mt7990 ] || DISABLED_PACKAGES="$DISABLED_PACKAGES kmod-${other}_dbg"
	done
	if [ "$chip" != mt7990 ]; then
		echo '# CONFIG_MTK_WIFI7_BE14000 is not set' >> "$FRAGMENT"
	fi
else
	DISABLED_PACKAGES="kmod-warp7 kmod-mtk_wed kmod-mt_wifi7 kmod-mt_wifi_osal kmod-mt_hwifi
		kmod-mtk_pci kmod-connac_if kmod-mt7990 kmod-mt7992 kmod-mt7992_dbg kmod-mt7993 kmod-mt7993_dbg wifi7-profile mtwifi7-cfg mtwifi7-hostapd"
	awk '
		/^(# )?CONFIG_MTK_/ ||
		/^(# )?CONFIG_WARP_/ ||
		/^(# )?CONFIG_CONNINFRA_/ ||
		/^(# )?CONFIG_(first|second|third)_card(_name)?(=| )/ ||
		/^(# )?CONFIG_WIFI_(NORMAL|QUICK)_SETTING(=| )/ ||
		/^(# )?CONFIG_(FPGA_EARLY_PORTING|WED_HW_RRO_SUPPORT)/ ||
		/^(# )?CONFIG_PACKAGE_(wireless-tools|iw|wireless-regdb)(=| )/ ||
		/^(# )?CONFIG_PACKAGE_.*(mtwifi|mt_wifi|warp|conninfra|wifi-dats|wifi-profile|wifi-scripts|iwinfo)/
	' "$REFERENCE" > "$FRAGMENT"

	grep -q '^CONFIG_MTK_WIFI_DRIVER=y' "$FRAGMENT" || {
		echo "No MTWiFi configuration found in $REFERENCE" >&2
		exit 1
	}

	echo '# CONFIG_MTK_FAST_NAT_SUPPORT is not set' >> "$FRAGMENT"
fi

# Override wireless packages selected by the device profile.
DISABLED_PACKAGES="$DISABLED_PACKAGES
	kmod-mt7996e kmod-mt7996-233-firmware kmod-mt7992-firmware kmod-mt7992-23-firmware kmod-mt7996-firmware
	kmod-mt76 kmod-mt76-core kmod-mt76-connac kmod-mt76-usb kmod-mt76-sdio mt76-test
	kmod-mt7915e kmod-mt7915-firmware kmod-mt7916-firmware
	kmod-mt7981-firmware kmod-mt7986-firmware
	mt7981-wo-firmware mt7986-wo-firmware mt7988-wo-firmware
"
for pkg in $DISABLED_PACKAGES; do
	echo "# CONFIG_PACKAGE_$pkg is not set"
done >> "$FRAGMENT"

if grep -q '^CONFIG_MTK_WIFI7_DRIVER=y' "$REFERENCE"; then
	# Keep existing built-in package selections when adding optional modules.
	"$TOPDIR/scripts/kconfig.pl" 'm+' '+' "$CONFIG_FILE" "$FRAGMENT" \
		"$SCRIPT_DIR/wifi7-kernel-common.config" > "$MERGED"
else
	"$TOPDIR/scripts/kconfig.pl" '+' "$CONFIG_FILE" "$FRAGMENT" > "$MERGED"
fi
cp "$CONFIG_FILE" "$TOPDIR/.config.before-mtwifi"
cp "$MERGED" "$CONFIG_FILE"
make -C "$TOPDIR" defconfig

for pkg in $DISABLED_PACKAGES; do
	if grep -q "^CONFIG_PACKAGE_$pkg=[ym]$" "$CONFIG_FILE"; then
		echo "Package $pkg was re-enabled by defconfig. Check package dependencies." >&2
		exit 1
	fi
done

if grep -q '^CONFIG_MTK_WIFI7_DRIVER=y' "$REFERENCE"; then
	if grep -Eq '^CONFIG_MTK_WIFI7_FAST_NAT_SUPPORT=[ym]$' "$CONFIG_FILE"; then
		echo "Unexpected vendor FAST_NAT in WiFi7 PPE path" >&2
		exit 1
	fi
	grep -qx "CONFIG_MTK_WIFI7_SKU_TYPE=\"$sku\"" "$CONFIG_FILE" || {
		echo "Unexpected Wi-Fi 7 SKU after defconfig (expected $sku)" >&2
		exit 1
	}
	if [ "$chip" = mt7990 ]; then
		grep -qx 'CONFIG_MTK_WIFI7_6G_SUPPORT=y' "$CONFIG_FILE" &&
			! grep -qx 'CONFIG_MTK_WARP7_MT7987=y' "$CONFIG_FILE" || {
			echo "BE14000 requires MT7988 and 6 GHz support" >&2
			exit 1
		}
	fi
	echo "Wi-Fi 7: $chip $sku"
	for option in MTK_HWIFI_WED_SUPPORT MTK_WIFI7_WHNAT_SUPPORT MTK_WIFI7_WARP_V2; do
		grep -Eq "^CONFIG_$option=[ym]$" "$CONFIG_FILE" || {
			echo "Missing $option after defconfig" >&2
			exit 1
		}
	done
	for pkg in kmod-warp7 kmod-mtk_wed kmod-mt_wifi7 kmod-mt_wifi_osal kmod-mt_hwifi kmod-mtk_pci kmod-connac_if kmod-$chip mtwifi7-cfg mtwifi7-hostapd; do
		grep -q "^CONFIG_PACKAGE_$pkg=y$" "$CONFIG_FILE" || {
			echo "Missing $pkg after defconfig" >&2
			exit 1
		}
	done
fi

echo "Imported MTWiFi settings from $REFERENCE${OVERLAY:+ + $OVERLAY}"
echo "Backup saved to $TOPDIR/.config.before-mtwifi"
