#!/usr/bin/bash
# flush.sh — part of remarkable-sendToTrello
# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2026 Greg Wood
#
# Drains the spool to Trello. Runs detached, out of process.
# NOTE: the reMarkable userland is BusyBox. bash exists at /usr/bin/bash, so
# bash-isms are fine, but wget/date/find are BusyBox applets with reduced flags:
#   - wget has -T SEC, and NO --timeout / --tries
#   - date has no -Is
#   - find has no reliable -mmin
set -u

DIR=/home/root/trello
SPOOL="$DIR/spool"
CONF="$DIR/trello.conf"
LOG="$DIR/flush.log"
LOCKD="$DIR/.lock.d"

mkdir -p "$SPOOL"

now() { date '+%Y-%m-%dT%H:%M:%S'; }
log() { echo "$(now) $*" >> "$LOG"; }

# Single-drainer lock, with a stale-lock escape (BusyBox-safe: timestamp file,
# not find -mmin).
if ! mkdir "$LOCKD" 2>/dev/null; then
    then_ts=$(cat "$LOCKD/ts" 2>/dev/null || echo 0)
    now_ts=$(date +%s)
    if [ $((now_ts - then_ts)) -gt 600 ]; then
        log "clearing stale lock"
        rm -rf "$LOCKD"
        mkdir "$LOCKD" 2>/dev/null || exit 0
    else
        exit 0
    fi
fi
date +%s > "$LOCKD/ts"
trap 'rm -rf "$LOCKD" 2>/dev/null || true' EXIT

[ -f "$CONF" ] || { log "no trello.conf"; exit 1; }
# shellcheck disable=SC1090
. "$CONF"

# Proper JSON string escaping. Converted handwriting routinely contains " and \;
# without this you get malformed JSON and a silently lost card.
json_escape() {
    local s=$1
    s=${s//\\/\\\\}
    s=${s//\"/\\\"}
    s=${s//$'\r'/}
    s=${s//$'\t'/\\t}
    s=${s//$'\n'/\\n}
    printf '%s' "$s"
}

send_one() {
    local f=$1 text esc body
    text=$(cat "$f")
    if [ -z "$text" ]; then rm -f "$f"; return 0; fi
    esc=$(json_escape "$text")
    body="{\"name\":\"$esc\",\"idList\":\"$TRELLO_LIST\",\"key\":\"$TRELLO_KEY\",\"token\":\"$TRELLO_TOKEN\"}"

    # BusyBox wget: -T is the timeout. No --tries. -q silences progress.
    if wget -q -T 20 -O /dev/null \
            --header="Content-Type: application/json" \
            --post-data="$body" \
            "https://api.trello.com/1/cards" >/dev/null 2>&1; then
        log "sent: ${text:0:60}"
        rm -f "$f"
        return 0
    fi
    # Never log the response: on some errors Trello echoes the request back,
    # and the token would land in the logfile.
    log "FAILED (will retry): ${text:0:60}"
    return 1
}

for attempt in 1 2 3 4 5; do
    pending=0
    for f in "$SPOOL"/*.card; do
        [ -e "$f" ] || continue
        send_one "$f" || pending=1
    done
    [ "$pending" -eq 0 ] && exit 0
    sleep $((attempt * 15))
done
log "giving up this run; cards remain spooled, will retry on next capture"
exit 1
