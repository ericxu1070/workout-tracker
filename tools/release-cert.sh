#!/usr/bin/env bash
set -euo pipefail
apk="${1:?usage: tools/release-cert.sh APK PACKAGE}"
package="${2:?usage: tools/release-cert.sh APK PACKAGE}"
want="${RELEASE_CERT_SHA256:?set RELEASE_CERT_SHA256}"
tools="$(ls -d "${ANDROID_HOME:?}"/build-tools/* | sort -V | tail -1)"
certs="$("$tools/apksigner" verify --print-certs "$apk")"
got="$(printf '%s\n' "$certs" | grep -o 'certificate SHA-256 digest: [0-9a-f]*' | sort -u | awk '{print $NF}' || true)"
[ "$got" = "$want" ] || { echo "$tools"; printf '%s\n' "$certs"; echo "::error::Signed with ${got:-no certificate found}, not the release key $want"; exit 1; }
badging="$("$tools/aapt2" dump badging "$apk")"
badging="${badging%%$'\n'*}"
echo "$badging"
case "$badging" in "package: name='$package' "*) ;; *) echo "::error::Package is not $package"; exit 1 ;; esac
