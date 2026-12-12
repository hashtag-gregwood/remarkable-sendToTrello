#!/usr/bin/bash
# enqueue.sh — part of remarkable-sendToTrello
# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2026 Greg Wood
#
# Called by xochitl (via AsyncCommandExecutor) with ONE argument: the converted
# card text. Writes it to the spool and returns immediately.
# No network here. Nothing that can block the UI.
set -u

DIR=/home/root/trello
SPOOL="$DIR/spool"

TEXT="${1:-}"
[ -z "$TEXT" ] && exit 0

mkdir -p "$SPOOL"

# Atomic: write to a dotfile, then rename into place, so the flusher never
# sees a half-written card.
STAMP="$(date +%s)-$$-$RANDOM"
printf '%s' "$TEXT" > "$SPOOL/.tmp.$STAMP"
mv "$SPOOL/.tmp.$STAMP" "$SPOOL/$STAMP.card"

# Fire-and-forget. setsid detaches it so xochitl never waits on it.
setsid "$DIR/flush.sh" >/dev/null 2>&1 &

exit 0
