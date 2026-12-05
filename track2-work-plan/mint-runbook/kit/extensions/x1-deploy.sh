#!/usr/bin/env bash
set -euo pipefail
/usr/sbin/nginx -t
/usr/bin/systemctl reload nginx
/usr/bin/openssl x509 -in /etc/track2-x1/letsencrypt/live/track2-x1/cert.pem -noout -serial -dates
