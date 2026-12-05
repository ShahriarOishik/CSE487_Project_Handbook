# X4 — Append-only issuance logging and alerts

**Pass:** issue two certificates from an approved disposable X4 CA. Its normal certificate is logged with no alert. A real certificate that violates the predeclared name rule is logged and triggers an alert read by the designated operator. Use a parallel CA, with its own trust and storage. Apply the append-only attribute on a supported local filesystem (use ext4 in Mint); the superuser who can remove that attribute remains trusted.

## Server setup

1. Load the lab environment and prepare the test CA directory. The initializer creates a dedicated key and an OpenSSL archive; choose a separate key passphrase at the prompt. Run it only once. In the experiment the CA signs only the two approved disposable fixtures.

   ```bash
   source "$HOME/pki-lab/lab.env"
   ```

   ```bash
   install -d -m 700 "$LAB/extensions/x4"
   ```

   ```bash
   bash "$KIT/extensions/ca.sh" init "$LAB/extensions/x4/ca" X4-Audit-CA.dhrubotara.test
   ```

2. Record the fixed monitoring policy: `audit-ok.dhrubotara.test` as CN and only DNS SAN, server purpose with `digitalSignature`, no CA signing capability, and a maximum of seven days. This is a test of the declared policy, not a claim that the collector checks all possible certificate fields. Copy the collector and the expected public CA to root-owned storage. Choose a named team operator to receive the journal alerts.

   ```bash
   sudo install -d -m 700 /var/lib/track2-x4
   ```

   ```bash
   sudo install -m 644 "$KIT/extensions/x4-audit.py" /var/lib/track2-x4/audit.py
   ```

   ```bash
   sudo install -m 644 "$LAB/extensions/x4/ca/ca.pem" /var/lib/track2-x4/ca.pem
   ```

3. Create the log, enable append-only mode and confirm it shows `a`. On a repeat build, reuse the existing log. Demonstrate the truncate refusal on a separate throwaway file with the same attribute, so an unexpected test result cannot destroy audit evidence. Expect `Operation not permitted`. If the filesystem does not support the attribute, move the log to a supported ext4 guest filesystem before proceeding.

   ```bash
   sudo touch /var/lib/track2-x4/issuance.jsonl
   ```

   ```bash
   sudo chattr +a /var/lib/track2-x4/issuance.jsonl
   ```

   ```bash
   sudo lsattr /var/lib/track2-x4/issuance.jsonl
   ```

   ```bash
   sudo touch /var/lib/track2-x4/truncate-test.txt
   ```

   ```bash
   sudo chattr +a /var/lib/track2-x4/truncate-test.txt
   ```

   ```bash
   sudo truncate -s 0 /var/lib/track2-x4/truncate-test.txt
   ```

4. Schedule a scan every 15 seconds. Replace `audit-operator` with the agreed role label. The collector reads newly issued **public archive certificates**, not the editable wrapper log. It records the fingerprint, serial, profile fields, validity, decision and alert recipient once per cert. Use the journal as the alert inbox; have the operator watch and acknowledge alerts. A CA operator with write access to the archive could remove a certificate before the next scan. Document that this is periodic collection, not an independent real-time issuance witness.

   ```bash
   sudo systemd-run --unit=track2-x4-audit --on-active=3s --on-unit-active=15s --timer-property=AccuracySec=1s /usr/bin/env LC_ALL=C /usr/bin/python3 /var/lib/track2-x4/audit.py "$LAB/extensions/x4/ca/newcerts" /var/lib/track2-x4/ca.pem /var/lib/track2-x4/issuance.jsonl audit-operator
   ```

   ```bash
   sudo journalctl -u track2-x4-audit.service --utc -f
   ```

5. In another Server console with `lab.env` loaded, issue the approved normal fixture. Wait for its `OK` entry. Issue the instructor-approved out-of-policy test in this disposable CA and wait for `ALERT ... name outside issuance policy`. Use the same policy in both scans. Enter the X4 CA passphrase and confirm the public subject at the prompts. Record each issue approval, serial, and the time the second result appeared.

   ```bash
   bash "$KIT/extensions/ca.sh" issue "$LAB/extensions/x4/ca" normal audit-ok.dhrubotara.test
   ```

   ```bash
   bash "$KIT/extensions/ca.sh" issue "$LAB/extensions/x4/ca" outside audit-outside.dhrubotara.test
   ```

   ```bash
   sudo tail -n 4 /var/lib/track2-x4/issuance.jsonl
   ```

6. Export only the public CA and leaf certificates and reviewed log lines. Stop the transient timer after recording. Retain the append-only log according to the lab cleanup policy.

   ```bash
   cp "$LAB/extensions/x4/ca/ca.pem" "$LAB/xfer/x4-ca.pem"
   ```

   ```bash
   cp "$LAB/extensions/x4/ca/leaves/normal/cert.pem" "$LAB/xfer/x4-ok.pem"
   ```

   ```bash
   cp "$LAB/extensions/x4/ca/leaves/outside/cert.pem" "$LAB/xfer/x4-outside.pem"
   ```

   ```bash
   sudo systemctl stop track2-x4-audit.timer
   ```

## Client setup

1. Receive the three public files via Stage 01 exchange and confirm the public CA fingerprint independently. Do not install this disposable root in the guest trust store. Verify that **both** leaf certificates exist and chain to it; an out-of-policy alert after issuance is different from refusal to issue.

   ```bash
   source "$HOME/pki-lab/lab.env"
   ```

   ```bash
   openssl x509 -in "$LAB/xfer/x4-ca.pem" -noout -fingerprint -sha256
   ```

   ```bash
   openssl verify -CAfile "$LAB/xfer/x4-ca.pem" "$LAB/xfer/x4-ok.pem" "$LAB/xfer/x4-outside.pem"
   ```

2. Compare the outside certificate's serial, name and SHA-256 fingerprint to the Server's append-only record and alert. Save independent verification, the denied truncation and the recipient's acknowledgment as X4 evidence.

   ```bash
   openssl x509 -in "$LAB/xfer/x4-outside.pem" -noout -subject -serial -fingerprint -sha256 -ext subjectAltName
   ```
