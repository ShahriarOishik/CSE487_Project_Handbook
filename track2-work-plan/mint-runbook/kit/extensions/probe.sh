#!/usr/bin/env bash
set -eu
source "$HOME/pki-lab/lab.env"
host=${1:?Lab host required}
root=${2:?Public CA required}
mode=${3:?Specify chain or staple}
samples=${4:?Sample count required}
[[ $host == acme.dhrubotara.test || $host == ocsp.dhrubotara.test ]]
[[ $samples =~ ^[1-9][0-9]*$ && $samples -le 120 ]]
port=443
if [[ $host == ocsp.dhrubotara.test ]]; then port=8446; fi
options=()
case $mode in
    chain) ;;
    staple) options=(--cert-status) ;;
    *) exit 2 ;;
esac
for ((i=1; i<=samples; i++)); do
    printf '%s sample=%d mode=%s ' "$(date -u +%FT%TZ)" "$i" "$mode"
    curl --noproxy '*' --proto '=https' --connect-timeout 4 --max-time 6 --fail --silent --show-error \
        --resolve "$host:$port:$SERVER_IP" --cacert "$root" "${options[@]}" --output /dev/null \
        --write-out 'http=%{http_code} tcp=%{time_connect} tls_ready=%{time_appconnect} exit=%{exitcode}\n' \
        "https://$host:$port/" 2>&1 || true
    sleep 1
done
