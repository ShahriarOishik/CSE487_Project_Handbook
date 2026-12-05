#!/usr/bin/env bash
set -euo pipefail
umask 077
source "$HOME/pki-lab/lab.env"
if [[ $# != 2 || ( $1 != --cached-ok && $1 != --require-live ) ]]; then
    printf 'Usage: bash refresh-status.sh --cached-ok|--require-live CACHE_DIR\n' >&2
    exit 2
fi
mode=$1 cache=$2
install -d -m 700 "$cache"
exec 9> "$cache/.lock"
flock -x 9
tmp=$(mktemp -d "$cache/.incoming.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT

get_number() {
    local value
    value=$(openssl crl -in "$1" -noout -crlnumber) || return 1
    [[ $value =~ ^crlNumber=0x([[:xdigit:]]{1,12})$ ]] || return 1
    printf '%s\n' "$((16#${BASH_REMATCH[1]}))"
}

check() {
    local ca=$1 file=$2 start end now
    openssl crl -in "$file" -CAfile "$LAB/public/$ca.pem" -verify -noout >/dev/null 2>&1 || return 1
    start=$(openssl crl -in "$file" -noout -lastupdate) || return 1
    end=$(openssl crl -in "$file" -noout -nextupdate) || return 1
    start=$(date -u -d "${start#*=}" +%s) || return 1
    end=$(date -u -d "${end#*=}" +%s) || return 1
    now=$(date -u +%s)
    [[ $start -le $now && $end -gt $now ]] || return 1
    if [[ $ca == issuing ]]; then (( end - start <= 14400 )); else (( end - start <= 2592000 )); fi
}

unavailable=0
for ca in root issuing; do
    if ! curl --noproxy '*' --proto '=http' --fail --silent --show-error --connect-timeout 3 --max-time 5 \
        "$STATUS/$ca.crl" -o "$tmp/$ca.der"; then
        unavailable=1
        continue
    fi
    if ! openssl crl -inform DER -in "$tmp/$ca.der" -out "$tmp/$ca.pem" || ! check "$ca" "$tmp/$ca.pem"; then
        printf 'Invalid or stale %s CRL; refusing to continue.\n' "$ca" >&2
        exit 1
    fi
    new=$(get_number "$tmp/$ca.pem")
    if [[ -f $cache/$ca.pem ]]; then
        old=$(get_number "$cache/$ca.pem")
        if (( new < old )) || { (( new == old )) && ! cmp -s "$tmp/$ca.pem" "$cache/$ca.pem"; }; then
            printf 'Older or conflicting %s CRL; refusing to continue.\n' "$ca" >&2
            exit 1
        fi
    fi
done
for ca in root issuing; do
    if [[ -f $tmp/$ca.pem ]]; then mv -f "$tmp/$ca.pem" "$cache/$ca.pem"; fi
done
if (( unavailable )); then
    if [[ $mode == --cached-ok ]] && check root "$cache/root.pem" && check issuing "$cache/issuing.pem"; then
        printf 'Status endpoint unavailable; using still-current signed cached CRLs.\n' >&2
    else
        printf 'Cannot obtain current status; refusing to continue.\n' >&2
        exit 1
    fi
fi
cat "$cache/issuing.pem" "$cache/root.pem" > "$tmp/crls.pem"
mv -f "$tmp/crls.pem" "$cache/crls.pem"
