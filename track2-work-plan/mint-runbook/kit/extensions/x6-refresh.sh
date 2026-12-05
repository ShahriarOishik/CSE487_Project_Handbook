#!/usr/bin/env bash
set -euo pipefail
source "$HOME/pki-lab/lab.env"
state="$LAB/extensions/x6/ca"
leaf="$state/leaves/site/cert.pem"
tmp=$(mktemp "$state/.ocsp.XXXXXXXX")
trap 'rm -f -- "$tmp"' EXIT
openssl ocsp -index "$state/index.txt" -CA "$state/ca.pem" -issuer "$state/ca.pem" \
    -cert "$leaf" -rsigner "$state/leaves/responder/cert.pem" \
    -rkey "$state/leaves/responder/key.pem" -no_nonce -nmin 2 -respout "$tmp" >/dev/null
result=$(openssl ocsp -respin "$tmp" -issuer "$state/ca.pem" -CAfile "$LAB/extensions/x6/root/ca.pem" \
    -verify_other "$state/ca.pem" -cert "$leaf" -no_nonce)
printf '%s\n' "$result"
[[ $result == *': good'* ]]
mv -f -- "$tmp" "$state/response.der"
