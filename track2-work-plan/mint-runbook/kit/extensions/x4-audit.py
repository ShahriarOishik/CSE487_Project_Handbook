#!/usr/bin/env python3
"""Audit the public certificate archive of the dedicated X4 CA."""
import datetime as dt
import fcntl
import hashlib
import json
import re
import subprocess
import sys
from pathlib import Path


def openssl(*args):
    return subprocess.check_output(['/usr/bin/openssl', *args], text=True).strip()


archive = Path(sys.argv[1])
trust = Path(sys.argv[2])
log_path = Path(sys.argv[3])
operator = sys.argv[4]
expected = 'audit-ok.dhrubotara.test'
with log_path.open('a+', encoding='utf-8') as log:
    fcntl.flock(log, fcntl.LOCK_EX)
    log.seek(0)
    seen = {json.loads(line)['fingerprint'] for line in log if line.strip()}
    for cert in sorted(archive.glob('*.pem')):
        p = str(cert)
        lines = openssl('x509', '-in', p, '-noout', '-nameopt', 'RFC2253',
                        '-subject', '-issuer', '-serial', '-startdate', '-enddate').splitlines()
        metadata = dict(line.split('=', 1) for line in lines)
        fingerprint = hashlib.sha256(subprocess.check_output(['/usr/bin/openssl', 'x509', '-in', p, '-outform', 'DER'])).hexdigest()
        if fingerprint in seen:
            continue
        text = openssl('x509', '-in', p, '-noout', '-ext', 'subjectAltName,keyUsage,extendedKeyUsage,basicConstraints')
        def ext(title):
            match = re.search(r'^X509v3 ' + re.escape(title) + r':[^\n]*\n\s+([^\n]+)', text, re.M)
            return match[1].strip() if match else ''
        san, ku, eku, constraints = (ext(n) for n in ('Subject Alternative Name', 'Key Usage', 'Extended Key Usage', 'Basic Constraints'))
        start, end = (dt.datetime.strptime(metadata[n], '%b %d %H:%M:%S %Y GMT') for n in ('notBefore', 'notAfter'))
        reasons = []
        if metadata['subject'] != f'CN={expected}' or san != f'DNS:{expected}':
            reasons.append('name outside issuance policy')
        if ku != 'Digital Signature' or eku != 'TLS Web Server Authentication' or constraints != 'CA:FALSE':
            reasons.append('not the dedicated server profile')
        if end - start > dt.timedelta(days=7):
            reasons.append('validity exceeds seven days')
        if subprocess.run(['/usr/bin/openssl', 'verify', '-no_check_time', '-CAfile', str(trust),
                           '-purpose', 'sslserver', p], capture_output=True).returncode:
            reasons.append('issuer or server purpose failed validation')
        record = dict(metadata, fingerprint=fingerprint, recorded=dt.datetime.now(dt.timezone.utc).isoformat(),
                      san=san, ku=ku, eku=eku, constraints=constraints,
                      decision='alert' if reasons else 'ok', reasons=reasons, recipient=operator)
        log.write(json.dumps(record) + '\n')
        log.flush()
        seen.add(fingerprint)
        print(f"{'ALERT' if reasons else 'OK'} recipient={operator} serial={metadata['serial']} "
              f"{'; '.join(reasons) or 'matches the declared policy'}", flush=True)
