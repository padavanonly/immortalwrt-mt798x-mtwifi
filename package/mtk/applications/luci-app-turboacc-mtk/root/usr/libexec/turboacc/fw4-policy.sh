#!/bin/sh

turboacc_fw4_state_path() {
	echo "${TURBOACC_FW4_POLICY_STATE:-/var/run/turboacc-fw4-policy}"
}

turboacc_fw4_same_values() {
	[ "$1" = "$5" ] && [ "$2" = "$6" ] &&
		[ "$3" = "$7" ] && [ "$4" = "$8" ]
}

turboacc_fw4_read_committed() {
	local uci_bin="${TURBOACC_UCI:-uci}"
	local pending value

	pending="$("$uci_bin" -q changes firewall 2>/dev/null)" || return 1
	[ -z "$pending" ] || return 2

	TURBOACC_FW4_CUR_SW="$("$uci_bin" -q get 'firewall.@defaults[0].flow_offloading' 2>/dev/null)" || TURBOACC_FW4_CUR_SW=0
	TURBOACC_FW4_CUR_HW="$("$uci_bin" -q get 'firewall.@defaults[0].flow_offloading_hw' 2>/dev/null)" || TURBOACC_FW4_CUR_HW=0
	TURBOACC_FW4_CUR_FC="$("$uci_bin" -q get 'firewall.@defaults[0].fullcone' 2>/dev/null)" || TURBOACC_FW4_CUR_FC=0
	TURBOACC_FW4_CUR_FC6="$("$uci_bin" -q get 'firewall.@defaults[0].fullcone6' 2>/dev/null)" || TURBOACC_FW4_CUR_FC6=0

	for value in "$TURBOACC_FW4_CUR_SW" "$TURBOACC_FW4_CUR_HW" \
		"$TURBOACC_FW4_CUR_FC" "$TURBOACC_FW4_CUR_FC6"; do
		case "$value" in
			0|1) ;;
			*) return 1 ;;
		esac
	done
	return 0
}

turboacc_fw4_load_state() {
	local state_file key value seen=" " legacy=0 count=0 prior_seen=0
	state_file="$(turboacc_fw4_state_path)"
	[ -r "$state_file" ] || return 1

	TURBOACC_FW4_STATE_VERSION=
	TURBOACC_FW4_STATE_PHASE=
	TURBOACC_FW4_STATE_OPERATION=
	TURBOACC_FW4_STATE_SW=
	TURBOACC_FW4_STATE_HW=
	TURBOACC_FW4_STATE_FC=
	TURBOACC_FW4_STATE_FC6=
	TURBOACC_FW4_INTENT_SW=
	TURBOACC_FW4_INTENT_FC=
	TURBOACC_FW4_INTENT_FC6=
	TURBOACC_FW4_MANAGED_SW=
	TURBOACC_FW4_MANAGED_HW=
	TURBOACC_FW4_MANAGED_FC=
	TURBOACC_FW4_MANAGED_FC6=
	TURBOACC_FW4_BASE_SW=
	TURBOACC_FW4_BASE_HW=
	TURBOACC_FW4_BASE_FC=
	TURBOACC_FW4_BASE_FC6=
	TURBOACC_FW4_PRIOR_MANAGED_SW=
	TURBOACC_FW4_PRIOR_MANAGED_HW=
	TURBOACC_FW4_PRIOR_MANAGED_FC=
	TURBOACC_FW4_PRIOR_MANAGED_FC6=
	while IFS='=' read -r key value; do
		case "$seen" in *" $key "*) return 2 ;; esac
		seen="$seen$key "
		count=$((count + 1))
		case "$key" in
			applied_sw) legacy=1; TURBOACC_FW4_STATE_SW="$value" ;;
			applied_hw) legacy=1; TURBOACC_FW4_STATE_HW="$value" ;;
			applied_fc) legacy=1; TURBOACC_FW4_STATE_FC="$value" ;;
			applied_fc6) legacy=1; TURBOACC_FW4_STATE_FC6="$value" ;;
			version) TURBOACC_FW4_STATE_VERSION="$value" ;;
			phase) TURBOACC_FW4_STATE_PHASE="$value" ;;
			operation) TURBOACC_FW4_STATE_OPERATION="$value" ;;
			sw) TURBOACC_FW4_STATE_SW="$value" ;;
			hw) TURBOACC_FW4_STATE_HW="$value" ;;
			fc) TURBOACC_FW4_STATE_FC="$value" ;;
			fc6) TURBOACC_FW4_STATE_FC6="$value" ;;
			intent_sw) TURBOACC_FW4_INTENT_SW="$value" ;;
			intent_fc) TURBOACC_FW4_INTENT_FC="$value" ;;
			intent_fc6) TURBOACC_FW4_INTENT_FC6="$value" ;;
			managed_sw) TURBOACC_FW4_MANAGED_SW="$value" ;;
			managed_hw) TURBOACC_FW4_MANAGED_HW="$value" ;;
			managed_fc) TURBOACC_FW4_MANAGED_FC="$value" ;;
			managed_fc6) TURBOACC_FW4_MANAGED_FC6="$value" ;;
			base_sw) TURBOACC_FW4_BASE_SW="$value" ;;
			base_hw) TURBOACC_FW4_BASE_HW="$value" ;;
			base_fc) TURBOACC_FW4_BASE_FC="$value" ;;
			base_fc6) TURBOACC_FW4_BASE_FC6="$value" ;;
			prior_managed_sw) prior_seen=1; TURBOACC_FW4_PRIOR_MANAGED_SW="$value" ;;
			prior_managed_hw) prior_seen=1; TURBOACC_FW4_PRIOR_MANAGED_HW="$value" ;;
			prior_managed_fc) prior_seen=1; TURBOACC_FW4_PRIOR_MANAGED_FC="$value" ;;
			prior_managed_fc6) prior_seen=1; TURBOACC_FW4_PRIOR_MANAGED_FC6="$value" ;;
			*) return 2 ;;
		esac
	done <"$state_file"

	# In-place package upgrade with a v1 snapshot in /var/run.
	if [ "$legacy" = 1 ]; then
		[ "$count" = 4 ] || return 2
		case "$seen" in *" sw "*|*" hw "*|*" fc "*|*" fc6 "*) return 2 ;; esac
		TURBOACC_FW4_STATE_VERSION=3
		TURBOACC_FW4_STATE_PHASE=reloaded
		TURBOACC_FW4_STATE_OPERATION=apply
		TURBOACC_FW4_MANAGED_SW=0
		TURBOACC_FW4_BASE_SW="$TURBOACC_FW4_STATE_SW"
		TURBOACC_FW4_INTENT_SW="$TURBOACC_FW4_STATE_SW"
		TURBOACC_FW4_MANAGED_HW=0
		TURBOACC_FW4_BASE_HW="$TURBOACC_FW4_STATE_HW"
		TURBOACC_FW4_MANAGED_FC=0
		TURBOACC_FW4_BASE_FC="$TURBOACC_FW4_STATE_FC"
		TURBOACC_FW4_INTENT_FC="$TURBOACC_FW4_STATE_FC"
		TURBOACC_FW4_MANAGED_FC6=0
		TURBOACC_FW4_BASE_FC6="$TURBOACC_FW4_STATE_FC6"
		TURBOACC_FW4_INTENT_FC6="$TURBOACC_FW4_STATE_FC6"
		TURBOACC_FW4_PRIOR_MANAGED_SW=0
		TURBOACC_FW4_PRIOR_MANAGED_HW=0
		TURBOACC_FW4_PRIOR_MANAGED_FC=0
		TURBOACC_FW4_PRIOR_MANAGED_FC6=0
		prior_seen=1
	fi
	case "$TURBOACC_FW4_STATE_VERSION" in
		2) [ "$prior_seen" = 0 ] || return 2 ;;
		3) [ "$prior_seen" = 1 ] || return 2 ;;
		*) return 2 ;;
	esac
	if [ "$TURBOACC_FW4_STATE_VERSION" = 2 ]; then
		if [ "$TURBOACC_FW4_STATE_PHASE" = prepared ]; then
			TURBOACC_FW4_PRIOR_MANAGED_SW=0
			TURBOACC_FW4_PRIOR_MANAGED_HW=0
			TURBOACC_FW4_PRIOR_MANAGED_FC=0
			TURBOACC_FW4_PRIOR_MANAGED_FC6=0
		else
			TURBOACC_FW4_PRIOR_MANAGED_SW="$TURBOACC_FW4_MANAGED_SW"
			TURBOACC_FW4_PRIOR_MANAGED_HW="$TURBOACC_FW4_MANAGED_HW"
			TURBOACC_FW4_PRIOR_MANAGED_FC="$TURBOACC_FW4_MANAGED_FC"
			TURBOACC_FW4_PRIOR_MANAGED_FC6="$TURBOACC_FW4_MANAGED_FC6"
		fi
	fi
	case "$TURBOACC_FW4_STATE_PHASE" in
		prepared|committed|reloaded) ;;
		*) return 2 ;;
	esac
	case "$TURBOACC_FW4_STATE_OPERATION" in
		apply|stop) ;;
		*) return 2 ;;
	esac
	for value in "$TURBOACC_FW4_STATE_SW" "$TURBOACC_FW4_STATE_HW" \
		"$TURBOACC_FW4_STATE_FC" "$TURBOACC_FW4_STATE_FC6" \
		"$TURBOACC_FW4_INTENT_SW" "$TURBOACC_FW4_INTENT_FC" \
		"$TURBOACC_FW4_INTENT_FC6" "$TURBOACC_FW4_MANAGED_SW" \
		"$TURBOACC_FW4_MANAGED_HW" "$TURBOACC_FW4_MANAGED_FC" \
		"$TURBOACC_FW4_MANAGED_FC6" "$TURBOACC_FW4_BASE_SW" \
		"$TURBOACC_FW4_BASE_HW" "$TURBOACC_FW4_BASE_FC" \
		"$TURBOACC_FW4_BASE_FC6" "$TURBOACC_FW4_PRIOR_MANAGED_SW" \
		"$TURBOACC_FW4_PRIOR_MANAGED_HW" "$TURBOACC_FW4_PRIOR_MANAGED_FC" \
		"$TURBOACC_FW4_PRIOR_MANAGED_FC6"; do
		case "$value" in
			0|1) ;;
			*) return 2 ;;
		esac
	done
	return 0
}

turboacc_fw4_write_state() {
	local phase="$1" operation="$2"
	local state_sw="$3" state_hw="$4" state_fc="$5" state_fc6="$6"
	local intent_sw="$7" intent_fc="$8" intent_fc6="$9"
	shift 9
	local managed_sw="$1" managed_hw="$2" managed_fc="$3" managed_fc6="$4"
	shift 4
	local base_sw="$1" base_hw="$2" base_fc="$3" base_fc6="$4"
	local state_file tmp

	state_file="$(turboacc_fw4_state_path)"
	mkdir -p "${state_file%/*}" || return 1
	tmp="$(mktemp "${state_file}.tmp.XXXXXX")" || return 1
	if ! (umask 077
		cat >"$tmp" <<EOF_STATE
version=3
phase=$phase
operation=$operation
sw=$state_sw
hw=$state_hw
fc=$state_fc
fc6=$state_fc6
intent_sw=$intent_sw
intent_fc=$intent_fc
intent_fc6=$intent_fc6
managed_sw=$managed_sw
managed_hw=$managed_hw
managed_fc=$managed_fc
managed_fc6=$managed_fc6
base_sw=$base_sw
base_hw=$base_hw
base_fc=$base_fc
base_fc6=$base_fc6
prior_managed_sw=$TURBOACC_FW4_PRIOR_MANAGED_SW
prior_managed_hw=$TURBOACC_FW4_PRIOR_MANAGED_HW
prior_managed_fc=$TURBOACC_FW4_PRIOR_MANAGED_FC
prior_managed_fc6=$TURBOACC_FW4_PRIOR_MANAGED_FC6
EOF_STATE
	); then
		rm -f "$tmp"
		return 1
	fi
	mv -f "$tmp" "$state_file"
}

turboacc_fw4_state_matches_current() {
	turboacc_fw4_same_values \
		"$TURBOACC_FW4_CUR_SW" "$TURBOACC_FW4_CUR_HW" \
		"$TURBOACC_FW4_CUR_FC" "$TURBOACC_FW4_CUR_FC6" \
		"$TURBOACC_FW4_STATE_SW" "$TURBOACC_FW4_STATE_HW" \
		"$TURBOACC_FW4_STATE_FC" "$TURBOACC_FW4_STATE_FC6"
}

turboacc_fw4_state_matches_base() {
	turboacc_fw4_same_values \
		"$TURBOACC_FW4_CUR_SW" "$TURBOACC_FW4_CUR_HW" \
		"$TURBOACC_FW4_CUR_FC" "$TURBOACC_FW4_CUR_FC6" \
		"$TURBOACC_FW4_BASE_SW" "$TURBOACC_FW4_BASE_HW" \
		"$TURBOACC_FW4_BASE_FC" "$TURBOACC_FW4_BASE_FC6"
}

turboacc_fw4_decide_field() {
	local current="$1" previous="$2" previous_intent="$3"
	local previous_managed="$4" desired="$5"

	if [ "$desired" != "$previous_intent" ]; then
		printf '%s %s\n' "$desired" 1
	elif [ "$current" != "$previous" ]; then
		printf '%s %s\n' "$current" 0
	elif [ "$previous_managed" = 1 ]; then
		printf '%s %s\n' "$desired" 1
	else
		printf '%s %s\n' "$current" 0
	fi
}

# A failed pre-commit stop has not cleared our values. Compare against
# the recorded baseline, so the next start does not replay the stop.
turboacc_fw4_recover_prepared() {
	TURBOACC_FW4_RECOVERED_BASE=0
	[ "$TURBOACC_FW4_STATE_PHASE" = prepared ] || return 0
	if turboacc_fw4_state_matches_base; then
		# Older v3 snapshots may still carry prior ownership after a
		# field was relinquished. Never revive it from that stale bit.
		[ "$TURBOACC_FW4_MANAGED_SW" = 1 ] || TURBOACC_FW4_PRIOR_MANAGED_SW=0
		[ "$TURBOACC_FW4_MANAGED_HW" = 1 ] || TURBOACC_FW4_PRIOR_MANAGED_HW=0
		[ "$TURBOACC_FW4_MANAGED_FC" = 1 ] || TURBOACC_FW4_PRIOR_MANAGED_FC=0
		[ "$TURBOACC_FW4_MANAGED_FC6" = 1 ] || TURBOACC_FW4_PRIOR_MANAGED_FC6=0
		TURBOACC_FW4_STATE_SW="$TURBOACC_FW4_BASE_SW"
		TURBOACC_FW4_STATE_HW="$TURBOACC_FW4_BASE_HW"
		TURBOACC_FW4_STATE_FC="$TURBOACC_FW4_BASE_FC"
		TURBOACC_FW4_STATE_FC6="$TURBOACC_FW4_BASE_FC6"
		TURBOACC_FW4_MANAGED_SW="$TURBOACC_FW4_PRIOR_MANAGED_SW"
		TURBOACC_FW4_MANAGED_HW="$TURBOACC_FW4_PRIOR_MANAGED_HW"
		TURBOACC_FW4_MANAGED_FC="$TURBOACC_FW4_PRIOR_MANAGED_FC"
		TURBOACC_FW4_MANAGED_FC6="$TURBOACC_FW4_PRIOR_MANAGED_FC6"
		TURBOACC_FW4_RECOVERED_BASE=1
		return 0
	fi
	if turboacc_fw4_state_matches_current; then
		# The commit may have raced the final phase write. Keep the observed
		# value and decline ownership for fields changed by this uncertain step.
		[ "$TURBOACC_FW4_STATE_SW" = "$TURBOACC_FW4_BASE_SW" ] || TURBOACC_FW4_MANAGED_SW=0
		[ "$TURBOACC_FW4_STATE_HW" = "$TURBOACC_FW4_BASE_HW" ] || TURBOACC_FW4_MANAGED_HW=0
		[ "$TURBOACC_FW4_STATE_FC" = "$TURBOACC_FW4_BASE_FC" ] || TURBOACC_FW4_MANAGED_FC=0
		[ "$TURBOACC_FW4_STATE_FC6" = "$TURBOACC_FW4_BASE_FC6" ] || TURBOACC_FW4_MANAGED_FC6=0
		return 0
	fi
	turboacc_error "fw4 defaults changed during a pending TurboACC transaction"
	return 1
}

turboacc_fw4_apply_policy() {
	local want_sw="$1" want_fc="$2" want_fc6="$3"
	local force_reload="${4:-0}" ret phase=prepared
	local state_sw="$want_sw" state_hw=0 state_fc="$want_fc" state_fc6="$want_fc6"
	local intent_sw="$want_sw" intent_fc="$want_fc" intent_fc6="$want_fc6"
	local managed_sw=0 managed_hw=0 managed_fc=0 managed_fc6=0
	local base_sw base_hw base_fc base_fc6 decision
	local pending_managed_sw pending_managed_hw pending_managed_fc pending_managed_fc6

	turboacc_fw4_read_committed || {
		turboacc_error "cannot inspect committed fw4 defaults or firewall has staged changes"
		return 1
	}
	base_sw="$TURBOACC_FW4_CUR_SW"
	base_hw="$TURBOACC_FW4_CUR_HW"
	base_fc="$TURBOACC_FW4_CUR_FC"
	base_fc6="$TURBOACC_FW4_CUR_FC6"
	TURBOACC_FW4_PRIOR_MANAGED_SW=0
	TURBOACC_FW4_PRIOR_MANAGED_HW=0
	TURBOACC_FW4_PRIOR_MANAGED_FC=0
	TURBOACC_FW4_PRIOR_MANAGED_FC6=0
	[ "$base_sw" = "$want_sw" ] || managed_sw=1
	[ "$base_hw" = 0 ] || managed_hw=1
	[ "$base_fc" = "$want_fc" ] || managed_fc=1
	[ "$base_fc6" = "$want_fc6" ] || managed_fc6=1

	if turboacc_fw4_load_state; then
		pending_managed_sw="$TURBOACC_FW4_MANAGED_SW"
		pending_managed_hw="$TURBOACC_FW4_MANAGED_HW"
		pending_managed_fc="$TURBOACC_FW4_MANAGED_FC"
		pending_managed_fc6="$TURBOACC_FW4_MANAGED_FC6"
		turboacc_fw4_recover_prepared || return 1
		# Carry prior ownership forward only while the committed field still
		# matches the state that TurboACC last published.
		TURBOACC_FW4_PRIOR_MANAGED_SW="$TURBOACC_FW4_MANAGED_SW"
		TURBOACC_FW4_PRIOR_MANAGED_HW="$TURBOACC_FW4_MANAGED_HW"
		TURBOACC_FW4_PRIOR_MANAGED_FC="$TURBOACC_FW4_MANAGED_FC"
		TURBOACC_FW4_PRIOR_MANAGED_FC6="$TURBOACC_FW4_MANAGED_FC6"
		[ "$TURBOACC_FW4_CUR_SW" = "$TURBOACC_FW4_STATE_SW" ] || TURBOACC_FW4_PRIOR_MANAGED_SW=0
		[ "$TURBOACC_FW4_CUR_HW" = "$TURBOACC_FW4_STATE_HW" ] || TURBOACC_FW4_PRIOR_MANAGED_HW=0
		[ "$TURBOACC_FW4_CUR_FC" = "$TURBOACC_FW4_STATE_FC" ] || TURBOACC_FW4_PRIOR_MANAGED_FC=0
		[ "$TURBOACC_FW4_CUR_FC6" = "$TURBOACC_FW4_STATE_FC6" ] || TURBOACC_FW4_PRIOR_MANAGED_FC6=0
		if [ "$TURBOACC_FW4_RECOVERED_BASE" = 1 ] && \
		   [ "$TURBOACC_FW4_STATE_OPERATION" = apply ]; then
			# Retry only fields the failed transaction still owned. An external
			# takeover is represented by a zero in its prepared managed fields.
			TURBOACC_FW4_MANAGED_SW="$pending_managed_sw"
			TURBOACC_FW4_MANAGED_HW="$pending_managed_hw"
			TURBOACC_FW4_MANAGED_FC="$pending_managed_fc"
			TURBOACC_FW4_MANAGED_FC6="$pending_managed_fc6"
		fi
		if ! turboacc_fw4_state_matches_current && \
		   [ "$TURBOACC_FW4_STATE_PHASE" != prepared ] && \
		   [ "$TURBOACC_FW4_STATE_OPERATION" != stop ] && \
		   [ "$want_sw" = "$TURBOACC_FW4_INTENT_SW" ] && \
		   [ "$want_fc" = "$TURBOACC_FW4_INTENT_FC" ] && \
		   [ "$want_fc6" = "$TURBOACC_FW4_INTENT_FC6" ]; then
			turboacc_error "fw4 defaults changed outside TurboACC; preserving the committed policy"
			return 1
		fi
		decision="$(turboacc_fw4_decide_field "$TURBOACC_FW4_CUR_SW" \
			"$TURBOACC_FW4_STATE_SW" "$TURBOACC_FW4_INTENT_SW" \
			"$TURBOACC_FW4_MANAGED_SW" "$want_sw")"
		set -- $decision; state_sw="$1"; managed_sw="$2"
		decision="$(turboacc_fw4_decide_field "$TURBOACC_FW4_CUR_HW" \
			"$TURBOACC_FW4_STATE_HW" 0 "$TURBOACC_FW4_MANAGED_HW" 0)"
		set -- $decision; state_hw="$1"; managed_hw="$2"
		decision="$(turboacc_fw4_decide_field "$TURBOACC_FW4_CUR_FC" \
			"$TURBOACC_FW4_STATE_FC" "$TURBOACC_FW4_INTENT_FC" \
			"$TURBOACC_FW4_MANAGED_FC" "$want_fc")"
		set -- $decision; state_fc="$1"; managed_fc="$2"
		decision="$(turboacc_fw4_decide_field "$TURBOACC_FW4_CUR_FC6" \
			"$TURBOACC_FW4_STATE_FC6" "$TURBOACC_FW4_INTENT_FC6" \
			"$TURBOACC_FW4_MANAGED_FC6" "$want_fc6")"
		set -- $decision; state_fc6="$1"; managed_fc6="$2"
	else
		ret=$?
		[ "$ret" -eq 1 ] || {
			turboacc_error "invalid TurboACC fw4 ownership snapshot"
			return 1
		}
	fi

	turboacc_fw4_write_state prepared apply \
		"$state_sw" "$state_hw" "$state_fc" "$state_fc6" \
		"$intent_sw" "$intent_fc" "$intent_fc6" \
		"$managed_sw" "$managed_hw" "$managed_fc" "$managed_fc6" \
		"$base_sw" "$base_hw" "$base_fc" "$base_fc6" || {
		turboacc_error "cannot record pending TurboACC fw4 policy"
		return 1
	}

	if sync_fw4_defaults "$state_sw" "$state_fc" "$state_fc6" "$force_reload" "$state_hw"; then
		phase=reloaded
		ret=0
	else
		ret=$?
		[ "${TURBOACC_FW4_SYNC_PHASE:-prepared}" = committed ] && phase=committed
	fi
	turboacc_fw4_write_state "$phase" apply \
		"$state_sw" "$state_hw" "$state_fc" "$state_fc6" \
		"$intent_sw" "$intent_fc" "$intent_fc6" \
		"$managed_sw" "$managed_hw" "$managed_fc" "$managed_fc6" \
		"$base_sw" "$base_hw" "$base_fc" "$base_fc6" || {
		turboacc_error "cannot record TurboACC fw4 policy state"
		return 1
	}
	return "$ret"
}

turboacc_fw4_stop_policy() {
	local ret=0 phase=prepared
	local state_sw=0 state_hw=0 state_fc=0 state_fc6=0
	local managed_sw managed_hw managed_fc managed_fc6
	local base_sw base_hw base_fc base_fc6

	turboacc_fw4_load_state || ret=$?
	[ "$ret" -eq 1 ] && return 0
	[ "$ret" -eq 0 ] || {
		turboacc_error "invalid TurboACC fw4 ownership snapshot"
		return 1
	}
	turboacc_fw4_read_committed || {
		turboacc_error "cannot inspect committed fw4 defaults or firewall has staged changes"
		return 1
	}
	base_sw="$TURBOACC_FW4_CUR_SW"
	base_hw="$TURBOACC_FW4_CUR_HW"
	base_fc="$TURBOACC_FW4_CUR_FC"
	base_fc6="$TURBOACC_FW4_CUR_FC6"
	turboacc_fw4_recover_prepared || return 1
	managed_sw="$TURBOACC_FW4_MANAGED_SW"
	managed_hw="$TURBOACC_FW4_MANAGED_HW"
	managed_fc="$TURBOACC_FW4_MANAGED_FC"
	managed_fc6="$TURBOACC_FW4_MANAGED_FC6"
	if [ "$TURBOACC_FW4_CUR_SW" != "$TURBOACC_FW4_STATE_SW" ]; then
		managed_sw=0
		state_sw="$TURBOACC_FW4_CUR_SW"
	fi
	if [ "$TURBOACC_FW4_CUR_HW" != "$TURBOACC_FW4_STATE_HW" ]; then
		managed_hw=0
		state_hw="$TURBOACC_FW4_CUR_HW"
	fi
	if [ "$TURBOACC_FW4_CUR_FC" != "$TURBOACC_FW4_STATE_FC" ]; then
		managed_fc=0
		state_fc="$TURBOACC_FW4_CUR_FC"
	fi
	if [ "$TURBOACC_FW4_CUR_FC6" != "$TURBOACC_FW4_STATE_FC6" ]; then
		managed_fc6=0
		state_fc6="$TURBOACC_FW4_CUR_FC6"
	fi
	[ "$managed_sw" = 1 ] || state_sw="$TURBOACC_FW4_CUR_SW"
	[ "$managed_hw" = 1 ] || state_hw="$TURBOACC_FW4_CUR_HW"
	[ "$managed_fc" = 1 ] || state_fc="$TURBOACC_FW4_CUR_FC"
	[ "$managed_fc6" = 1 ] || state_fc6="$TURBOACC_FW4_CUR_FC6"

	# The prepared stop snapshot must not restore ownership relinquished above.
	TURBOACC_FW4_PRIOR_MANAGED_SW="$managed_sw"
	TURBOACC_FW4_PRIOR_MANAGED_HW="$managed_hw"
	TURBOACC_FW4_PRIOR_MANAGED_FC="$managed_fc"
	TURBOACC_FW4_PRIOR_MANAGED_FC6="$managed_fc6"
	turboacc_fw4_write_state prepared stop \
		"$state_sw" "$state_hw" "$state_fc" "$state_fc6" \
		"$TURBOACC_FW4_INTENT_SW" "$TURBOACC_FW4_INTENT_FC" "$TURBOACC_FW4_INTENT_FC6" \
		"$managed_sw" "$managed_hw" "$managed_fc" "$managed_fc6" \
		"$base_sw" "$base_hw" "$base_fc" "$base_fc6" || {
		turboacc_error "cannot record TurboACC fw4 stop state"
		return 1
	}

	if sync_fw4_defaults "$state_sw" "$state_fc" "$state_fc6" 0 "$state_hw" 0; then
		phase=reloaded
		ret=0
	else
		ret=$?
		[ "${TURBOACC_FW4_SYNC_PHASE:-prepared}" = committed ] && phase=committed
	fi
	turboacc_fw4_write_state "$phase" stop \
		"$state_sw" "$state_hw" "$state_fc" "$state_fc6" \
		"$TURBOACC_FW4_INTENT_SW" "$TURBOACC_FW4_INTENT_FC" "$TURBOACC_FW4_INTENT_FC6" \
		"$managed_sw" "$managed_hw" "$managed_fc" "$managed_fc6" \
		"$base_sw" "$base_hw" "$base_fc" "$base_fc6" || {
		turboacc_error "cannot record TurboACC fw4 stop result"
		return 1
	}
	return "$ret"
}

turboacc_fw4_firstboot_defaults() {
	local want_sw="$1" want_fc="$2" want_fc6="$3"
	local uci_bin="${TURBOACC_UCI:-uci}" delta_dir pending
	local changed=0
	local key value cur_include
	local init_sw=0 init_hw=0 init_fc=0 init_fc6=0
	local init_include_section=0 init_include_type=0 init_include_path=0 init_include_fw4=0

	delta_dir="$(mktemp -d "${TURBOACC_UCI_TMPDIR:-/tmp}/turboacc-uci-defaults.XXXXXX")" || return 1
	pending="$("$uci_bin" -q changes firewall 2>/dev/null)" || {
		rm -rf "$delta_dir"
		return 1
	}
	if [ -n "$pending" ]; then
		rm -rf "$delta_dir"
		return 2
	fi
	if ! "$uci_bin" -q -t "$delta_dir" get 'firewall.@defaults[0]' >/dev/null 2>&1; then
		rm -rf "$delta_dir"
		return 1
	fi
	for key in flow_offloading flow_offloading_hw fullcone fullcone6; do
		if "$uci_bin" -q -t "$delta_dir" get "firewall.@defaults[0].$key" >/dev/null 2>&1; then
			continue
		fi
		case "$key" in
			flow_offloading) value="$want_sw"; init_sw=1 ;;
			flow_offloading_hw) value=0; init_hw=1 ;;
			fullcone) value="$want_fc"; init_fc=1 ;;
			fullcone6) value="$want_fc6"; init_fc6=1 ;;
		esac
		"$uci_bin" -q -t "$delta_dir" set "firewall.@defaults[0].$key=$value" || {
			rm -rf "$delta_dir"
			return 1
		}
		changed=1
	done

	cur_include="$("$uci_bin" -q -t "$delta_dir" get firewall.turboacc_vpn_ft 2>/dev/null)" || cur_include=
	if [ -n "$cur_include" ] && [ "$cur_include" != include ]; then
		rm -rf "$delta_dir"
		return 1
	fi
	if [ -z "$cur_include" ]; then
		init_include_section=1
		"$uci_bin" -q -t "$delta_dir" set firewall.turboacc_vpn_ft=include || {
			rm -rf "$delta_dir"
			return 1
		}
		changed=1
	fi
	for key in type path fw4_compatible; do
		case "$key" in
			type) value=script ;;
			path) value=/usr/libexec/turboacc/fw4-vpn-sync.sh ;;
			fw4_compatible) value=1 ;;
		esac
		if ! "$uci_bin" -q -t "$delta_dir" get "firewall.turboacc_vpn_ft.$key" >/dev/null 2>&1; then
			case "$key" in
				type) init_include_type=1 ;;
				path) init_include_path=1 ;;
				fw4_compatible) init_include_fw4=1 ;;
			esac
			"$uci_bin" -q -t "$delta_dir" set "firewall.turboacc_vpn_ft.$key=$value" || {
				rm -rf "$delta_dir"
				return 1
			}
			changed=1
		fi
	done

	if [ "$changed" -eq 1 ]; then
		pending="$("$uci_bin" -q changes firewall 2>/dev/null)" || {
			rm -rf "$delta_dir"
			return 1
		}
		if [ -n "$pending" ]; then
			rm -rf "$delta_dir"
			return 2
		fi
		# Do not apply firstboot defaults over a value another process added
		# after our initial read.
		for key in flow_offloading flow_offloading_hw fullcone fullcone6; do
			case "$key" in
				flow_offloading) value="$init_sw" ;;
				flow_offloading_hw) value="$init_hw" ;;
				fullcone) value="$init_fc" ;;
				fullcone6) value="$init_fc6" ;;
			esac
			if [ "$value" = 1 ] && \
			   "$uci_bin" -q get "firewall.@defaults[0].$key" >/dev/null 2>&1; then
				rm -rf "$delta_dir"
				return 2
			fi
		done
		if [ "$init_include_section" = 1 ] && \
		   "$uci_bin" -q get firewall.turboacc_vpn_ft >/dev/null 2>&1; then
			rm -rf "$delta_dir"
			return 2
		fi
		for key in type path fw4_compatible; do
			case "$key" in
				type) value="$init_include_type" ;;
				path) value="$init_include_path" ;;
				fw4_compatible) value="$init_include_fw4" ;;
			esac
			if [ "$value" = 1 ] && \
			   "$uci_bin" -q get "firewall.turboacc_vpn_ft.$key" >/dev/null 2>&1; then
				rm -rf "$delta_dir"
				return 2
			fi
		done
		if ! "$uci_bin" -q -t "$delta_dir" commit firewall; then
			rm -rf "$delta_dir"
			return 1
		fi
	fi
	rm -rf "$delta_dir"
}

# Read back the fw4 rules once per successful service apply. Module presence
# and a successful reload do not establish which rules fw4 actually emitted.
turboacc_fw4_fullcone_zone_plan() {
	local uci_bin="${TURBOACC_UCI:-uci}"
	local fc="$1" fc6="$2" config_dump
	config_dump="$("$uci_bin" -q show firewall 2>/dev/null)" || return 1
	printf '%s\n' "$config_dump" | awk -F= -v fc="$fc" -v fc6="$fc6" '
	function truth(v) { return v == "1" || v == "on" || v == "true" || v == "yes" }
	function falsy(v) { return v == "0" || v == "off" || v == "false" || v == "no" }
	{
		key=$1; value=substr($0, index($0, "=") + 1)
		sub(/^firewall\./, "", key)
		dot=match(key, /\.[^.]+$/)
		quote=sprintf("%c", 39)
		if (!dot) {
			if (substr(value, 1, 1) == quote && substr(value, length(value), 1) == quote)
				value=substr(value, 2, length(value) - 2)
			type[key]=value
			next
		}
		field=substr(key, RSTART + 1)
		section=substr(key, 1, RSTART - 1)
		if (substr(value, 1, 1) == quote && substr(value, length(value), 1) == quote)
			value=substr(value, 2, length(value) - 2)
		config[section SUBSEP field]=value
		if (field == "name") name_by_sec[section]=value
	}
	END {
		for (section in name_by_sec) {
			if (type[section] != "zone") continue
			if ((section SUBSEP "enabled") in config && falsy(config[section SUBSEP "enabled"]))
				continue
			name=name_by_sec[section]
			if (!name) continue
			v4=(fc == "1" && truth(config[section SUBSEP "masq"])) ? 1 : 0
			v6=(fc6 == "1" && truth(config[section SUBSEP "masq6"])) ? 1 : 0
			seen[name]=1
			v4_map[name]=(v4_map[name] || v4) ? 1 : 0
			v6_map[name]=(v6_map[name] || v6) ? 1 : 0
		}
		for (name in seen)
			printf "%s %d %d\n", name, v4_map[name], v6_map[name]
	}'
}

turboacc_fw4_state_zone_jumps() {
	local state_file="${TURBOACC_FW4_STATE_FILE:-/var/run/fw4.state}"
	local ucode_bin="${TURBOACC_UCODE:-ucode}"

	[ -r "$state_file" ] || return 1
	command -v "$ucode_bin" >/dev/null 2>&1 || return 1
	TURBOACC_FW4_STATE_PATH="$state_file" "$ucode_bin" -e '
import * as fs from "fs";
let p = getenv("TURBOACC_FW4_STATE_PATH");
if (!p) exit(1);
let raw = fs.readfile(p);
if (raw == null) exit(1);
let st = json(raw);
if (type(st) != "object" || type(st.zones) != "array") exit(1);
for (let z in st.zones) {
	if (type(z) != "object" || type(z.name) != "string" || !z.name)
		continue;
	if (type(z.match_rules) != "array") exit(1);
	let need4 = 0, need6 = 0;
	for (let r in z.match_rules) {
		if (type(r) != "object") exit(1);
		if (r.family === 0) {
			need4 = 1;
			need6 = 1;
		} else if (r.family === 4) {
			need4 = 1;
		} else if (r.family === 6) {
			need6 = 1;
		} else {
			exit(1);
		}
	}
	print(sprintf("%s %d %d\n", z.name, need4, need6));
}
' 2>/dev/null
}

# Verify the exact fw4 zone chains, family expressions and base-chain jumps.
# This confirms ruleset structure. It does not assert packet hit or offload use.
turboacc_fw4_verify_rules() {
	local nft_bin="${TURBOACC_NFT:-nft}"
	local zone_plan zone_jumps

	if ! turboacc_fw4_read_committed; then
		echo unknown
		return
	fi
	zone_plan="$(turboacc_fw4_fullcone_zone_plan "$TURBOACC_FW4_CUR_FC" "$TURBOACC_FW4_CUR_FC6")" || {
		echo unknown
		return
	}
	zone_jumps="$(turboacc_fw4_state_zone_jumps)" || {
		echo unknown
		return
	}
	{
		"$nft_bin" -t list table inet fw4 2>/dev/null && echo __turboacc_read_ok__
	} | awk -v hw="$TURBOACC_FW4_CUR_HW" -v sw="$TURBOACC_FW4_CUR_SW" \
		-v zones="$zone_plan" -v zone_jumps="$zone_jumps" '
	function has_word(line, word) {
		return line ~ ("(^|[^[:alnum:]_])" word "([^[:alnum:]_]|$)")
	}
	function has_jump_target(line, target, toks, nt, k) {
		nt=split(line, toks, /[[:space:];]+/)
		for (k=1; k<nt; k++)
			if (toks[k] == "jump" && toks[k+1] == target)
				return 1
		return 0
	}
	function unquote(s, out, q, escaped, i, c) {
		out=""; q=""; escaped=0
		for (i=1; i<=length(s); i++) {
			c=substr(s, i, 1)
			if (q != "") {
				if (escaped) { escaped=0; out=out " "; continue }
				if (c == "\\") { escaped=1; continue }
				if (c == q) q=""
				continue
			}
			if (c == "\"" || c == sprintf("%c", 39)) {
				q=c
				out=out " "
				continue
			}
			out=out c
		}
		return out
	}
	function has_nfproto(line, family) {
		return line ~ ("(^|[[:space:]])meta[[:space:]]+nfproto[[:space:]]+" family "([[:space:];]|$)")
	}
	function has_nfproto_expr(line) {
		return line ~ /(^|[[:space:]])meta[[:space:]]+nfproto([[:space:]]|$)/
	}
	function has_ipv4_expr(line) {
		return line ~ /(^|[[:space:]])ip[[:space:]]+(saddr|daddr|protocol|length|ttl|version|dscp|ecn|id|ihl|frag-off|checksum|flags|option)([[:space:]]|$)/
	}
	function has_ipv6_expr(line) {
		return line ~ /(^|[[:space:]])ip6[[:space:]]+(saddr|daddr|nexthdr|hoplimit|length|flowlabel|priority|version|dscp|ecn)([[:space:]]|$)/
	}
	function jump_family(line, explicit, explicit4, explicit6, implicit4, implicit6) {
		explicit=has_nfproto_expr(line)
		explicit4=has_nfproto(line, "ipv4")
		explicit6=has_nfproto(line, "ipv6")
		implicit4=has_ipv4_expr(line)
		implicit6=has_ipv6_expr(line)
		if ((explicit4 && explicit6) || (implicit4 && implicit6)) return "ambiguous"
		if (explicit && !explicit4 && !explicit6) return "ambiguous"
		if (explicit4 && implicit6) return "ambiguous"
		if (explicit6 && implicit4) return "ambiguous"
		if (explicit4 || explicit6) return explicit4 ? "ipv4" : "ipv6"
		if (implicit4 || implicit6) return implicit4 ? "ipv4" : "ipv6"
		return "any"
	}
	BEGIN {
		n=split(zones, rows, "\n")
		if (zones == "") empty_plan=1
		for (i=1; i<=n; i++) {
			if (rows[i] == "") continue
			count=split(rows[i], f, /[[:space:]]+/)
			if (count != 3 || f[1] !~ /^[a-zA-Z_.][a-zA-Z0-9_.-]*$/ || f[2] !~ /^[01]$/ || f[3] !~ /^[01]$/) {
				bad_plan=1
				continue
			}
			zone[++nz]=f[1]
			expected4[nz]=f[2]
			expected6[nz]=f[3]
		}
		nj=split(zone_jumps, jrows, "\n")
		for (i=1; i<=nj; i++) {
			if (jrows[i] == "") continue
			jcount=split(jrows[i], jf, /[[:space:]]+/)
			if (jcount != 3 || jf[1] !~ /^[a-zA-Z_.][a-zA-Z0-9_.-]*$/ || jf[2] !~ /^[01]$/ || jf[3] !~ /^[01]$/) {
				bad_plan=1
				continue
			}
			state_seen[jf[1]]=1
			need_jump4[jf[1]]=(need_jump4[jf[1]] || jf[2]+0) ? 1 : 0
			need_jump6[jf[1]]=(need_jump6[jf[1]] || jf[3]+0) ? 1 : 0
		}
	}
	$1 == "__turboacc_read_ok__" { ok=1; next }
	$1 == "table" && $2 == "inet" && $3 == "fw4" { table=1 }
	$1 == "flowtable" && $2 == "ft" { ft=1; in_flowtable=1 }
	in_flowtable && $1 == "flags" && $2 ~ /^offload(;|$)/ { off=1 }
	$1 == "chain" {
		chain=$2
		gsub(/[{}]/, "", chain)
		chain_seen[chain]=1
	}
	{
		line=unquote($0)
		sub(/[[:space:]]+comment([[:space:]].*)?$/, "", line)
		if (chain == "forward" && line ~ /(^|[[:space:]])flow (add|offload) @ft([[:space:];]|$)/) flow_rule=1
		if (chain == "forward" && line ~ /type filter hook forward/) forward_hook=1
		if (chain == "dstnat" && line ~ /type nat hook prerouting/) dst_hook=1
		if (chain == "srcnat" && line ~ /type nat hook postrouting/) src_hook=1
		if (chain == "dstnat" || chain == "srcnat") {
			for (i=1; i<=nz; i++) {
				dc="dstnat_fullcone_" zone[i]
				sc="srcnat_" zone[i]
				if (chain == "dstnat" && has_jump_target(line, dc)) {
					family=jump_family(line)
					if (family == "ambiguous") ambiguous=1
					else if (family == "ipv4") dst_jump4[i]=1
					else if (family == "ipv6") dst_jump6[i]=1
					else dst_jump_any[i]=1
				}
				if (chain == "srcnat" && has_jump_target(line, sc)) {
					family=jump_family(line)
					if (family == "ambiguous") ambiguous=1
					else if (family == "ipv4") src_jump4[i]=1
					else if (family == "ipv6") src_jump6[i]=1
					else src_jump_any[i]=1
				}
			}
		}
		for (i=1; i<=nz; i++) {
			dc="dstnat_fullcone_" zone[i]
			sc="srcnat_" zone[i]
			if (chain == dc || chain == sc) {
				if (has_word(line, "fullcone")) {
					if (chain == dc && has_nfproto(line, "ipv4")) dst_rule4[i]=1
					else if (chain == dc && has_nfproto(line, "ipv6")) dst_rule6[i]=1
					else if (chain == sc && has_nfproto(line, "ipv4")) src_rule4[i]=1
					else if (chain == sc && has_nfproto(line, "ipv6")) src_rule6[i]=1
					else ambiguous=1
				}
			}
		}
		if ($1 == "}") { in_flowtable=0; chain="" }
	}
	END {
		if (!ok || !table || bad_plan || ambiguous || empty_plan || !nz) { print "unknown"; exit }
		degraded=0
		if (sw == 1 && !(ft && flow_rule && forward_hook)) degraded=1
		if (sw == 0 && (ft || flow_rule)) degraded=1
		if (hw != (off+0)) degraded=1
		if (nz && (!dst_hook || !src_hook)) degraded=1
		for (i=1; i<=nz; i++) {
			z=zone[i]
			if (!(z in state_seen)) { print "unknown"; exit }
			dc="dstnat_fullcone_" z
			sc="srcnat_" z
			if (expected4[i]) {
				if (!chain_seen[dc] || !chain_seen[sc] || !dst_rule4[i] || !src_rule4[i]) degraded=1
				if (need_jump4[z] && (!(dst_jump_any[i] || dst_jump4[i]) || !(src_jump_any[i] || src_jump4[i]))) degraded=1
			} else if (dst_rule4[i] || src_rule4[i]) degraded=1
			if (expected6[i]) {
				if (!chain_seen[dc] || !chain_seen[sc] || !dst_rule6[i] || !src_rule6[i]) degraded=1
				if (need_jump6[z] && (!(dst_jump_any[i] || dst_jump6[i]) || !(src_jump_any[i] || src_jump6[i]))) degraded=1
			} else if (dst_rule6[i] || src_rule6[i]) degraded=1
		}
		print degraded ? "degraded" : "verified"
	}'
}

turboacc_status_lock_path() {
	if [ -n "${TURBOACC_STATUS_LOCK:-}" ]; then
		printf '%s\n' "$TURBOACC_STATUS_LOCK"
	elif [ -n "${TURBOACC_STATUS_FILE:-}" ]; then
		printf '%s.lock\n' "$TURBOACC_STATUS_FILE"
	else
		printf '/var/lock/turboacc-status.lock\n'
	fi
}

_turboacc_status_parse_wait_secs() {
	local raw="$1" val=""

	case "$raw" in
	''|*[!0-9]*) printf '5\n'; return 0 ;;
	esac
	val="${raw#"${raw%%[!0]*}"}"
	[ -n "$val" ] || val="0"
	if [ "${#val}" -gt 9 ] || [ "$val" -gt 60 ]; then
		printf '60\n'
		return 0
	fi
	printf '%s\n' "$val"
}

_turboacc_status_flock_supports_wait() {
	local help=""

	help="$(flock --help 2>&1 || true)"
	case "$help" in
	*-w*)
		case "$help" in
		*-E*) return 0 ;;
		esac
		;;
	esac
	return 1
}

turboacc_with_status_lock() {
	local lock_file lock_dir wait_s i=0 rc=0 frc=0 crc=0
	lock_file="$(turboacc_status_lock_path)"
	lock_dir="$(dirname "$lock_file")"
	wait_s="$(_turboacc_status_parse_wait_secs "${TURBOACC_STATUS_LOCK_WAIT_SECS:-5}")"
	if command -v flock >/dev/null 2>&1 && \
	   mkdir -p "$lock_dir" 2>/dev/null && \
	   touch "$lock_file" 2>/dev/null && \
	   [ -w "$lock_file" ]; then
		if _turboacc_status_flock_supports_wait; then
			(
				{ command exec 9>"$lock_file"; } 2>/dev/null || exit 125
				frc=0
				if [ "$wait_s" -eq 0 ]; then
					flock -x -n 9 2>/dev/null || frc=$?
					if [ "$frc" -eq 0 ]; then
						crc=0
						"$@" || crc=$?
						case "$crc" in 124|125) exit 1 ;; esac
						exit "$crc"
					fi
					[ "$frc" -eq 1 ] && exit 124
					exit 125
				fi
				flock -x -w "$wait_s" -E 124 9 2>/dev/null || frc=$?
				if [ "$frc" -eq 0 ]; then
					crc=0
					"$@" || crc=$?
					case "$crc" in 124|125) exit 1 ;; esac
					exit "$crc"
				fi
				[ "$frc" -eq 124 ] && exit 124
				exit 125
			) || rc=$?
			if [ "$rc" -eq 125 ]; then
				logger -t turboacc "WARNING: failed acquiring status lock $lock_file"
				return 75
			fi
			if [ "$rc" -eq 124 ]; then
				logger -t turboacc "WARNING: status lock $lock_file busy after ${wait_s}s"
				return 75
			fi
			return "$rc"
		fi
		while [ "$i" -le "$wait_s" ]; do
			rc=0
			(
				{ command exec 9>"$lock_file"; } 2>/dev/null || exit 125
				frc=0
				flock -x -n 9 2>/dev/null || frc=$?
				if [ "$frc" -eq 0 ]; then
					crc=0
					"$@" || crc=$?
					case "$crc" in 124|125) exit 1 ;; esac
					exit "$crc"
				fi
				[ "$frc" -eq 1 ] && exit 124
				exit 125
			) || rc=$?
			if [ "$rc" -eq 125 ]; then
				logger -t turboacc "WARNING: failed acquiring status lock $lock_file"
				return 75
			fi
			if [ "$rc" -ne 124 ]; then
				return "$rc"
			fi
			if [ "$i" -eq "$wait_s" ]; then
				logger -t turboacc "WARNING: status lock $lock_file busy after ${wait_s}s"
				return 75
			fi
			sleep 1
			i=$((i + 1))
		done
		return 75
	else
		"$@"
	fi
}

turboacc_read_status_fields() {
	local status_file="${TURBOACC_STATUS_FILE:-/var/run/turboacc.status}"
	local key value

	TURBOACC_ST_STATE=""
	TURBOACC_ST_MSG=""
	TURBOACC_ST_RULES="unknown"
	TURBOACC_ST_GEN=0
	[ -r "$status_file" ] || return 1
	while IFS='=' read -r key value; do
		case "$key" in
			state) TURBOACC_ST_STATE="$value" ;;
			message) TURBOACC_ST_MSG="$value" ;;
			rules) TURBOACC_ST_RULES="$value" ;;
			gen)
				case "$value" in
					''|*[!0-9]*) TURBOACC_ST_GEN=0 ;;
					*) TURBOACC_ST_GEN="$value" ;;
				esac
				;;
		esac
	done <"$status_file"
	return 0
}

_turboacc_write_status_file() {
	local state="$1" message="$2" rules="$3" gen="$4"
	local status_file="${TURBOACC_STATUS_FILE:-/var/run/turboacc.status}"
	local tmp

	mkdir -p "${status_file%/*}" 2>/dev/null || return 1
	tmp="$(mktemp "${status_file}.tmp.XXXXXX")" || return 1
	message="$(printf '%s' "$message" | tr '\r\n' '  ')"
	if ! (umask 077
		printf 'state=%s\nmessage=%s\nrules=%s\ngen=%s\n' \
			"$state" "$message" "$rules" "$gen" >"$tmp"
	) || ! mv -f "$tmp" "$status_file"; then
		rm -f "$tmp"
		return 1
	fi
	return 0
}

_turboacc_write_status_locked() {
	local state="$1" message="$2" rules="$3" next_gen=1
	if turboacc_read_status_fields; then
		next_gen=$((TURBOACC_ST_GEN + 1))
	fi
	_turboacc_write_status_file "$state" "$message" "$rules" "$next_gen"
}

turboacc_write_service_status() {
	local state="$1" message="${2:-}" rules=unknown
	local status_file="${TURBOACC_STATUS_FILE:-/var/run/turboacc.status}"

	if [ "$state" = ok ]; then
		rules="$(turboacc_fw4_verify_rules)" || rules=unknown
	fi
	if ! turboacc_with_status_lock _turboacc_write_status_locked "$state" "$message" "$rules"; then
		logger -t turboacc "WARNING: cannot update service status at $status_file"
		return 1
	fi
	return 0
}

_turboacc_snapshot_status_locked() {
	turboacc_read_status_fields || return 1
	printf '%s\t%s\n' "$TURBOACC_ST_STATE" "$TURBOACC_ST_GEN"
}

_turboacc_refresh_rules_locked() {
	local expected_gen="$1" new_rules="$2"
	turboacc_read_status_fields || return 0
	[ "$TURBOACC_ST_STATE" = ok ] || return 0
	[ "$TURBOACC_ST_GEN" = "$expected_gen" ] || return 0
	_turboacc_write_status_file ok "$TURBOACC_ST_MSG" "$new_rules" "$TURBOACC_ST_GEN"
}

turboacc_refresh_service_rules() {
	local snap cur_state cur_gen new_rules

	snap="$(turboacc_with_status_lock _turboacc_snapshot_status_locked)" || return 0
	IFS="$(printf '\t')" read -r cur_state cur_gen <<EOF_SNAP
$snap
EOF_SNAP
	[ "$cur_state" = ok ] || return 0
	new_rules="$(turboacc_fw4_verify_rules)" || new_rules=unknown
	turboacc_with_status_lock _turboacc_refresh_rules_locked "$cur_gen" "$new_rules"
}
