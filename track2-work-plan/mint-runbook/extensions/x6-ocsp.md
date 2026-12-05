# X6 — OCSP stapling under responder loss

**Pass:** Nginx supplies a verified OCSP staple for a dedicated TLS leaf, and the Client records new-handshake timing and acceptance under healthy and unavailable responder conditions. This is a controlled loss of the **Nginx-to-responder path**: HTTPS and the branch link stay up. Keep the core CRL design in place and compare outcomes with R7.

## Server setup

### S1 — Issue the test leaf and delegated responder certificate

1. Load the lab settings and create a disposable root and intermediate separate from the core hierarchy. The helper creates encrypted keys and separate certificate databases. Approve this extension's intermediate and enter the relevant passphrases at the prompts. Run once and preserve the counters. The dedicated intermediate is sent in the TLS chain, so the Client can construct the OCSP certificate ID. This root is a disposable fixture; the core root stays offline.

   ```bash
   source "$HOME/pki-lab/lab.env"
   ```

   ```bash
   install -d -m 700 "$LAB/extensions/x6"
   ```

   ```bash
   bash "$KIT/extensions/ca.sh" init "$LAB/extensions/x6/root" X6-Test-Root.dhrubotara.test
   ```

   ```bash
   bash "$KIT/extensions/ca.sh" intermediate "$LAB/extensions/x6/ca" X6-Test-Issuer.dhrubotara.test "$LAB/extensions/x6/root"
   ```

2. After approving both requests, issue the TLS leaf and the delegated responder certificate. The TLS leaf's AIA points to `http://127.0.0.1:8886/ocsp` **on the Server**. The responder certificate has only `OCSPSigning` extended key usage and doesn't need the CA private key to create responses. This is a single-leaf fixture; relying parties obtain status by stapling rather than asking a responder on their own loopback.

   ```bash
   bash "$KIT/extensions/ca.sh" issue "$LAB/extensions/x6/ca" site ocsp.dhrubotara.test ocsp_server
   ```

   ```bash
   bash "$KIT/extensions/ca.sh" issue "$LAB/extensions/x6/ca" responder x6-responder.dhrubotara.test responder
   ```

   ```bash
   openssl x509 -in "$LAB/extensions/x6/ca/leaves/site/cert.pem" -noout -serial -ext authorityInfoAccess,subjectAltName
   ```

   ```bash
   openssl x509 -in "$LAB/extensions/x6/ca/leaves/responder/cert.pem" -noout -ext extendedKeyUsage
   ```

### S2 — Configure Nginx and serve a fresh OCSP response

1. Build the served chain with the leaf first and its intermediate second. Build a separate trust bundle for Nginx to verify the responder; this includes both CA certificates. Install those files and the TLS key. Export only the public root to the Client and communicate its fingerprint separately. Do not install it globally.

   ```bash
   sudo install -d -m 755 /etc/track2-x6
   ```

   ```bash
   sudo install -m 600 "$LAB/extensions/x6/ca/leaves/site/key.pem" /etc/track2-x6/leaf.key
   ```

   ```bash
   cat "$LAB/extensions/x6/ca/leaves/site/cert.pem" "$LAB/extensions/x6/ca/ca.pem" > "$LAB/extensions/x6/leaf-chain.pem"
   ```

   ```bash
   cat "$LAB/extensions/x6/root/ca.pem" "$LAB/extensions/x6/ca/ca.pem" > "$LAB/extensions/x6/trust-chain.pem"
   ```

   ```bash
   sudo install -m 644 "$LAB/extensions/x6/leaf-chain.pem" /etc/track2-x6/leaf.pem
   ```

   ```bash
   sudo install -m 644 "$LAB/extensions/x6/trust-chain.pem" /etc/track2-x6/trust-chain.pem
   ```

   ```bash
   cp "$LAB/extensions/x6/root/ca.pem" "$LAB/xfer/x6-root.pem"
   ```

   ```bash
   openssl x509 -in "$LAB/xfer/x6-root.pem" -noout -fingerprint -sha256
   ```

2. Install and validate the standalone Nginx config on port `8446`. It mirrors the core TLS 1.3 policy and uses one worker so the test has one staple cache. If you use a different Server IP, adjust the installed `listen` address before testing. If your lab firewall is active, allow the Client to reach this Server port.

   ```bash
   sudo install -m 644 "$KIT/extensions/x6-nginx.conf" /etc/track2-x6/nginx.conf
   ```

   ```bash
   sudo nginx -t -c /etc/track2-x6/nginx.conf
   ```

3. Generate a fresh signed response from the issuance index, then start the single-leaf HTTP responder. Expect `Response verify OK`, the leaf's `good` status, and a `Next Update` about two minutes in the future. Share that UTC deadline with the Client. The Python responder reads the pre-signed DER file only; it neither signs nor reads keys. Leave it running in a dedicated Server terminal. If setup takes too long, regenerate from another terminal using the same command. The response is matched to the leaf by the verifier, using cryptographic identifiers.

   ```bash
   bash "$KIT/extensions/x6-refresh.sh"
   ```

   ```bash
   python3 "$KIT/extensions/x6-respond.py" "$LAB/extensions/x6/ca/response.der"
   ```

4. In a second Server terminal, check that the responder is listening on `127.0.0.1:8886` **before** enabling the TLS listener. A fetch attempted before the responder starts can cause Nginx to delay retries. Once both listeners are running, start Client C1.

   ```bash
   ss -lnt
   ```

   ```bash
   sudo systemd-run --unit=track2-x6-nginx /usr/sbin/nginx -g 'daemon off;' -c /etc/track2-x6/nginx.conf
   ```

### S3 — Simulate loss and restore the responder

1. Wait for Client C1 to show a verified staple and healthy timing samples. Then stop **only** the Python responder with **Ctrl+C**. Record UTC and leave Nginx running. A current cached staple may still be served during the outage. Don't reload to clear the cache while measuring its behavior.

   ```bash
   date -u
   ```

2. Once the Client has checked both cached and post-expiry behavior, inspect the X6 Nginx error log for responder contact errors where present. Generate a **new** signed response with the S2 refresh command, restart the same Python responder, and have the Client retest. Nginx can wait before it retries a failed fetch; allow for that backoff. If it would outlast the fresh response, reload just the extension instance with the second command. Label that intervention and allow a status-requesting warm-up connection to trigger a fetch. Stop the extension unit and the responder after collecting evidence.

   ```bash
   sudo tail -n 20 /var/log/nginx/track2-x6-error.log
   ```

   ```bash
   sudo nginx -s reload -c /etc/track2-x6/nginx.conf
   ```

   ```bash
   sudo systemctl stop track2-x6-nginx.service
   ```

## Client setup

### C1 — Check the healthy responder and collect a timing baseline

1. Load the Client lab settings and verify the transferred `x6-root.pem` fingerprint through the separate channel. Ensure curl is OpenSSL-backed and add `192.168.56.10 ocsp.dhrubotara.test` (or your lab Server IP) to the Client's `/etc/hosts` for hostname-based tools. The curl probe also pins the lab address explicitly with `--resolve`.

   ```bash
   source "$HOME/pki-lab/lab.env"
   ```

   ```bash
   openssl x509 -in "$LAB/xfer/x6-root.pem" -noout -fingerprint -sha256
   ```

   ```bash
   curl -V
   ```

   ```bash
   sudoedit /etc/hosts
   ```

2. Run a verified OpenSSL handshake that requests status. A first connection may show `no response sent` while Nginx fetches the staple. Run it again and record the staple's `good` status and `Next Update`. This command shows the staple and verifies the TLS certificate; it does not by itself require a good staple. The next probe does.

   ```bash
   openssl s_client -connect "$SERVER_IP:8446" -servername ocsp.dhrubotara.test -verify_hostname ocsp.dhrubotara.test -verify_return_error -CAfile "$LAB/xfer/x6-root.pem" -status </dev/null
   ```

3. Measure 10 separate verified HTTPS connections with `staple` mode (`curl --cert-status`). Expect `http=200` and `exit=0` after the cache is warm. Retain the raw results. Each curl process makes a new connection; `tls_ready - tcp` approximates handshake time, whereas `tls_ready` is cumulative. Record unsuccessful connections as failures, separate from timings for successful handshakes. Now tell the Server to stop the responder.

   ```bash
   bash "$KIT/extensions/probe.sh" ocsp.dhrubotara.test "$LAB/xfer/x6-root.pem" staple 10 | tee "$LAB/evidence/x6-healthy.txt"
   ```

### C2 — Measure responder outage and recovery

1. Immediately after the responder stops, collect 10 samples using the same Client policy. Record whether still-current cached status keeps the requests working. Wait until after the recorded `Next Update`; then collect another 10 attempts. For an absent staple, expect a nonzero curl result (commonly `91`) even though TCP connects. If a still-present stale response is accepted by the test client, record its timing and tolerance and continue until no staple is served or the verifier rejects it. Do not label an accepted response as fail-closed.

   ```bash
   bash "$KIT/extensions/probe.sh" ocsp.dhrubotara.test "$LAB/xfer/x6-root.pem" staple 10 | tee "$LAB/evidence/x6-outage-cached.txt"
   ```

   ```bash
   date -u
   ```

   ```bash
   bash "$KIT/extensions/probe.sh" ocsp.dhrubotara.test "$LAB/xfer/x6-root.pem" staple 10 | tee "$LAB/evidence/x6-outage-after-expiry.txt"
   ```

2. While no usable staple is served, run the chain-only control. It still verifies the hostname and CA chain; it doesn't require a staple. It should return `200`, demonstrating the failure is status-specific, not a dropped HTTPS connection. Contrast this with the R7 branch policy rather than claiming browsers always require a staple.

   ```bash
   bash "$KIT/extensions/probe.sh" ocsp.dhrubotara.test "$LAB/xfer/x6-root.pem" chain 3
   ```

3. After the Server restores the responder, wait for a fresh `Next Update` to appear and take another sample set with `staple` mode. Summarize successful handshake counts and typical times for both network conditions, status failures, cache behavior, and recovery. Record if Nginx was explicitly reloaded. Relate the cache/outage behavior to the core CRL-based policy.

   ```bash
   bash "$KIT/extensions/probe.sh" ocsp.dhrubotara.test "$LAB/xfer/x6-root.pem" staple 10 | tee "$LAB/evidence/x6-recovery.txt"
   ```
