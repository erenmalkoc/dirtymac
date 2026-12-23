#!/usr/bin/env bash
#
# Write the signed appcast.xml the Update button reads.
#
# Usage:
#   scripts/make-appcast.sh <dmg> <download-url-prefix> <sparkle-bin-dir> <output>
#
# The private EdDSA key comes from SPARKLE_PRIVATE_KEY when it is set (CI)
# and from the login keychain otherwise (account "dirtymac", made with
# Sparkle's generate_keys). Its public half is in dirtymac-Info.plist.

set -euo pipefail

DMG="${1:?dmg}"
PREFIX="${2:?download url prefix}"
BIN="${3:?directory with generate_appcast}"
OUT="${4:?output file}"

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
mkdir "$WORK/updates"
cp "$DMG" "$WORK/updates/"

run() {
    local tool="$1"; shift
    if [[ -n "${SPARKLE_PRIVATE_KEY:-}" ]]; then
        printf '%s' "$SPARKLE_PRIVATE_KEY" | "$BIN/$tool" --ed-key-file - "$@"
    else
        "$BIN/$tool" --account dirtymac "$@"
    fi
}

run generate_appcast --download-url-prefix "$PREFIX" --maximum-deltas 0 \
    -o "$WORK/updates/appcast.xml" "$WORK/updates"

# An unsigned or mismatched appcast would leave every Update button dead.
SIGNATURE=$(sed -n 's/.*sparkle:edSignature="\([^"]*\)".*/\1/p' "$WORK/updates/appcast.xml" | head -1)
if [[ -z "$SIGNATURE" ]]; then
    echo "error: the appcast has no signature for $(basename "$DMG")" >&2
    exit 1
fi
run sign_update --verify "$DMG" "$SIGNATURE"
run sign_update --verify "$WORK/updates/appcast.xml"
grep -qF "url=\"$PREFIX$(basename "$DMG")\"" "$WORK/updates/appcast.xml"

cp "$WORK/updates/appcast.xml" "$OUT"
echo "✓ signed appcast: $OUT"
