DRIVERS="$DRIVERS mtwifi7"

detect_mtwifi7() {
	local bands="2g 5g" disabled=0 band dev name mode channel chip soc
	read -r chip soc < /etc/wireless/mediatek/hardware || return 1
	[ "$chip" = mt7990 ] && bands="2g 5g 6g"
	for band in $bands; do
		case "$band" in
			2g) name=ra0; mode=EHT40; channel=6 ;;
			6g) name=rax0; mode=EHT320; channel=37; disabled=1 ;;
			5g) name=rai0; mode=EHT160; channel=36 ;;
		esac
		dev="${chip}_$band"
		uci -q get "wireless.$dev" >/dev/null && continue
		uci -q batch <<-END
			set wireless.$dev=wifi-device
			set wireless.$dev.type=mtwifi7
			set wireless.$dev.band=$band
			set wireless.$dev.channel=$channel
			set wireless.$dev.htmode=$mode
			set wireless.$dev.country=CN
			set wireless.$dev.disabled=$disabled
			set wireless.default_$dev=wifi-iface
			set wireless.default_$dev.device=$dev
			set wireless.default_$dev.ifname=$name
			set wireless.default_$dev.network=lan
			set wireless.default_$dev.mode=ap
			set wireless.default_$dev.ssid=ImmortalWrt-$band
			set wireless.default_$dev.encryption=sae
			set wireless.default_$dev.key=12345678
			commit wireless
		END
	done
}
