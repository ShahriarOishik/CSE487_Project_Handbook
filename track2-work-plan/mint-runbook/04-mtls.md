# 04 — Enable branch mutual TLS, device enrollment, and storage

**Requirement:** R6. Complete the [Stage 03 checkpoint](03-https.md#3-save-the-stage-03-checkpoint) first. This stage makes the upload endpoint accept synthetic submissions only from enrolled devices with valid client certificates. The patient portal still needs no client certificate. The checkpoint requires all five R6 refusals to be logged, with no upload stored in any of the five cases.

| Order | Where to work | Handoff |
|---|---|---|
| 1 | [Server S1–S3](#1-server-setup) | Start the private backend and enable mTLS for the existing `branch-01` certificate. |
| 2 | [Client C1–C2](#2-client-setup) | Prove a valid upload and retry, then transfer five public fixture CSRs to the Server. |
| 3 | [Server S4](#s4--approve-the-test-certificates-and-stage-enrollment) | Issue five test certificates and return only their public `.pem` files. |
| 4 | [Client C3–C4](#c3--prepare-the-test-certificate-chains) | Assemble the chains and run the rejection tests; the Server captures evidence for each. |
| 5 | [Server S5](#s5--retire-temporary-enrollments-and-check-the-handoff) | Remove the expired and wrong-purpose enrollment rows; keep both revocation test identities enrolled. |
| 6 | [Client and Server: TC-07](#3-complete-the-revoked-certificate-test-tc-07) | Prove an already enrolled certificate works, revoke it, then prove the same certificate is refused with no write. |

Run one command block at a time. If you copied the kit earlier, add `stage04-device-map.sh` to `~/pki-lab/kit/` on the **Server** and `stage04-untrusted-ca.sh` to `~/pki-lab/kit/` on the **Client**. Keep the lab isolated and use only synthetic data. A **certificate** proves an identity and key; **enrollment** determines whether that authenticated device may submit. Nginx makes both decisions before sending a request to the application.

## 1. Server setup

### S1 — Check the HTTPS service and current CRLs

1. Load the lab settings. Do this again in any new terminal that needs `$LAB` or `$KIT`.

   ```bash
   source "$HOME/pki-lab/lab.env"
   ```

2. Confirm Nginx is active and healthy before changing the upload configuration. Expect `active` and a successful configuration test. This separates preexisting Stage 03 problems from new mTLS problems.

   ```bash
   systemctl is-active nginx
   ```

   ```bash
   sudo nginx -t
   ```

3. Check the two CRL dates. The issuing CRL covers branch leaves, and the root CRL covers the intermediate CA. Both `nextUpdate` values must still be in the future; otherwise even the valid branch credential can be refused. For a stale issuing CRL, start `track2-issuing` if it is stopped (see S4), then regenerate and publish using the next two commands. For a stale root CRL, follow [Stage 05 C5](05-lifecycle.md#c5--refresh-the-root-crl-offline-when-due). Check both clocks rather than changing them to create expired fixtures.

   ```bash
   openssl crl -in "$LAB/xfer/issuing.crl.pem" -noout -lastupdate -nextupdate
   ```

   ```bash
   openssl crl -in "$LAB/xfer/root.crl.pem" -noout -lastupdate -nextupdate
   ```

   If you need to refresh the issuing CRL:

   ```bash
   podman exec -it track2-issuing openssl ca -config /pki/issuing.cnf -gencrl -out /exchange/issuing.crl.pem
   ```

   ```bash
   bash "$KIT/publish-crls.sh"
   ```

4. Before enabling mTLS, record the existing disabled-submit configuration in the build log. The Stage 03 disabled include remains available in the kit if you need to restore it. Check that the CA-signed `branch-01.pem` is still in the Server exchange directory; S3 uses it to read the branch serial. The corresponding private key stays on the Client.

   ```bash
   openssl x509 -in "$LAB/xfer/branch-01.pem" -noout -subject -issuer -serial -dates
   ```

### S2 — Install the private upload backend

1. Check for a `pki-upload` account. If the first command says the user does not exist, run the second. It creates a dedicated service account without a home directory or interactive login. If the account already exists, confirm it belongs to this lab before reusing it.

   ```bash
   id pki-upload
   ```

   ```bash
   sudo useradd --system --no-create-home --shell /usr/sbin/nologin pki-upload
   ```

2. Create the directory for the application code, then install the Python file from the kit. The system Python provides SQLite support on the reference Mint setup; no separate database server is needed.

   ```bash
   sudo install -d -m 755 /opt/track2
   ```

   ```bash
   sudo install -m 644 "$KIT/upload-app.py" /opt/track2/upload-app.py
   ```

3. Install the service definition, tell systemd to read it, and enable and start the service. systemd creates the runtime and data directories. The application runs as `pki-upload` and uses a local Unix socket to receive requests from Nginx.

   ```bash
   sudo install -m 644 "$KIT/track2-upload.service" /etc/systemd/system/track2-upload.service
   ```

   ```bash
   sudo systemctl daemon-reload
   ```

   ```bash
   sudo systemctl enable --now track2-upload.service
   ```

4. Verify the service is active, the socket exists at `/run/track2-upload/app.sock`, and no new TCP listener was added for Python. On the reference Nginx installation the socket group is `www-data`, shared with the Nginx workers; restrict membership in this group. Expect the socket to be mode `660`. If the service did not start, read its journal before proceeding.

   ```bash
   sudo systemctl status track2-upload.service --no-pager
   ```

   ```bash
   sudo stat -c '%a %U:%G %F %n' /run/track2-upload /run/track2-upload/app.sock
   ```

   ```bash
   sudo ss -lntp
   ```

   ```bash
   sudo journalctl -u track2-upload.service -n 30 --no-pager
   ```

5. Read the SQLite record count as the service account. The connection is explicitly **read-only**: it cannot create or change the database. A new install starts at `0`; if repeating authorized tests later, record the actual starting count. Reuse this command on the Server before and after each test in C1 and C4.

   ```bash
   sudo -u pki-upload python3 -c 'import sqlite3; c=sqlite3.connect("file:/var/lib/track2-upload/uploads.db?mode=ro", uri=True); print(c.execute("SELECT count(*) FROM uploads").fetchone()[0])'
   ```

### S3 — Enroll the primary device and enable mTLS

1. Build a candidate enrollment map from the lab-issued `branch-01` certificate. The helper checks the certificate was signed by the expected issuer. Inspect the candidate file and confirm it has one row containing the certificate serial followed by `branch-01;`. Record the device owner, issuer, serial, purpose, approval and status in the enrollment table. The stable device name is `branch-01`; its serial changes on renewal. This lab uses one issuing CA for branch certificates; revisit serial-based enrollment before adding another issuer.

   ```bash
   bash "$KIT/stage04-device-map.sh" baseline > "$LAB/stage04-devices.map"
   ```

   ```bash
   cat "$LAB/stage04-devices.map"
   ```

2. Install that single-device map and the mTLS upload include. Do this on the first Stage 04 build; if you are revisiting the lab after Stage 05 renewal, preserve the existing active enrollments instead of reinstalling the initial map. The include requires a valid client certificate at the upload name, using the lab root and both CRLs. `/submit` also requires `POST` and an enrolled device, then replaces the request's device header with Nginx's verified identity before forwarding to the Unix socket.

   ```bash
   sudo install -m 644 "$LAB/stage04-devices.map" /etc/nginx/pki/devices.map
   ```

   ```bash
   sudo install -m 644 "$KIT/nginx-upload-mtls.conf" /etc/nginx/pki/upload-mode.conf
   ```

3. Validate the new configuration. **Only if it succeeds**, reload Nginx and check its status. This keeps the same HTTPS listeners and TLS policy as Stage 03 while adding client authentication on the upload site. If the test fails, fix the reported file and line before reloading. If you need to restore the initial closed endpoint, install `nginx-upload-disabled.conf` over `upload-mode.conf`, then validate and reload.

   ```bash
   sudo nginx -t
   ```

   ```bash
   sudo systemctl reload nginx
   ```

   ```bash
   systemctl is-active nginx
   ```

4. Keep a Server terminal available for evidence. The access log shows the HTTP status, certificate verification result, serial and test ID. The error log explains certificate failures, which can occur before the request reaches the app. The application journal distinguishes stored and duplicate requests. Check all three around each test, and record UTC timestamps to correlate cases that never reach HTTP. Do not copy credentials or request bodies into the evidence.

   ```bash
   date -u
   ```

   ```bash
   sudo tail -n 20 /var/log/nginx/pki-upload-access.log /var/log/nginx/pki-upload-error.log
   ```

   ```bash
   sudo journalctl -u track2-upload.service -n 20 --no-pager
   ```

   If a verified request returns `502`, recheck the socket path/permissions in S2 and the Nginx error log. If a valid device returns `403`, compare its certificate serial in the access log to `devices.map`. If the Server reports an incomplete issuer chain, check that the Client sends leaf first and intermediate second. Now move to [Client C1](#c1--prove-the-authorized-upload-and-retry).

### S4 — Approve the test certificates and stage enrollment

1. After Client C2 sends the five CSRs, load the Stage 02 helper. Review the identity, key profile and independently supplied digest for each file using [Stage 02 S5](02-ca.md#s5--review-test-refusal-and-issue-the-four-leaves). Record the actual approval references, including the test-only expired certificate and the server-only certificate. Never backdate the guest clocks to create the expired case.

   ```bash
   source "$KIT/ca-workflow.sh"
   ```

2. If the issuing container was stopped, start it. This is the existing CA and keeps its database, serials and status history.

   ```bash
   podman start track2-issuing
   ```

3. Issue the five approved certificates, one at a time. Replace the sample `APR-xxx` values with your records. Each command prompts for the reviewer-recorded CSR digest and the issuing CA passphrase. `branch-expired` is backdated to end yesterday by the existing fixture profile; `wrong-type` is valid for server use only; `branch-unenrolled` has a normal client certificate but will have no enrollment row. Keep `branch-revoke` valid until the TC-07 baseline succeeds and reserve `branch-demo` for the live revocation clip.

   ```bash
   approve_and_issue branch-expired branch branch-expired.dhrubotara.test APR-011
   ```

   ```bash
   approve_and_issue branch-unenrolled branch branch-unenrolled.dhrubotara.test APR-012
   ```

   ```bash
   approve_and_issue branch-revoke branch branch-revoke.dhrubotara.test APR-013
   ```

   ```bash
   approve_and_issue branch-demo branch branch-demo.dhrubotara.test APR-014
   ```

   ```bash
   approve_and_issue wrong-type server wrong-type.dhrubotara.test APR-015
   ```

4. Generate and review the **test** map. It keeps `branch-01`, adds the two future revocation fixtures, and temporarily includes `branch-expired` and `wrong-type`. Those two temporary rows isolate certificate validity and purpose: if their TLS verification were valid, enrollment alone would not explain the rejection. Leave `branch-unenrolled` out. The helper creates a complete candidate rather than appending duplicate rows on a repeat.

   ```bash
   bash "$KIT/stage04-device-map.sh" test > "$LAB/stage04-devices.map"
   ```

   ```bash
   cat "$LAB/stage04-devices.map"
   ```

5. Install the reviewed test map, validate the configuration and reload only after a successful validation. **Transfer Server → Client:** copy only `branch-expired.pem`, `branch-unenrolled.pem`, `branch-revoke.pem`, `branch-demo.pem`, and `wrong-type.pem` from Server `xfer/` into Client `xfer/`. Disconnect the exchange and continue at [Client C3](#c3--prepare-the-test-certificate-chains).

   ```bash
   sudo install -m 644 "$LAB/stage04-devices.map" /etc/nginx/pki/devices.map
   ```

   ```bash
   sudo nginx -t
   ```

   ```bash
   sudo systemctl reload nginx
   ```

### S5 — Retire temporary enrollments and check the handoff

1. After Client C4 finishes, generate and inspect the operational map. It should retain `branch-01`, `branch-revoke` and `branch-demo`, and remove the expired and wrong-type rows. This cleanup does not revoke or delete any certificate. Keep the `branch-revoke` enrollment in place throughout TC-07 so its rejection is attributable to revocation.

   ```bash
   bash "$KIT/stage04-device-map.sh" operational > "$LAB/stage04-devices.map"
   ```

   ```bash
   cat "$LAB/stage04-devices.map"
   ```

2. Install the inspected map, check Nginx, then reload only after validation. Save the final enrollment table and note which identities are short-lived demo fixtures. The enrollment used in this stage must not replace `branch-01-v2` after Stage 05 rotates the device certificate.

   ```bash
   sudo install -m 644 "$LAB/stage04-devices.map" /etc/nginx/pki/devices.map
   ```

   ```bash
   sudo nginx -t
   ```

   ```bash
   sudo systemctl reload nginx
   ```

## 2. Client setup

### C1 — Prove the authorized upload and retry

1. Load the Client settings and confirm the leaf chain and local key from Stage 02 exist. The script uses the lab root to trust the Server and downloads signed status before submitting. The Server performs a separate check of the Client's certificate. Keep both checks enabled.

   ```bash
   source "$HOME/pki-lab/lab.env"
   ```

   ```bash
   ls -ld "$LAB/public/root.pem" "$LAB/public/branch-01.chain.pem" "$LAB/keys/branch-01.key"
   ```

2. Set a run ID in this terminal so repeated attempts don't reuse an older submission ID. Ask the Server operator to take the S2 starting count. Then submit the synthetic payload with the enrolled device (TC-14). Expect HTTP `201`, a `branch-01/...` receipt and `stored: true`. The Server count must rise by exactly one, and the access log must show the verified device's serial.

   ```bash
   RUN_ID=$(date -u +%Y%m%d%H%M%S)
   ```

   ```bash
   bash "$KIT/branch-submit.sh" branch-01 "first-$RUN_ID" TC-14
   ```

3. Retry with the **same** submission ID (TC-25). Expect HTTP `200`, the same receipt and `stored: false`. Ask the Server operator to verify that the count did not rise again and the app log shows `duplicate`.

   ```bash
   bash "$KIT/branch-submit.sh" branch-01 "first-$RUN_ID" TC-25
   ```

4. Verify the portal works without sending a client certificate. Expect HTTP `200`. If the branch script fails before reaching the upload server, check whether it printed an unavailable or stale CRL error. Refresh the CRLs on the Server before attributing the result to mTLS.

   ```bash
   curl --noproxy '*' --cacert "$LAB/public/root.pem" -i "https://$PORTAL/"
   ```

### C2 — Create the five public requests for disposable certificates

1. Load the Stage 02 helper. Each request is created with a distinct local key. The helper refuses to overwrite existing keys or CSRs, so inspect an interrupted run instead of regenerating keys that already have signed certificates.

   ```bash
   source "$KIT/ca-workflow.sh"
   ```

2. Create the expired-client request. The CA will set its intentionally past validity; the CSR itself does not specify an expiry.

   ```bash
   make_leaf_csr branch-expired branch-expired.dhrubotara.test
   ```

3. Create the unenrolled-client request. Its certificate should be valid; the separate enrollment check is what will refuse it.

   ```bash
   make_leaf_csr branch-unenrolled branch-unenrolled.dhrubotara.test
   ```

4. Create two distinct requests. Use `branch-revoke` for TC-07 and reserve `branch-demo` for live revocation during the demo.

   ```bash
   make_leaf_csr branch-revoke branch-revoke.dhrubotara.test
   ```

   ```bash
   make_leaf_csr branch-demo branch-demo.dhrubotara.test
   ```

5. Create the wrong-type request. The approved CA profile for this fixture is `server`, with a distinct test-only name. This certificate will be presented as a branch client in the purpose check.

   ```bash
   make_leaf_csr wrong-type wrong-type.dhrubotara.test
   ```

6. Record the five digests and share them with the reviewer through your agreed verification channel. **Transfer Client → Server:** copy only the five named `.csr` files from Client `xfer/` into Server `xfer/`. Do not copy `keys/`. Disconnect the exchange and go to [Server S4](#s4--approve-the-test-certificates-and-stage-enrollment).

   ```bash
   sha256sum "$LAB/xfer/"{branch-expired,branch-unenrolled,branch-revoke,branch-demo,wrong-type}.csr
   ```

### C3 — Prepare the test certificate chains

1. After Server S4, check that all five returned certificates are present. For each label, compare the certificate's public key against the Client key using the second and third commands (change `label` each time). Expect `PASS` for every pair before assembling its chain. If this is a new terminal, reload the lab settings and the `ca-workflow.sh` helper first.

   ```bash
   ls -l "$LAB/xfer/"{branch-expired,branch-unenrolled,branch-revoke,branch-demo,wrong-type}.pem
   ```

   ```bash
   label=branch-expired
   ```

   ```bash
   check_certificate_key key "$LAB/keys/$label.key" "$LAB/xfer/$label.pem"
   ```

2. Build each `.chain.pem` file. The Client sends the leaf followed by its issuing CA so the Server can validate up to the separately trusted root. The filenames match what `branch-submit.sh` will load.

   ```bash
   cat "$LAB/xfer/branch-expired.pem" "$LAB/public/issuing.pem" > "$LAB/public/branch-expired.chain.pem"
   ```

   ```bash
   cat "$LAB/xfer/branch-unenrolled.pem" "$LAB/public/issuing.pem" > "$LAB/public/branch-unenrolled.chain.pem"
   ```

   ```bash
   cat "$LAB/xfer/branch-revoke.pem" "$LAB/public/issuing.pem" > "$LAB/public/branch-revoke.chain.pem"
   ```

   ```bash
   cat "$LAB/xfer/branch-demo.pem" "$LAB/public/issuing.pem" > "$LAB/public/branch-demo.chain.pem"
   ```

   ```bash
   cat "$LAB/xfer/wrong-type.pem" "$LAB/public/issuing.pem" > "$LAB/public/wrong-type.chain.pem"
   ```

3. Make a separate disposable untrusted CA on the Client **once**. Its files are only for TC-02 and never go into a trust store. Apply private file permissions before generating test keys. If the generation command reports that a file already exists, inspect and reuse the intact fixture; do not overwrite it.

   ```bash
   umask 077
   ```

   ```bash
   bash "$KIT/stage04-untrusted-ca.sh"
   ```

4. Create a distinct client key and CSR for that CA. Write a test client profile with `clientAuth` only, sign the CSR with the disposable CA and assemble the separate chain. The certificate has the right client purpose but the Server does not trust its issuer.

   ```bash
   make_leaf_csr branch-untrusted branch-untrusted.dhrubotara.test
   ```

   ```bash
   printf 'basicConstraints=critical,CA:false\nkeyUsage=critical,digitalSignature\nextendedKeyUsage=clientAuth\n' > "$LAB/public/untrusted.ext"
   ```

   ```bash
   openssl x509 -req -in "$LAB/xfer/branch-untrusted.csr" -days 7 -sha256 -CA "$LAB/public/untrusted-ca.pem" -CAkey "$LAB/keys/untrusted-ca.key" -CAcreateserial -extfile "$LAB/public/untrusted.ext" -out "$LAB/public/branch-untrusted.pem"
   ```

   ```bash
   cat "$LAB/public/branch-untrusted.pem" "$LAB/public/untrusted-ca.pem" > "$LAB/public/branch-untrusted.chain.pem"
   ```

5. Confirm what the fixture tests. The first verification should say `OK` with its own temporary CA. The second should fail when using the lab root. A failure of both commands means this is not a clean untrusted-issuer fixture.

   ```bash
   openssl verify -purpose sslclient -CAfile "$LAB/public/untrusted-ca.pem" "$LAB/public/branch-untrusted.pem"
   ```

   ```bash
   openssl verify -purpose sslclient -CAfile "$LAB/public/root.pem" -untrusted "$LAB/public/untrusted-ca.pem" "$LAB/public/branch-untrusted.pem"
   ```

### C4 — Test one refusal at a time

1. Refresh the Client's status cache while the Server is healthy. This lets the test without a client certificate still verify the Server's certificate and current revocation status. Set a fresh run ID if you opened a new terminal or are starting a new evidence run.

   ```bash
   bash "$KIT/refresh-status.sh" --require-live "$LAB/branch-status"
   ```

   ```bash
   RUN_ID=$(date -u +%Y%m%d%H%M%S)
   ```

2. For **each** test below: ask the Server operator to record the S2 count first; record the UTC time and test ID; run one request; then collect the S3 access/error log and another count. Expect no receipt and **no change** in row count. TLS failures can appear as a client alert or HTTP `400`; the logged reason is what distinguishes cases. An outage, inability to load a local key, or Client-side CRL failure before reaching Nginx does not count as a Server refusal.

   ```bash
   date -u
   ```

3. **TC-15 — no client certificate.** The command uses the Server trust and CRL files but sends no client cert/key. The upload site's log should show that the required certificate was missing.

   ```bash
   curl --noproxy '*' --cacert "$LAB/public/root.pem" --crlfile "$LAB/branch-status/crls.pem" -isS --fail-with-body -H 'X-Test-Id: TC-15' -H 'Content-Type: application/json' --data "{\"submission_id\":\"missing-$RUN_ID\",\"synthetic_sample\":\"SYNTHETIC-001\"}" "https://$UPLOAD/submit"
   ```

4. **TC-02 — untrusted issuer.** Present the client-purpose certificate from the separate test CA. With central CRL checking, the Server may log `unable to get certificate CRL` for the unknown issuer rather than `unknown CA`. Pair that with C3's independent trust check. If the log says no certificate was presented, investigate what the client actually sent before calling it an untrusted-chain pass.

   ```bash
   bash "$KIT/branch-submit.sh" branch-untrusted "untrusted-$RUN_ID" TC-02
   ```

5. **TC-06 — expired client certificate.** Check its recorded expiry; it must be in the past. Its temporary enrollment is present, so expect a certificate-expired rejection rather than an enrollment rejection.

   ```bash
   openssl x509 -in "$LAB/xfer/branch-expired.pem" -noout -dates
   ```

   ```bash
   bash "$KIT/branch-submit.sh" branch-expired "expired-$RUN_ID" TC-06
   ```

6. **TC-16 — wrong certificate purpose.** Present the server-only certificate as the client. Expect `unsuitable certificate purpose` in the Server log; its temporary enrollment isolates that check. Stage 02 tested the reverse direction (using a branch client certificate as a server certificate).

   ```bash
   bash "$KIT/branch-submit.sh" wrong-type "wrong-type-$RUN_ID" TC-16
   ```

7. **TC-26 — valid but unenrolled device.** The certificate should pass TLS verification, then the request should receive `403` with `verify=SUCCESS` in the Nginx access log and no write. This proves that trusting the issuer alone is insufficient for upload authorization.

   ```bash
   bash "$KIT/branch-submit.sh" branch-unenrolled "unenrolled-$RUN_ID" TC-26
   ```

8. **Positive control after the refusals.** Use a new submission ID and the known enrolled device. Expect HTTP `201` and exactly one new row. This confirms the negative cases did not merely fail because the endpoint was down. Return to [Server S5](#s5--retire-temporary-enrollments-and-check-the-handoff) to remove the two temporary enrollment rows.

   ```bash
   bash "$KIT/branch-submit.sh" branch-01 "control-$RUN_ID" TC-14
   ```

## 3. Complete the revoked-certificate test (TC-07)

Use the same `branch-revoke` certificate **before and after** the revocation. Keep its enrollment entry in place. Do not use `branch-demo` here; the presentation needs a separate still-valid certificate for the live revocation.

1. **Client:** set a fresh run ID. Confirm the Server has current CRLs and take the initial SQLite row count using S2. Submit with `branch-revoke`. Expect `201`, a receipt identifying `branch-revoke`, and exactly one new row. Record the new count as the baseline for the refusal.

   ```bash
   RUN_ID=$(date -u +%Y%m%d%H%M%S)
   ```

   ```bash
   bash "$KIT/branch-submit.sh" branch-revoke "rev-before-$RUN_ID" TC-07
   ```

2. **Server:** independently approve the test revocation. Record the certificate serial, approval time, reason and approver. Use the existing `track2-issuing` container (start it if stopped as in S4). Select the certificate's serial, then revoke that certificate in the CA database. Enter the issuing-key passphrase when prompted.

   ```bash
   serial=$(openssl x509 -in "$LAB/xfer/branch-revoke.pem" -noout -serial)
   ```

   ```bash
   date -u
   ```

   ```bash
   podman exec -it track2-issuing openssl ca -config /pki/issuing.cnf -revoke /exchange/branch-revoke.pem -crl_reason cessationOfOperation
   ```

3. **Server:** confirm the CA reports the expected serial as `Revoked (R)`. OpenSSL can return exit status `1` for that result, so check the text and run the next command separately. Then generate a higher-numbered CRL and run the publisher. The publisher verifies the signatures and freshness, replaces Nginx's local CRL bundle, reloads Nginx, and publishes the public CRLs. Record the CRL number and publication time. Do not remove the device's enrollment row or stop the backend.

   ```bash
   podman exec track2-issuing openssl ca -config /pki/issuing.cnf -status "${serial#*=}"
   ```

   ```bash
   podman exec -it track2-issuing openssl ca -config /pki/issuing.cnf -gencrl -out /exchange/issuing.crl.pem
   ```

   ```bash
   bash "$KIT/publish-crls.sh"
   ```

   ```bash
   date -u
   ```

4. **Client:** immediately retry with the same certificate and a **new submission ID**. Expect refusal, no receipt, and a Server log identifying `certificate revoked`. **Server:** repeat the read-only count and log commands from S2/S3 before running the next positive control. The count must still equal the baseline from step 1. Record the time from approval to refusal; [Stage 05 S1](05-lifecycle.md#s1--check-revocation-evidence-and-keep-the-crls-current) sets the staffed-lab target of five minutes. A transport error or a refusal due to missing enrollment does not prove revocation.

   ```bash
   bash "$KIT/branch-submit.sh" branch-revoke "rev-after-$RUN_ID" TC-07
   ```

5. **Client:** submit once with the unaffected `branch-01` certificate. Expect `201` and exactly one new row. This confirms the previous refusal wasn't a general upload outage. Keep the revoked certificate for the already-revoked demo case and the distinct, valid `branch-demo` certificate for the live revocation clip.

   ```bash
   bash "$KIT/branch-submit.sh" branch-01 "rev-control-$RUN_ID" TC-14
   ```

## 4. Save the Stage 04 checkpoint

- [ ] **Server setup:** Nginx is the only network-facing upload service; the backend runs as `pki-upload`, uses its Unix socket, and requires an authenticated, enrolled device to write.
- [ ] **Positive cases:** TC-14 records one stored request; TC-25 records the duplicate receipt without another row. The patient portal still works without a client certificate.
- [ ] **Five R6 refusals:** TC-15 missing, TC-02 untrusted, TC-06 expired, TC-07 revoked and TC-16 wrong type each have the observed reason and unchanged counts. TC-26 additionally shows that a valid but unenrolled device is refused.
- [ ] **Stage 05 handoff:** the expired and wrong-type rows are removed. `branch-revoke` is revoked; `branch-demo` is still valid and enrolled for the live demo. Save TC-07's timings and CRL metadata for R7.

**Gate:** R6 is complete when all five refusal tests pass on the Mint lab. Continue to [Stage 05 — Certificate lifecycle](05-lifecycle.md) for renewal, expiry warnings and outage drills.
