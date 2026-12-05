#!/usr/bin/env bash
set -euo pipefail
export REQUESTS_CA_BUNDLE=/etc/track2-x1/root.pem
export NO_PROXY=x1-ca.dhrubotara.test
leaf=/etc/track2-x1/letsencrypt/live/track2-x1/cert.pem
if [[ ${1:-} != --demo ]]; then
    /usr/bin/openssl x509 -in "$leaf" -noout -enddate
    if /usr/bin/openssl x509 -in "$leaf" -noout -checkend 300; then
        exit 0
    fi
fi
exec /usr/bin/certbot renew --non-interactive --no-random-sleep-on-renew --cert-name track2-x1 \
    --config-dir /etc/track2-x1/letsencrypt --work-dir /var/lib/track2-x1 \
    --logs-dir /var/log/track2-x1 --force-renewal --deploy-hook '/usr/bin/bash /etc/track2-x1/deploy.sh'
