#!/usr/bin/env bash
set -euo pipefail
source "$HOME/pki-lab/lab.env"

# This is for the first Stage 04 build, before Stage 05 rotates branch-01.
case "$#:${1:-}" in
    1:baseline) labels=(branch-01) ;;
    1:test) labels=(branch-01 branch-revoke branch-demo branch-expired wrong-type) ;;
    1:operational) labels=(branch-01 branch-revoke branch-demo) ;;
    *) printf 'Usage: bash stage04-device-map.sh baseline|test|operational\n' >&2; exit 2 ;;
esac

declare -A seen=()
rows=()
for label in "${labels[@]}"; do
    cert="$LAB/xfer/$label.pem"
    # Pin the issuer. Ignore time here only so the expired fixture can be in
    # the test map; Nginx still performs normal time and purpose checks.
    openssl verify -no_check_time -partial_chain -trusted "$LAB/public/issuing.pem" "$cert" >/dev/null
    output=$(openssl x509 -in "$cert" -noout -serial)
    serial=${output#serial=}
    if [[ ! $serial =~ ^[A-F0-9]+$ || ${seen[$serial]+present} ]]; then
        printf 'Invalid or duplicate serial for %s\n' "$label" >&2
        exit 1
    fi
    seen[$serial]=1
    rows+=("$serial $label;")
done
printf '%s\n' "${rows[@]}"
