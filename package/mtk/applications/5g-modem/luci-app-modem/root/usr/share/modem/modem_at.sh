#!/bin/sh
# Copyright (C) 2023 Siriling <siriling@qq.com>

# Script directory
SCRIPT_DIR="${MODEM_SHARE_DIR:-/usr/share/modem}"
. "${SCRIPT_DIR}/modem_debug.sh"

# Send AT command
# [--expect-ok] <AT serial port> <AT command>
if [ "$1" = "--expect-ok" ]; then
	shift
	at_set "$1" "$2"
else
	at "$1" "$2"
fi
