#!/bin/sh
. /lib/netifd/netifd-wireless.sh
init_wireless_driver "$@"

drv_mtwifi7_init_device_config() {
	config_add_string country
	config_add_int txpower
}

drv_mtwifi7_init_iface_config() {
	config_add_boolean hidden isolate
	config_add_int ieee80211w
	config_add_string bssid
}

drv_mtwifi7_init_vlan_config() { :; }
drv_mtwifi7_init_station_config() { :; }
drv_mtwifi7_cleanup() { :; }

mtwifi7_radio() {
	json_select config
	json_get_var band band
	json_select ..
	case "$band" in
		2g) ifname=ra0; sta=apcli0 ;;
		6g) ifname=rax0; sta=apclix0 ;;
		5g) ifname=rai0; sta=apclii0 ;;
		*) return 1 ;;
	esac
	run="/var/run/mtwifi7-$ifname"
}

# fw4 may have resolved bridge ports or routed interfaces before wireless setup.
mtwifi7_sync_flowtable() {
	local iface ifname ft tries=10 pending

	[ -x /sbin/fw4 ] && /etc/init.d/firewall enabled || return 0
	[ "$(uci -q get firewall.@defaults[0].flow_offloading)" = 1 ] || return 0

	# Allow both radios to join, then recheck under a shared lock.
	sleep 2
	while [ "$tries" -gt 0 ]; do
		pending=
		for iface in "$@"; do
			ifname="${iface#*:}"
			case "$iface" in
			ap:*)
				[ -d "/sys/class/net/$ifname/brport" ] || pending=1
				;;
			sta:*)
				[ -d "/sys/class/net/$ifname" ] || pending=1
				;;
			esac
		done
		[ -n "$pending" ] || break
		tries=$((tries - 1))
		sleep 1
	done

	{
		flock -x 9 || return 1
		ft="$(nft list flowtable inet fw4 ft 2>/dev/null)" || return 0
		for iface in "$@"; do
			ifname="${iface#*:}"
			case "$iface" in
			ap:*)
				[ -d "/sys/class/net/$ifname/brport" ] || continue
				;;
			sta:*)
				[ -d "/sys/class/net/$ifname" ] || continue
				;;
			esac
			echo "$ft" | grep -qwF "$ifname" && continue
			logger -t netifd-mtwifi7 "Reloading fw4 to add $ifname to flowtable ft"
			fw4 -q reload || logger -t netifd-mtwifi7 "fw4 reload failed"
			break
		done
	} 9>/var/run/mtwifi-flowtable.lock
}

mtwifi7_ap() {
	flow_ifaces="$flow_ifaces ap:${ifname%0}$index"
	wireless_add_vif "$1" "${ifname%0}$index"
	index=$((index + 1))
}

# netifd's ucode backend forgets monitored PIDs on teardown and does
# not implement CMD_PROCESS_KILL_ALL. Match only this radio's instance,
# including an orphan whose PID file was removed by an earlier teardown.
mtwifi7_owns_pid() {
	local exe="$2" conf="$3"
	[ "$(readlink /proc/"$1"/exe 2>/dev/null)" = "$(readlink -f "$exe")" ] &&
		tr '\000' '\n' < "/proc/$1/cmdline" | grep -Fxq "$conf"
}

mtwifi7_stop_process() {
	local pid tries
	for pid in $(pidof hostapd wpad wpa_supplicant); do
		mtwifi7_owns_pid "$pid" "$1" "$2" || continue
		kill -TERM "$pid" 2>/dev/null || true
		tries=5
		while mtwifi7_owns_pid "$pid" "$1" "$2"; do
			[ "$tries" -gt 0 ] || return 1
			tries=$((tries - 1))
			sleep 1
		done
	done
	return 0
}

mtwifi7_stop() {
	mtwifi7_stop_process /usr/sbin/wpa_supplicant "$run.sta.conf" || return 1
	if [ -f "$run.sta.pid" ] || [ -f "$run.sta.conf" ]; then
		ip link set dev "$sta" down
		rm -f "$run.sta.pid"
	fi
	mtwifi7_stop_process /usr/libexec/mtwifi7/hostapd "$run.conf"
}

mtwifi7_sta() {
	flow_ifaces="$flow_ifaces sta:$sta"
	wireless_add_vif "$1" "$sta"
}

mtwifi7_running() {
	local pid
	[ -s "$1.pid" ] || return 1
	pid="$(cat "$1.pid")"
	case "$pid" in ''|*[!0-9]*) return 1 ;; esac
	mtwifi7_owns_pid "$pid" "$2" "$1.conf"
}

mtwifi7_quick() {
	[ -s "$run.previous" ] || return 1
	[ "$(cat "/sys/class/net/$ifname/address")" = "$mac" ] || return 1
	mtwifi7_running "$run" /usr/libexec/mtwifi7/hostapd || return 1
	if [ -s "$run.sta.conf" ]; then
		mtwifi7_running "$run.sta" /usr/sbin/wpa_supplicant || return 1
	fi
	lua /usr/lib/lua/mtwifi7/quick_setting.lua "$ifname"
}

# netifd clears its process list on every setup, even for an in-place update.
mtwifi7_notify() {
	local flow_ifaces=""
	wireless_add_process "$(cat "$run.pid")" /usr/libexec/mtwifi7/hostapd 1
	for_each_interface ap mtwifi7_ap
	if [ -s "$run.sta.conf" ] && mtwifi7_running "$run.sta" /usr/sbin/wpa_supplicant; then
		wireless_add_process "$(cat "$run.sta.pid")" /usr/sbin/wpa_supplicant 1
		for_each_interface sta mtwifi7_sta
	fi
	mv -f "$run.pending" "$run.state"
	wireless_set_up
	if [ -n "$flow_ifaces" ]; then
		mtwifi7_sync_flowtable $flow_ifaces </dev/null >/dev/null 2>&1 &
	fi
}

drv_mtwifi7_setup() {
	local band ifname sta run index=0 mac
	mtwifi7_radio || { wireless_setup_failed INVALID_BAND; return 1; }

	[ -s /tmp/mtwifi7/e2p ] && [ -d "/sys/class/net/$ifname" ] || {
		wireless_setup_failed MTWIFI7_NOT_READY
		return 1
	}
	mac="$(cat "/tmp/mtwifi7/$ifname.mac")"
	[ -n "$mac" ] || { wireless_setup_failed MTWIFI7_MAC_FAILED; return 1; }
	umask 077
	if ! json_dump > "$run.pending" ||
	   ! lua /usr/lib/lua/mtwifi7/setup.lua "$ifname" "$run" "$mac" < "$run.pending"; then
		rm -f "$run.pending"
		wireless_setup_failed INVALID_MTWIFI7_CONFIG
		return 1
	fi
	# An interrupted or partly applied update must never become the baseline.
	rm -f "$run.previous"
	if [ -s "$run.state" ]; then
		mv -f "$run.state" "$run.previous"
		if mtwifi7_quick; then
			rm -f "$run.previous"
			logger -t mtwifi7 "$ifname: Quick Setting applied"
			mtwifi7_notify
			return 0
		fi
		rm -f "$run.previous"
		logger -t mtwifi7 "$ifname: falling back to full setup"
	fi
	mtwifi7_stop || { wireless_setup_failed MTWIFI7_STOP_FAILED; return 1; }
	ip link set dev "$ifname" down
	if [ "$(cat "/sys/class/net/$ifname/address")" != "$mac" ]; then
		ip link set dev "$ifname" address "$mac" || {
			wireless_setup_failed MTWIFI7_MAC_FAILED
			return 1
		}
	fi
	if ! ip link set dev "$ifname" up ||
	   ! /usr/libexec/mtwifi7/hostapd -B -P "$run.pid" "$run.conf"; then
		ip link set dev "$ifname" down
		wireless_setup_failed HOSTAPD_START_FAILED
		return 1
	fi
	if [ -s "$run.sta.conf" ]; then
		if ! ip link set dev "$sta" up ||
		   ! /usr/sbin/wpa_supplicant -B -s -i "$sta" -D nl80211 -c "$run.sta.conf" -P "$run.sta.pid"; then
			ip link set dev "$sta" down
			logger -t mtwifi7 "Failed to start uplink on $sta, keeping AP active"
		fi
	fi
	mtwifi7_notify
}

drv_mtwifi7_teardown() {
	local band ifname sta run
	mtwifi7_radio || return 1
	rm -f "$run.state" "$run.previous" "$run.pending" "$run.commands"
	mtwifi7_stop || return 1
	ip link set dev "$ifname" down
	rm -f "$run.conf" "$run.pid" "$run.sta.conf"
}

add_driver mtwifi7
