#!/usr/bin/env bash
set -euo pipefail
source "$HOME/pki-lab/lab.env"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

for ca in root issuing; do
    pem="$LAB/xfer/$ca.crl.pem"
    openssl crl -in "$pem" -CAfile "$LAB/public/$ca.pem" -verify -noout -lastupdate -nextupdate -crlnumber
    start=$(openssl crl -in "$pem" -noout -lastupdate)
    end=$(openssl crl -in "$pem" -noout -nextupdate)
    now=$(date -u +%s)
    [[ $(date -u -d "${start#*=}" +%s) -le $now && $(date -u -d "${end#*=}" +%s) -gt $now ]]
    openssl crl -in "$pem" -outform DER -out "$tmp/$ca.crl"
done
cat "$LAB/xfer/issuing.crl.pem" "$LAB/xfer/root.crl.pem" > "$tmp/crls.pem"

sudo install -m 644 "$tmp/crls.pem" /etc/nginx/pki/.crls.pem.new
sudo mv -f /etc/nginx/pki/.crls.pem.new /etc/nginx/pki/crls.pem
if [[ ${1:-} != --initial ]]; then
    sudo nginx -t
    sudo systemctl reload nginx
fi
for ca in root issuing; do
    sudo install -m 644 "$tmp/$ca.crl" "/var/www/track2-status/.$ca.crl.new"
    sudo mv -f "/var/www/track2-status/.$ca.crl.new" "/var/www/track2-status/$ca.crl"
done
