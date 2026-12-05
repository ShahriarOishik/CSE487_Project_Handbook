#!/usr/bin/env python3
"""Write a local-only step-ca config for the X1 extension."""
import json
from pathlib import Path
import sys

state = Path(sys.argv[1]).resolve(strict=True)
for name in ('root.pem', 'issuing.pem', 'issuing.key'):
    (state / name).resolve(strict=True)
config = {
    'root': str(state / 'root.pem'),
    'crt': str(state / 'issuing.pem'),
    'key': str(state / 'issuing.key'),
    'address': '127.0.0.1:9441',
    'dnsNames': ['x1-ca.dhrubotara.test'],
    'db': {'type': 'badgerv2', 'dataSource': str(state / 'db')},
    'authority': {
        'policy': {'x509': {'allow': {'dns': ['acme.dhrubotara.test']}}},
        'provisioners': [{'type': 'ACME', 'name': 'lab', 'challenges': ['http-01'],
                          'claims': {'minTLSCertDuration': '5m', 'maxTLSCertDuration': '15m',
                                     'defaultTLSCertDuration': '10m'}}],
    },
}
with (state / 'ca.json').open('x') as output:
    json.dump(config, output, indent=2)
