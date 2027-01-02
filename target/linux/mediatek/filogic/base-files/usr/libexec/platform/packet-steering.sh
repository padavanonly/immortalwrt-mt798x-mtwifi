#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# netifd's platform hook replaces the generic handler. Keep its NAPI/RPS/RFS
# policy and handle only hard IRQ placement here.

state=/var/run/filogic-irq
mode=${1:-1}
dry_run=
[ "$2" = -n ] && dry_run=-n

generic_steering() {
	local flows
	flows=$(uci -q get 'network.@globals[0].steering_flows')
	set -- "$mode"
	[ "${flows:-0}" -gt 0 ] && set -- -l "$flows" "$@"
	/usr/libexec/network/packet-steering.uc $dry_run "$@"
}

# Use the online CPU IDs from the header. The first field is the Linux IRQ,
# while the GIC hardware number following the counters is DT SPI + 32.
irq_plan() {
	awk '
	NR == 1 {
		n = NF
		for (i = 1; i <= n; i++) {
			if ($i !~ /^CPU[0-9]+$/) exit
			cpu[i-1] = substr($i, 4)
		}
		if (n < 1) exit
		next
	}
	$1 ~ /^[0-9]+:$/ {
		if (NF < n + 5) next
		irq = $1 + 0
		chip = $(n+2)
		hw = $(n+3)
		name = $NF
		gic = (chip ~ /^GIC/ && hw ~ /^[0-9]+$/)
		# Shared PDMA IRQs can list the same Ethernet handler twice.
		if (gic && name == "15100000.ethernet") {
			if (NF > n + 5 && $(NF-1) != name ",") next
			if (hw >= 221 && hw <= 224) slot = (hw - 221) % n
			else if (hw == 229 || hw == 230) slot = 0
			else next
		} else if (index($0, ",")) next
		else if (name ~ /^xhci-hcd:usb[0-9]+$/) {
			slot = n > 1 ? 1 + usb++ % (n - 1) : 0
		} else if (name ~ /^(mt79[0-9a-f]+(-wed|-vec_data[0-9]+|e|e_hif)?|18000000[.]wifi)$/ ||
		           (gic && (hw == 237 || hw == 238) && name ~ /^[0-9a-f]+:[0-9a-f]+:[0-9a-f]+[.][0-7]$/)) {
			if (gic && (hw == 237 || hw == 245)) slot = n - 1
			else if (gic && (hw == 238 || hw == 246)) slot = n > 1 ? n - 2 : 0
			else if (gic && hw == 302) slot = n > 2 ? n - 3 : 0
			else slot = n - 1 - (wifi++ % n)
		} else next
		print irq, chip ":" hw ":" name, cpu[slot]
	}' /proc/interrupts
}

apply_irq() {
	local irq="$1" key="$2" target="$3" dir="/proc/irq/$1"
	local file="$state/$1" current saved original last effective
	[ -w "$dir/smp_affinity_list" ] || return 0
	read -r current < "$dir/smp_affinity_list" || return 0

	if [ -f "$file" ]; then
		read -r saved original last < "$file" || return 0
		# Never restore to a different device after IRQ number reuse.
		[ "$saved" = "$key" ] || original=
	fi

	if [ "$mode" = 0 ]; then
		if [ -z "$original" ] || [ "$current" != "$last" ]; then
			[ -n "$dry_run" ] || rm -f "$file"
			return 0
		fi
		target=$original
	fi
	[ "$current" != "$target" ] || return 0
	if [ -n "$dry_run" ]; then
		echo "IRQ $irq $key: $current -> $target"
		return 0
	fi

	if ! echo "$target" 2>/dev/null > "$dir/smp_affinity_list"; then
		logger -t packet_steering "IRQ $irq ($key) rejected CPU list $target"
		return 0
	fi
	if [ "$mode" = 0 ]; then
		rm -f "$file"
		return 0
	fi
	echo "$key ${original:-$current} $target" > "$file"
	# Some controllers apply an affinity change on the next interrupt.
	if [ -r "$dir/effective_affinity_list" ]; then
		read -r effective < "$dir/effective_affinity_list"
		[ "$effective" = "$target" ] ||
			logger -t packet_steering "IRQ $irq requested CPU $target, effective $effective"
	fi
}

tr '\000' '\n' < /proc/device-tree/compatible | grep -Eq '^mediatek,mt798[1678][a-z]?$' || {
	generic_steering
	exit $?
}

if ! command -v flock >/dev/null; then
	generic_steering
	exit $?
fi
if [ -z "$dry_run" ]; then
	mkdir -p "$state" || exit 1
	exec 9>"$state/lock"
	flock 9 || exit 1
fi

generic_steering || exit $?
case "$mode" in
	0|1|2) ;;
	*) exit 0 ;;
esac
# Also respect legacy smp.sh installations on upgraded devices.
if [ -x /sbin/smp.sh ] || pidof irqbalance >/dev/null; then
	exit 0
fi

irq_plan | while read -r irq key cpu; do
	apply_irq "$irq" "$key" "$cpu"
done
