# X1 — Automatic renewal through a private ACME CA

**Pass:** a scheduled Certbot invocation obtains a real replacement short-lived certificate through ACME, Nginx starts serving the new serial, and repeated verified Client requests during deployment do not fail. Use a separate `acme.dhrubotara.test` vhost and a dedicated X1 hierarchy. The base CA, upload and CRL controls remain in use for the core project.

## Server setup

### S1 — Prepare the tools and the issuing request

1. During Stage 01 package access, install Certbot and obtain `step-ca` for the Server's architecture using the [Smallstep installation instructions](https://smallstep.com/docs/step-ca/installation/). Record the verified package source and version. If this is a late addition to your isolated lab, transfer the verified packages into it rather than giving the active lab public routes. The `step` CLI is optional for the config below.

   ```bash
   sudo apt install certbot
   ```

   ```bash
   step-ca version
   ```

2. On the isolated Server, load the lab settings and create a private directory for the dedicated ACME CA. Create an encrypted intermediate key and CSR once; inspect existing files before retrying a failed command. Choose a separate passphrase and use the OpenSSL prompts.

   ```bash
   source "$HOME/pki-lab/lab.env"
   ```

   ```bash
   install -d -m 700 "$LAB/extensions/x1"
   ```

   ```bash
   umask 077
   ```

   ```bash
   openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:3072 -aes-256-cbc -out "$LAB/extensions/x1/issuing.key"
   ```

   ```bash
   openssl req -new -sha256 -key "$LAB/extensions/x1/issuing.key" -subj /CN=X1-Issuing.dhrubotara.test -out "$LAB/xfer/x1-issuing.csr"
   ```

   ```bash
   sha256sum "$LAB/xfer/x1-issuing.csr"
   ```

   **Transfer:** send only `x1-issuing.csr` to Client C1 and record its digest independently. Continue after the Client returns `x1-root.pem` and `x1-issuing.pem`.

### S2 — Start the private ACME endpoint and challenge site

1. Compare the received root fingerprint with the offline record. Check the issuing chain and match the intermediate to the original CSR before installing the public files next to the Server's intermediate key.

   ```bash
   openssl x509 -in "$LAB/xfer/x1-root.pem" -noout -fingerprint -sha256
   ```

   ```bash
   openssl verify -CAfile "$LAB/xfer/x1-root.pem" "$LAB/xfer/x1-issuing.pem"
   ```

   ```bash
   source "$KIT/ca-workflow.sh"
   ```

   ```bash
   check_certificate_key csr "$LAB/xfer/x1-issuing.csr" "$LAB/xfer/x1-issuing.pem"
   ```

   ```bash
   install -m 644 "$LAB/xfer/x1-root.pem" "$LAB/extensions/x1/root.pem"
   ```

   ```bash
   install -m 644 "$LAB/xfer/x1-issuing.pem" "$LAB/extensions/x1/issuing.pem"
   ```

2. Add the following hosts entries **on the Server**. Substitute your own lab Server IP if different. The ACME directory serves only the local Certbot process; the HTTP challenge name must resolve to the Nginx lab listener.

   ```bash
   sudoedit /etc/hosts
   ```

   ```text
   127.0.0.1 x1-ca.dhrubotara.test
   192.168.56.10 acme.dhrubotara.test
   ```

3. Generate the one-time `step-ca` configuration and start it in its own terminal. It binds to `127.0.0.1:9441`, authorizes the exact X1 hostname using `http-01`, and issues ten-minute certificates by default. Enter the intermediate passphrase at startup; leave this terminal running during enrollment and renewal.

   ```bash
   python3 "$KIT/extensions/x1-ca-config.py" "$LAB/extensions/x1"
   ```

   ```bash
   step-ca "$LAB/extensions/x1/ca.json"
   ```

4. In a second Server terminal, reload `lab.env` and check the ACME directory using the independently verified X1 root. Expect an ACME JSON directory, including `newNonce`, `newAccount` and `newOrder`.

   ```bash
   source "$HOME/pki-lab/lab.env"
   ```

   ```bash
   curl --noproxy '*' --cacert "$LAB/extensions/x1/root.pem" -fsS https://x1-ca.dhrubotara.test:9441/acme/lab/directory
   ```

5. Create the HTTP challenge webroot. Install the HTTP-only config first because Nginx cannot load the TLS config until the ACME files exist. If you changed the reference IP, edit the installed config's `listen` address before testing. Install the public CA cert for Certbot's own trust, not as a global trust anchor.

   ```bash
   sudo install -d -m 755 /var/www/track2-x1 /etc/track2-x1
   ```

   ```bash
   sudo install -m 644 "$LAB/extensions/x1/root.pem" /etc/track2-x1/root.pem
   ```

   ```bash
   sudo install -m 644 "$KIT/extensions/x1-http.conf" /etc/nginx/conf.d/track2-x1-http.conf
   ```

   ```bash
   sudo nginx -t
   ```

   ```bash
   sudo systemctl reload nginx
   ```

### S3 — Issue, deploy and schedule a real ACME renewal

1. Request the first certificate. `--server` is the **private** directory above; the isolated Certbot directories keep this job separate from other Certbot services. Use the short lifetime printed by the CA and record the serial and validity.

   ```bash
   sudo env REQUESTS_CA_BUNDLE=/etc/track2-x1/root.pem NO_PROXY=x1-ca.dhrubotara.test certbot certonly --server https://x1-ca.dhrubotara.test:9441/acme/lab/directory --webroot -w /var/www/track2-x1 -d acme.dhrubotara.test --cert-name track2-x1 --config-dir /etc/track2-x1/letsencrypt --work-dir /var/lib/track2-x1 --logs-dir /var/log/track2-x1 --non-interactive --agree-tos --register-unsafely-without-email
   ```

   ```bash
   sudo openssl x509 -in /etc/track2-x1/letsencrypt/live/track2-x1/cert.pem -noout -serial -dates -ext subjectAltName
   ```

2. Install the HTTPS vhost and the two root-owned helper scripts. Nginx reads Certbot's maintained `live/` links. The deploy hook runs only after issuance, checks the configuration and reloads Nginx. Adjust the reference IP in the installed HTTPS config if needed.

   ```bash
   sudo install -m 644 "$KIT/extensions/x1-https.conf" /etc/nginx/conf.d/track2-x1-https.conf
   ```

   ```bash
   sudo install -m 755 "$KIT/extensions/x1-deploy.sh" /etc/track2-x1/deploy.sh
   ```

   ```bash
   sudo install -m 755 "$KIT/extensions/x1-renew.sh" /etc/track2-x1/renew.sh
   ```

   ```bash
   sudo bash /etc/track2-x1/deploy.sh
   ```

3. Have the Client start C2's continuous request check. Then arm the one-shot demo timer. After 20 seconds it runs an actual Certbot renewal and deploy hook. The `--demo` argument bypasses the normal five-minute threshold; randomized delay is disabled so the event is observable during the recording. Do not run both timers at the same time. Inspect the service journal and new serial after the timer fires.

   ```bash
   sudo systemd-run --unit=track2-x1-renew-demo --on-active=20s --timer-property=AccuracySec=1s /usr/bin/bash /etc/track2-x1/renew.sh --demo
   ```

   ```bash
   sudo journalctl --utc -u track2-x1-renew-demo.service --no-pager
   ```

   ```bash
   sudo openssl x509 -in /etc/track2-x1/letsencrypt/live/track2-x1/cert.pem -noout -serial -dates
   ```

4. For ordinary automatic operation during the lab session, arm the repeating timer after the demo job is done. It checks every 30 seconds and renews when the leaf has less than five minutes remaining. Keep the private ACME CA running while collecting evidence. This transient timer does not persist through VM reboot. Stop it after the exercise; stop `step-ca` in its terminal with **Ctrl+C**. Remove the two X1-only vhost files when retiring the test endpoint, then validate and reload Nginx.

   ```bash
   sudo systemd-run --unit=track2-x1-renew --on-active=10s --on-unit-active=30s --timer-property=AccuracySec=1s /usr/bin/bash /etc/track2-x1/renew.sh
   ```

   ```bash
   sudo systemctl list-timers track2-x1-renew.timer
   ```

   ```bash
   sudo systemctl stop track2-x1-renew.timer
   ```

## Client setup

### C1 — Sign the disposable intermediate offline

1. Load the lab settings and verify the received CSR's subject, size and digest with the reviewer. Follow [Stage 02 C1](../02-ca.md#c1--receive-the-issuing-request-and-prepare-the-offline-environment) to disconnect the NIC and shares and mount the dedicated encrypted root volume. Run the following **in the Client guest** while it is disconnected, using the actual mount path. Put X1 in a separate directory on that volume, not in the core `root-state` directory. Its parent must be writable by the operator, as prepared in Stage 01.

   ```bash
   source "$HOME/pki-lab/lab.env"
   ```

   ```bash
   ROOT_MOUNT="/media/$USER/TRACK2-ROOT"
   ```

   ```bash
   findmnt --mountpoint "$ROOT_MOUNT"
   ```

   ```bash
   openssl req -in "$LAB/xfer/x1-issuing.csr" -noout -verify -subject -text
   ```

   ```bash
   sha256sum "$LAB/xfer/x1-issuing.csr"
   ```

2. After checking the mount is the encrypted disk, initialize a dedicated root under its writable `root-state` parent. Do this once. Sign the intermediate CSR, copy out the public root, and record the root fingerprint separately. Enter the root's passphrase only when prompted.

   ```bash
   bash "$KIT/extensions/ca.sh" init "$ROOT_MOUNT/root-state/x1" X1-Root.dhrubotara.test
   ```

   ```bash
   bash "$KIT/extensions/ca.sh" sign-ca "$ROOT_MOUNT/root-state/x1" "$LAB/xfer/x1-issuing.csr" "$LAB/xfer/x1-issuing.pem"
   ```

   ```bash
   cp "$ROOT_MOUNT/root-state/x1/ca.pem" "$LAB/xfer/x1-root.pem"
   ```

   ```bash
   openssl x509 -in "$LAB/xfer/x1-root.pem" -noout -fingerprint -sha256
   ```

3. Unmount, lock and detach the encrypted volume before reconnecting per [Stage 02 C4](../02-ca.md#c4--export-public-files-and-take-the-root-offline). Transfer the two public certificates back to the Server. Keep a fingerprint-verified public root in the Client's `xfer/` for C2.

### C2 — Observe live service before and after renewal

1. Add `192.168.56.10 acme.dhrubotara.test` to the Client `/etc/hosts` (adjust reference IP if needed). Confirm the website works over trusted HTTPS with the extension root. Capture the original served serial; the second command reads only the peer's public certificate.

   ```bash
   sudoedit /etc/hosts
   ```

   ```bash
   curl --noproxy '*' --cacert "$LAB/xfer/x1-root.pem" -fsS https://acme.dhrubotara.test/
   ```

   ```bash
   openssl s_client -connect "$SERVER_IP:443" -servername acme.dhrubotara.test -verify_hostname acme.dhrubotara.test -verify_return_error -CAfile "$LAB/xfer/x1-root.pem" </dev/null | openssl x509 -noout -serial -dates
   ```

2. Start a one-second HTTPS probe in the Client terminal and ask the Server to arm S3's timer. Let it run through the reload, then stop with **Ctrl+C**. Retain failed requests as well as successes. Run the preceding serial command again. Evidence: old/new served serials, Certbot and timer output, and Client probe results. Claim no interruption only if your recorded probes all succeeded.

   ```bash
   bash "$KIT/extensions/probe.sh" acme.dhrubotara.test "$LAB/xfer/x1-root.pem" chain 90
   ```
