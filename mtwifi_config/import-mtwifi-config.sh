#!/bin/sh

set -eu

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
TOPDIR=$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)
CONFIG_FILE="$TOPDIR/.config"

usage() {
	echo "Usage: $0 {mt7981|mt7986|mt7986-ipa|/path/to/reference.config}"
}

[ "$#" -eq 1 ] || {
	usage
	exit 1
}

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
	*)
		REFERENCE="$1"
		;;
esac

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

"$TOPDIR/scripts/kconfig.pl" '+' "$CONFIG_FILE" "$FRAGMENT" > "$MERGED"
cp "$CONFIG_FILE" "$TOPDIR/.config.before-mtwifi"
cp "$MERGED" "$CONFIG_FILE"
make -C "$TOPDIR" defconfig

echo "Imported MTWiFi/WARP settings from $REFERENCE"
echo "Backup saved to $TOPDIR/.config.before-mtwifi"
