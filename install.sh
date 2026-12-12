#!/usr/bin/bash
# install.sh — part of remarkable-sendToTrello
# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2026 Greg Wood
#
# Run this ON the reMarkable, from the unpacked repo folder.
# It writes only to /home/root/trello and /home/root/xovi/exthome/qt-resource-rebuilder
# (plus, if you say yes, two symlinks inside /home/root/xovi/services/).
# It touches nothing in /usr, no systemd units, no firmware, no boot partition.
set -u

SRC="$(cd "$(dirname "$0")" && pwd)"
XOVI=/home/root/xovi
QRR="$XOVI/exthome/qt-resource-rebuilder"
SVC="$XOVI/services/xochitl.service"
DEST=/home/root/trello

say()  { echo "  $*"; }
fail() { echo "ERROR: $*" >&2; exit 1; }

echo
echo "=== remarkable-sendToTrello installer ==="
echo

# --- preflight -------------------------------------------------------------
say "Checking device..."
[ -f /etc/os-release ] || fail "No /etc/os-release. Is this the reMarkable?"
IMG=$(grep '^IMG_VERSION=' /etc/os-release | cut -d'"' -f2)
say "OS image version: ${IMG:-unknown}"

case "$IMG" in
    3.27.*) PATCH="$SRC/3.27/sendToTrello.qmd" ;;
    3.28.*) PATCH="$SRC/3.28/sendToTrello.qmd" ;;
    3.29.*) PATCH="$SRC/3.29/sendToTrello.qmd" ;;
    *)  echo
        echo "  WARNING: built for 3.27 to 3.29 only."
        echo "  You are on ${IMG:-unknown}. The patch may not apply."
        echo "  If the button doesn't appear, that's why. Nothing will be damaged."
        echo
        printf "  Try the 3.29 patch anyway? [y/N] "
        read -r ans
        [ "$ans" = "y" ] || exit 1
        PATCH="$SRC/3.29/sendToTrello.qmd"
        ;;
esac
[ -f "$PATCH" ] || fail "Patch file not found: $PATCH"

[ -d "$QRR" ] || fail "$QRR not found. Install xovi + qt-resource-rebuilder first."
[ -f "$XOVI/extensions.d/qt-resource-rebuilder.so" ] || fail "qt-resource-rebuilder.so is not active in $XOVI/extensions.d/"
[ -f "$XOVI/extensions.d/qt-command-executor.so" ] || fail "qt-command-executor.so is not active in $XOVI/extensions.d/ (move it from inactive-extensions/)"
say "xovi + required extensions: OK"

# The patch ships hashed, so it needs a hashtab built on THIS OS version.
if [ ! -f "$QRR/hashtab" ]; then
    say "NOTE: no hashtab yet. You must run $XOVI/rebuild_hashtable (see README)."
elif ! grep -aq "$IMG" "$QRR/hashtab" 2>/dev/null; then
    say "NOTE: your hashtab looks like it was built on a different OS version."
    say "      Run $XOVI/rebuild_hashtable before testing (see README)."
else
    say "hashtab matches $IMG: OK"
fi

# Known xovi quirk: xovi/start points XOVI_ROOT at services/xochitl.service/,
# which the standard install never populates. Extensions then load under
# xovi/debug but silently not under xovi/start.
if [ -d "$SVC" ] && [ ! -e "$SVC/extensions.d" ]; then
    echo
    say "$SVC has no extensions.d."
    say "Without it, xovi/start loads no extensions (xovi/debug still works)."
    printf "  Create the two symlinks that fix this? [y/N] "
    read -r ans
    if [ "$ans" = "y" ]; then
        ln -sfn "$XOVI/extensions.d" "$SVC/extensions.d"
        ln -sfn "$XOVI/exthome" "$SVC/exthome"
        say "Symlinks created."
    fi
fi

# --- scripts ---------------------------------------------------------------
echo
say "Installing scripts to $DEST ..."
mkdir -p "$DEST/spool"
cp "$SRC/trello/enqueue.sh" "$DEST/enqueue.sh"
cp "$SRC/trello/flush.sh"   "$DEST/flush.sh"
chmod +x "$DEST/enqueue.sh" "$DEST/flush.sh"

if [ -f "$DEST/trello.conf" ]; then
    say "trello.conf already exists — leaving it alone."
else
    cp "$SRC/trello/trello.conf.example" "$DEST/trello.conf"
    chmod 600 "$DEST/trello.conf"
    say "Created $DEST/trello.conf (chmod 600). YOU MUST EDIT IT — see below."
fi

# --- patch -----------------------------------------------------------------
echo
say "Installing patch to $QRR ..."
cp "$PATCH" "$QRR/sendToTrello.qmd"
say "Installed sendToTrello.qmd"

echo
echo "=== Done. Next steps ==="
echo
echo "  1. Put your Trello key, token and list ID in $DEST/trello.conf"
echo "       vi $DEST/trello.conf"
echo
echo "  2. Test the pipeline WITHOUT the tablet UI:"
echo "       $DEST/enqueue.sh 'test card from install'"
echo "       sleep 8; cat $DEST/flush.log"
echo "     A card should appear in Trello. If not, fix this before step 3."
echo
echo "  3. Launch with logging attached:"
echo "       $XOVI/debug"
echo "     Select handwriting in a notebook -> the checklist button should appear."
echo
echo "  4. For everyday use, after each reboot:"
echo "       $XOVI/start"
echo "     If anything ever looks wrong: reboot. You are back on stock."
echo
