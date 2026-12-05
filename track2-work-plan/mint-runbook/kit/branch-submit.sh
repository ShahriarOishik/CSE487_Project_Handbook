#!/usr/bin/env bash
set -euo pipefail
source "$HOME/pki-lab/lab.env"
if [[ $# != 3 || ! $1 =~ ^[a-z0-9][a-z0-9-]{0,39}$ || ! $2 =~ ^[a-zA-Z0-9-]{1,64}$ || ! $3 =~ ^[a-zA-Z0-9-]{1,64}$ ]]; then
    printf 'Usage: bash branch-submit.sh CERT_LABEL SUBMISSION_ID TEST_ID\n' >&2
    exit 2
fi
cache="$LAB/branch-status"
bash "$KIT/refresh-status.sh" --cached-ok "$cache"
curl --noproxy '*' --proto '=https' --connect-timeout 4 --max-time 10 -isS --fail-with-body \
    --cacert "$LAB/public/root.pem" --crlfile "$cache/crls.pem" \
    --cert "$LAB/public/$1.chain.pem" --key "$LAB/keys/$1.key" \
    -H 'Content-Type: application/json' -H "X-Test-Id: $3" \
    --data "{\"submission_id\":\"$2\",\"synthetic_sample\":\"SYNTHETIC-001\"}" "https://$UPLOAD/submit"
