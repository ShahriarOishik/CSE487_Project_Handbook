#!/usr/bin/env bash
set -euo pipefail
umask 077
source "$HOME/pki-lab/lab.env"
inventory=${1:-$LAB/expiry-inventory.tsv}
inbox="$LAB/alerts/operator-inbox.log"
install -d -m 700 "$LAB/alerts"

alert() {
    printf '%s %s\n' "$(date -u +%FT%TZ)" "$*" | tee -a "$inbox"
}

while IFS=$'\t' read -r cert warn_days owner; do
    [[ -z $cert || $cert == \#* ]] && continue
    if [[ ! $warn_days =~ ^[0-9]{1,3}$ || -z $owner ]]; then
        printf 'Invalid inventory row: %s\n' "$cert" >&2
        exit 2
    fi
    cert="$LAB/$cert"
    if ! end=$(openssl x509 -in "$cert" -noout -enddate 2>/dev/null); then
        alert "WARNING owner=$owner certificate=${cert##*/} cannot-read-certificate"
        continue
    fi
    seconds=$(( $(date -u -d "${end#*=}" +%s) - $(date -u +%s) ))
    if (( seconds <= 10#$warn_days * 86400 )); then
        serial=$(openssl x509 -in "$cert" -noout -serial)
        alert "WARNING owner=$owner certificate=${cert##*/} $serial remaining_seconds=$seconds expires=${end#*=}"
    else
        printf 'OK owner=%s certificate=%s remaining_seconds=%s\n' "$owner" "${cert##*/}" "$seconds"
    fi
done < "$inventory"
