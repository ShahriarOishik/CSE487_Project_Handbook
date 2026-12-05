# 05 — Operate the PKI: revocation, expiry, renewal, and outages

**Requirements:** R7 and R9. Start after the [Stage 04 checkpoint](04-mtls.md#4-save-the-stage-04-checkpoint). Use one command block at a time and check the result before continuing. Each new terminal needs the lab settings. Keep guest clocks accurate; the expiry and outage drills use lab fixtures rather than changing the clock.

| Order | Where to work | What to hand off |
|---|---|---|
| 1 | [Server S1–S2](#1-server-setup), then [Client C1](#2-client-setup) | Check both CRLs and confirm the expiry alerts. If the root CRL is due, do C5 and return the new public CRL to S1. |
| 2 | Client C2 → Server S3 → Client C3 → Server S4 → Client C3 | Transfer `branch-01-v2.csr` to the Server, then return `branch-01-v2.pem`. Retire the old certificate only after the replacement works. |
| 3 | Server S5 and Client C4 together | Run the status-only outage and recovery in the numbered order in C4. |
| 4 | Server S6 and Client C6 | Save key-management evidence and run the branch-link drill. The signed-report part needs [Stage 06](06-pdf.md). |

### Record the revocation policy for R7

| Verifier | When status is unavailable or stale | Why / evidence |
|---|---|---|
| Server checking branch certificates | Nginx uses its local signed CRLs. Unavailable HTTP publication does not invalidate the local copies. It refuses a new connection's client certificate if the required CRL is stale or the certificate is revoked. | A branch cannot upload on unknown or revoked status. Use TC-07 and TC-17. |
| Branch checking the upload server | Refresh both CRLs before each submission. If publication is unavailable, allow only an already verified, still-current cache; stop before sending the POST when either CRL expires or there is no usable cache. Reject invalid status even if it was reachable. | A short outage need not stop a branch that still has current signed status. A newly revoked upload-server cert could be missed for the remainder of the issuing CRL's four-hour validity. Explain this trade-off using TC-17. |
| Doctor checking a signed PDF | The verifier requires a successful status fetch and current signed CRLs. If status is unavailable, it reports `NOT VERIFIED`; the report must not be relied on until an approved verification path is available. | Avoid treating an unknown signer status as trustworthy. Stage 06 tests the PDF verifier. |
| Firefox patient view | The Firefox demo checks ordinary HTTPS trust, hostname, and validity. The guide does not configure it to enforce these private CRLs. | Document this as a browser limitation; use the controlled branch/PDF verifiers for the revocation evidence. |

Record the chosen policy and its rationale in A4 and the certificate policy. An expired CRL ends the cache window; the four hours are measured from CRL issuance, not from when the link failed.

## 1. Server setup

### S1 — Check revocation evidence and keep the CRLs current

1. Load the Server lab settings. Reuse the [Stage 04 TC-07 results](04-mtls.md#3-complete-the-revoked-certificate-test-tc-07): acceptance before revocation, refusal after the new CRL, a matching Nginx reason, and no additional row. The staffed-lab target is **five minutes from approval to refusal on a new connection**. Record elapsed time against that target. Keep `branch-demo` valid for the live demo; already-started requests cannot be undone by a CRL.

   ```bash
   source "$HOME/pki-lab/lab.env"
   ```

2. Nominate a status operator. At the start of every lab session and about every two hours while operating, inspect both CRLs. `nextUpdate` must be in the future. The issuing CRL lasts four hours; the root CRL lasts 30 days. Record the number and schedule the root refresh by day 20. Manual refresh is a lab limitation; record who covers it and what happens if nobody is available.

   ```bash
   openssl crl -in "$LAB/xfer/issuing.crl.pem" -noout -lastupdate -nextupdate -crlnumber
   ```

   ```bash
   openssl crl -in "$LAB/xfer/root.crl.pem" -noout -lastupdate -nextupdate -crlnumber
   ```

3. When the issuing CRL is due, generate a new **regular** CRL, then publish it. These same two commands restore normal status after the outage drill. If the issuing container is stopped, start it first using the first command below. Enter the issuing-key passphrase only when asked. The publisher verifies both CRLs, replaces Nginx's local bundle, reloads Nginx, and updates the public files. If it reports an error, fix it before counting any upload evidence.

   ```bash
   podman start track2-issuing
   ```

   ```bash
   podman exec -it track2-issuing openssl ca -config /pki/issuing.cnf -gencrl -out /exchange/issuing.crl.pem
   ```

   ```bash
   bash "$KIT/publish-crls.sh"
   ```

4. When the root CRL is due, ask the root custodian to follow [Client C5](#c5--refresh-the-root-crl-offline-when-due). Bring the new `root.crl.pem` into the Server's `xfer/` and verify its signature against the existing, fingerprint-verified root. Check its number is higher than the one recorded in S1. Refresh the issuing CRL too if needed, then run the publisher above. Never restore older CA counters or status files to make a failed test pass.

   ```bash
   openssl crl -in "$LAB/xfer/root.crl.pem" -CAfile "$LAB/public/root.pem" -verify -noout -lastupdate -nextupdate -crlnumber
   ```

### S2 — Set up Server expiry monitoring

1. Create the Server certificate inventory. Each row is `certificate path<TAB>warning days<TAB>owner`. The chain files begin with their TLS leaf. Replace the owner labels with roles assigned to named operators; when replacing a certificate in Nginx, keep its monitored public copy in sync with the deployed chain. On a repeat run, review an existing inventory before replacing it.

   ```bash
   printf 'public/root.pem\t90\tca-it\npublic/issuing.pem\t30\tca-it\npublic/portal.chain.pem\t14\tserver-it\npublic/upload.chain.pem\t14\tserver-it\npublic/signer.pem\t14\tsigning-it\n' > "$LAB/expiry-inventory.tsv"
   ```

2. Run a baseline check. Expect an `OK` line per current certificate outside its warning window. Investigate unreadable files or genuine warnings; do not discard warnings just to get a clean demo.

   ```bash
   bash "$KIT/check-expiry.sh"
   ```

3. Install the **user** systemd units. These run under the Mint lab account and write to its operator inbox and user journal. Use the normal desktop terminal, without `sudo`. The timer runs daily while the user manager is available; a powered-off VM cannot send alerts.

   ```bash
   install -d "$HOME/.config/systemd/user"
   ```

   ```bash
   install -m 644 "$KIT/track2-expiry.service" "$KIT/track2-expiry.timer" "$HOME/.config/systemd/user/"
   ```

   ```bash
   systemctl --user daemon-reload
   ```

   ```bash
   systemctl --user enable --now track2-expiry.timer
   ```

4. Start one immediate check and inspect the timer and service journal. Expect a listed timer with a next run, and a successful one-shot execution. Record the timer and who checks the inbox. The actual warning drill is on the Client in C1.

   ```bash
   systemctl --user start track2-expiry.service
   ```

   ```bash
   systemctl --user list-timers track2-expiry.timer
   ```

   ```bash
   journalctl --user -u track2-expiry.service -n 20 --no-pager
   ```

### S3 — Approve and enroll the replacement branch certificate

1. After C2 transfers `branch-01-v2.csr`, load the CA helper and inspect the request. Expect a valid signature, the exact existing device identity `branch-01.dhrubotara.test`, and a 2048-bit RSA public key. Compare the SHA-256 digest to the one independently recorded by the Client and reviewer. Confirm the issuer has enough validity for another 90-day leaf before signing.

   ```bash
   source "$KIT/ca-workflow.sh"
   ```

   ```bash
   openssl req -in "$LAB/xfer/branch-01-v2.csr" -noout -verify -subject -text
   ```

   ```bash
   sha256sum "$LAB/xfer/branch-01-v2.csr"
   ```

   ```bash
   openssl x509 -in "$LAB/public/issuing.pem" -noout -enddate
   ```

2. Confirm `track2-issuing` is running (start it per S1 if needed) and issue with the actual approval reference in place of `APR-021`. At the prompts, use the approved digest and issuing CA passphrase. Compare both certificates' serials and record them. The identity is unchanged but the serial and key change.

   ```bash
   podman ps --filter name=track2-issuing
   ```

   ```bash
   approve_and_issue branch-01-v2 branch branch-01.dhrubotara.test APR-021
   ```

   ```bash
   openssl x509 -in "$LAB/xfer/branch-01.pem" -noout -serial -subject -dates
   ```

   ```bash
   openssl x509 -in "$LAB/xfer/branch-01-v2.pem" -noout -serial -subject -dates
   ```

3. Open the device map and add one line using the **new** serial (just the characters after `serial=`) followed by a space and `branch-01;`. Keep the old serial's row during the overlap and leave the other identities alone. If the new row is already present, do not duplicate it. This lets both valid credentials map to the same stable device during the switch.

   ```bash
   sudoedit /etc/nginx/pki/devices.map
   ```

4. Verify the map and Nginx configuration, then reload only if the test succeeds. Transfer only `branch-01-v2.pem` into the Client's `xfer/` and wait for C3 to confirm the replacement works before moving to S4.

   ```bash
   sudo cat /etc/nginx/pki/devices.map
   ```

   ```bash
   sudo nginx -t
   ```

   ```bash
   sudo systemctl reload nginx
   ```

### S4 — Retire the old certificate after the Client switches

1. Once C3 confirms the replacement works and the independent reviewer approves retiring the old certificate, record the approval time and reason. Revoke **only** the old `branch-01.pem` as `superseded`; do not revoke `branch-01-v2.pem`. Leave the old enrollment row in place until the negative test so the rejection can be attributed to the CRL. If the replacement failed, pause here and keep the still-valid, unrevoked old credential during troubleshooting.

   ```bash
   podman exec -it track2-issuing openssl ca -config /pki/issuing.cnf -revoke /exchange/branch-01.pem -crl_reason superseded
   ```

2. Generate and publish the regular issuing CRL using the two commands in S1. Ask the Client to run the final two C3 tests. Check the Server log for `certificate revoked` on the old serial, unchanged row count for that refusal, and success on the replacement serial. Use the [Stage 04 row count](04-mtls.md#s2--install-the-private-upload-backend) and [Server logs](04-mtls.md#s3--enroll-the-primary-device-and-enable-mtls).
3. Remove **only the old serial's row** from the device map. Confirm the replacement still maps to `branch-01`. Validate Nginx and reload only after validation. Keep the old certificate and key as controlled fixtures if needed for evidence, with a recorded retirement/disposal plan. Never reinstate a revoked credential or roll back the CA database.

   ```bash
   sudoedit /etc/nginx/pki/devices.map
   ```

   ```bash
   sudo nginx -t
   ```

   ```bash
   sudo systemctl reload nginx
   ```

### S5 — Control the status-only outage (TC-17)

Do this only after renewal, during an agreed test window. Keep a working Server console open. The three-minute issuing CRL deliberately becomes stale during the drill, so keep the recovery commands at hand. The Client steps in C4 say when to run each of the three actions below. Record the [Stage 04 row count](04-mtls.md#s2--install-the-private-upload-backend) and [Nginx logs](04-mtls.md#s3--enroll-the-primary-device-and-enable-mtls) around each blocked attempt.

1. **Action A — publish short-lived status.** Start with a current root CRL. Generate a new issuing CRL valid for 180 seconds and publish it. Record its number and `nextUpdate` in UTC. Tell the Client operator the deadline so they can prime the cache and test before expiry.

   ```bash
   podman exec -it track2-issuing openssl ca -config /pki/issuing.cnf -gencrl -crlsec 180 -out /exchange/issuing.crl.pem
   ```

   ```bash
   bash "$KIT/publish-crls.sh"
   ```

   ```bash
   openssl crl -in "$LAB/xfer/issuing.crl.pem" -noout -nextupdate -crlnumber
   ```

2. **Action B — stop status publication only.** Wait for the Client to confirm it cached the short CRL and got a successful baseline upload. This flag makes only the status virtual host return `503`; keep the network, HTTPS and app running.

   ```bash
   sudo touch /var/lib/track2-status-offline
   ```

3. **Action C — restore status.** After the Client proves both stale-status outcomes, generate a fresh **regular four-hour** CRL with S1's command (without `-crlsec`) and run the publisher while the flag is still in place. Verify the publish succeeded, then remove the flag and tell the Client to run the recovery check. If you miss the test interval, restore normal status this way and use a new, higher-numbered short CRL on the next attempt.

   ```bash
   sudo rm -f /var/lib/track2-status-offline
   ```

### S6 — Record key management and test access (R9 / TC-20)

1. Finish the key inventory with a row for each actual key or key type, including the root, issuer, portal, upload, each branch device, report signer and disposable fixtures. Use these columns: `key | creation | custodian | storage/permissions | backup or reissue | rotation trigger | compromise action | who gets notified`. Keep encrypted offline CA backups with their matching database and counters if backing them up. Leaf keys can be reissued instead of backed up if the inventory explains the recovery time. Keep key material, passphrases and secret-bearing snapshots out of the report and exchange.
2. Write incident steps for each case. **Leaf**: suspend use, preserve sanitized evidence, revoke through the issuer, publish, reissue from a new key, verify deployment and notify the owner and affected recipients. **Issuing CA**: stop using it; have the offline root revoke it and publish a fresh root CRL; build a new intermediate and replace affected leaves and relying-party chain material. **Root**: replace the trust anchor via an independent verification channel and rebuild the hierarchy. For each runbook, name the decision maker, fallback approver, notification recipients and who confirms recovery. For compromised PDF signers, say how recipients learn which previous reports to recheck.
3. Check that the upload account cannot read the portal or upload TLS key. Each `test ! -r` should succeed silently. Record the account, outcome and file modes as TC-20 without showing key contents.

   ```bash
   sudo -u pki-upload test ! -r /etc/nginx/pki/portal.key
   ```

   ```bash
   sudo -u pki-upload test ! -r /etc/nginx/pki/upload.key
   ```

   ```bash
   sudo stat -c '%a %U:%G %n' /etc/nginx/pki/{portal,upload}.key
   ```

4. Record ordinary renewal procedures for the other profiles. For **portal/upload**, use a fresh key and the same approved hostname, verify the new key/cert match and chain, install the paired files per [Stage 03](03-https.md), validate and reload Nginx, and check the new serial from the Client before retiring the old leaf. Update the monitored chain. For the **PDF signer**, renew with a new key and the approved document-signing profile, verify a test PDF per [Stage 06](06-pdf.md), update the monitored leaf, and document what happens to prior reports under the current-status policy. For a planned **issuer or root rollover**, have the custodians schedule new CA state and a staged transfer of chain/trust and status data before expiry. Document who stages and verifies the replacement, when old trust is removed, and how new connections and PDFs will be checked. This lab exercises branch renewal end to end; CA rollover is a written procedure.

## 2. Client setup

### C1 — Set up branch expiry monitoring and observe a warning (TC-08)

1. Load the lab settings and create the branch inventory. Monitor `branch-01.pem` during the first pass. Replace the owner label with your team's assigned branch operator and update the file to the replacement path after C3 succeeds.

   ```bash
   source "$HOME/pki-lab/lab.env"
   ```

   ```bash
   printf 'public/branch-01.pem\t14\tbranch-it\n' > "$LAB/expiry-inventory.tsv"
   ```

2. Install and start the daily units on the Client too. They run under this VM's lab user, which owns the branch inventory. Use the normal Mint desktop terminal so `systemctl --user` can reach your session.

   ```bash
   install -d "$HOME/.config/systemd/user"
   ```

   ```bash
   install -m 644 "$KIT/track2-expiry.service" "$KIT/track2-expiry.timer" "$HOME/.config/systemd/user/"
   ```

   ```bash
   systemctl --user daemon-reload
   ```

   ```bash
   systemctl --user enable --now track2-expiry.timer
   ```

   ```bash
   systemctl --user start track2-expiry.service
   ```

   ```bash
   systemctl --user list-timers track2-expiry.timer
   ```

3. Create a **separate** drill inventory with the expired Stage 04 fixture and the active branch leaf. Trigger the same check as a one-off user service using this file. Expect one expiry warning and one `OK` control in the drill journal. The regular timer keeps using the normal inventory.

   ```bash
   printf 'xfer/branch-expired.pem\t14\tbranch-it\npublic/branch-01.pem\t14\tbranch-it\n' > "$LAB/expiry-drill.tsv"
   ```

   ```bash
   systemd-run --user --wait --collect --unit=track2-expiry-drill /usr/bin/bash "$KIT/check-expiry.sh" "$LAB/expiry-drill.tsv"
   ```

   ```bash
   journalctl --user -u track2-expiry-drill.service -n 20 --no-pager
   ```

4. Have the designated operator read the latest warning in the inbox and record acknowledgment in the build log. Save UTC time, owner, serial and remaining time with TC-08. The inbox is a local delivery mechanism; write down how after-hours notification would reach an operator in a real deployment.

   ```bash
   tail -n 10 "$LAB/alerts/operator-inbox.log"
   ```

### C2 — Prove the old credential works and create the renewal request

1. Make a run ID and submit once with the old active certificate. Expect `201`. Record this submission ID and the receipt, and ask the Server to capture its serial and row count. The same submission ID is used in C3 to check that record deduplication survives the key change.

   ```bash
   RENEW_ID=$(date -u +%Y%m%d%H%M%S)
   ```

   ```bash
   bash "$KIT/branch-submit.sh" branch-01 "renew-baseline-$RENEW_ID" TC-18
   ```

2. Generate a **new** key and CSR with the **same** device subject. The helper refuses to replace an existing key or request. Record the hash and transfer only `branch-01-v2.csr` to Server `xfer/` using the Stage 01 exchange. Provide the hash through the approved verification channel. Keep the private key and old credential on the Client. Switch to S3.

   ```bash
   source "$KIT/ca-workflow.sh"
   ```

   ```bash
   make_leaf_csr branch-01-v2 branch-01.dhrubotara.test
   ```

   ```bash
   sha256sum "$LAB/xfer/branch-01-v2.csr"
   ```

### C3 — Verify and switch to the renewed branch certificate

1. After S3 returns `branch-01-v2.pem`, check that it matches the local replacement key and validates for TLS client use. Expect `PASS` and `OK`. The CSR used the same local key; the key check ensures you haven't received a certificate for a different request. Reload `lab.env` and `ca-workflow.sh` if using a new terminal.

   ```bash
   check_certificate_key key "$LAB/keys/branch-01-v2.key" "$LAB/xfer/branch-01-v2.pem"
   ```

   ```bash
   openssl verify -CAfile "$LAB/public/root.pem" -untrusted "$LAB/public/issuing.pem" -purpose sslclient "$LAB/xfer/branch-01-v2.pem"
   ```

2. Install the new public leaf and build its chain in the order expected by curl. The filename label changes to `branch-01-v2`; the Server receipt must still identify the device as `branch-01`.

   ```bash
   install -m 644 "$LAB/xfer/branch-01-v2.pem" "$LAB/public/branch-01-v2.pem"
   ```

   ```bash
   cat "$LAB/public/branch-01-v2.pem" "$LAB/public/issuing.pem" > "$LAB/public/branch-01-v2.chain.pem"
   ```

3. Use the same `RENEW_ID` from C2. Repeat the old submission with the new credential: expect `200`, the same receipt and `stored: false`. Then use a new submission ID: expect `201`, `stored: true` and the same device name. Ask the Server to confirm the new serial for both and only one additional row. If the replacement fails, tell the Server to pause retirement. Once it works, proceed to S4.

   ```bash
   bash "$KIT/branch-submit.sh" branch-01-v2 "renew-baseline-$RENEW_ID" TC-18
   ```

   ```bash
   bash "$KIT/branch-submit.sh" branch-01-v2 "renew-new-$RENEW_ID" TC-18
   ```

4. After S4 publishes revocation of the old certificate, try both credentials with fresh submission IDs. Record the Server count before and after each. The old credential should be refused with `certificate revoked` and no row added; the new one should still get `201`. Tell the Server it can now remove the old enrollment row.

   ```bash
   bash "$KIT/branch-submit.sh" branch-01 "renew-old-$RENEW_ID" TC-18
   ```

   ```bash
   bash "$KIT/branch-submit.sh" branch-01-v2 "renew-control-$RENEW_ID" TC-18
   ```

5. Update `expiry-inventory.tsv` to use `public/branch-01-v2.pem` instead of `public/branch-01.pem` and leave the assigned owner in place. Start an immediate check to verify the timer is now monitoring the new leaf. Use `branch-01-v2` as the healthy credential in subsequent stages and demonstrations.

   ```bash
   nano "$LAB/expiry-inventory.tsv"
   ```

   ```bash
   systemctl --user start track2-expiry.service
   ```

   ```bash
   journalctl --user -u track2-expiry.service -n 10 --no-pager
   ```

### C4 — Observe status-only failure and recovery (TC-17)

1. **After Server S5 Action A**, set a run ID, fetch the short CRL while the endpoint is online, and check its `nextUpdate`. Submit a baseline using `branch-01-v2` and confirm `201` before asking the Server to set the status-outage flag (Action B).

   ```bash
   OUTAGE_ID=$(date -u +%Y%m%d%H%M%S)
   ```

   ```bash
   bash "$KIT/refresh-status.sh" --require-live "$LAB/branch-status"
   ```

   ```bash
   openssl crl -in "$LAB/branch-status/issuing.pem" -noout -nextupdate -crlnumber
   ```

   ```bash
   bash "$KIT/branch-submit.sh" branch-01-v2 "status-before-$OUTAGE_ID" TC-17
   ```

2. **With the status flag set and the cache still current**, confirm the CRL URL gives `503`. Submit again with a new ID. Expect the script to warn that it is using cached CRLs and the upload to succeed. The signed cache is allowed only until `nextUpdate`. An intervening server-certificate revocation may be missed during that window; record that trade-off.

   ```bash
   curl --noproxy '*' --max-time 5 -i "$STATUS/issuing.crl"
   ```

   ```bash
   bash "$KIT/branch-submit.sh" branch-01-v2 "status-cached-$OUTAGE_ID" TC-17
   ```

3. **After the recorded `nextUpdate`**, repeat the upload with another ID. The script should say it cannot obtain current status and stop before submitting. Ask the Server to check the ledger did not change and no matching POST arrived. Check the verified portal remains reachable; that distinguishes status failure from losing the link.

   ```bash
   date -u
   ```

   ```bash
   bash "$KIT/branch-submit.sh" branch-01-v2 "status-stale-$OUTAGE_ID" TC-17
   ```

   ```bash
   curl --noproxy '*' --cacert "$LAB/public/root.pem" -i "https://$PORTAL/"
   ```

4. Isolate the **Server's** stale-CRL decision. Make this read-only HTTPS health request without the Client's CRL bundle, retaining server name and certificate-chain verification via the trusted lab root. Expect a certificate refusal and Nginx `CRL has expired`; no upload takes place. This is separate from the Client stopping its POST in the previous step.

   ```bash
   curl --noproxy '*' --cacert "$LAB/public/root.pem" -i --cert "$LAB/public/branch-01-v2.chain.pem" --key "$LAB/keys/branch-01-v2.key" -H 'X-Test-Id: TC-17-central' "https://$UPLOAD/health"
   ```

5. Ask the Server to restore normal status (S5 Action C). Check for `200` on the status URL, then submit with a fresh ID. Expect `201`, one stored row, and the higher CRL number in the refreshed Client cache. Record recovery times and outcomes.

   ```bash
   curl --noproxy '*' --max-time 5 -fsSI "$STATUS/issuing.crl"
   ```

   ```bash
   bash "$KIT/branch-submit.sh" branch-01-v2 "status-restored-$OUTAGE_ID" TC-17
   ```

   ```bash
   openssl crl -in "$LAB/branch-status/issuing.pem" -noout -nextupdate -crlnumber
   ```

### C5 — Refresh the root CRL offline when due

1. Follow [Stage 02 C1–C2](02-ca.md#c1--receive-the-issuing-request-and-prepare-the-offline-environment) to disconnect the lab NIC and shares, attach and unlock the existing encrypted root volume, and start its network-disabled root container. Skip the CSR review and all CA initialization steps; the existing key and counters remain in use. If using the instructor-approved separate root VM, run the ceremony there.
2. **Inside the root container**, generate only the new public root CRL. Enter the root passphrase at the prompt. Expect `verify OK`, a new number, and a fresh 30-day window. Do not copy or replace the root key, certificate database, or counters.

   ```sh
   openssl ca -config /pki/root.cnf -gencrl -out /exchange/root.crl.pem
   ```

   ```sh
   openssl crl -in /exchange/root.crl.pem -CAfile /state/root.pem -verify -noout -lastupdate -nextupdate -crlnumber
   ```

   ```sh
   exit
   ```

3. Back in the Mint terminal, flush filesystem writes and follow [Stage 02 C4](02-ca.md#c4--export-public-files-and-take-the-root-offline) to unmount, lock, detach, and confirm the root container is gone. Reconnect the lab NIC after those checks. Transfer only the new `root.crl.pem` into Server `xfer/` and return to S1 for signature verification and publication.

   ```bash
   sync
   ```

### C6 — Rehearse full branch-link loss and the emergency report route (TC-22)

1. With status current and the Server available, use the first command below to confirm the portal returns `200`. Set a pending submission ID and record the Server ledger count. Disconnect the Client's lab cable in the hypervisor, then repeat the **same portal command**. Expect a connection or routing error, not an HTTP status. This direct HTTPS check distinguishes loss of the link from the status-only `503` in C4. Now try the pending branch submission. It may stop during status refresh or when connecting to the upload endpoint, depending on the cache; neither outcome should store a row. Keep the pending ID for recovery.

   ```bash
   curl --noproxy '*' --connect-timeout 3 --max-time 5 --cacert "$LAB/public/root.pem" -i "https://$PORTAL/"
   ```

   ```bash
   PENDING_ID="link-$(date -u +%Y%m%d%H%M%S)"
   ```

   ```bash
   bash "$KIT/branch-submit.sh" branch-01-v2 "$PENDING_ID" TC-22
   ```

2. **Complete this part once [Stage 06 S2](06-pdf.md#s2--create-approve-and-sign-the-original-report) has a genuine signed synthetic report.** While the branch link is down, record the time of the request. The fictional on-call operator authenticates the intended recipient using a pre-registered callback and checks their approval to receive the specific report. Rehearse the agreed alternate release channel; the Stage 01 public exchange can stand in for it using only the signed synthetic report. Use a verifier with status access (the Server can simulate that recipient workstation). Record whether the sample registration was present, route, recipient check, verification result, and elapsed time against the one-hour target. If the sample cannot be identified, record the escalation rather than releasing a guessed report. This rehearsal does not establish a production availability guarantee.

   **On the simulated recipient workstation:** load its lab settings and verify the delivered copy. Use its actual receive path if different from the command below. Expect `VERIFIED` while the status service is reachable from that workstation.

   ```bash
   source "$HOME/pki-lab/lab.env"
   ```

   ```bash
   bash "$KIT/verify-report.sh" "$LAB/xfer/original-signed.pdf"
   ```

3. Reconnect the Client's lab cable and submit the **same** pending ID. Expect `201` and one new row on the Server. Retry it once more and expect `200`, the same receipt and no duplicate row. Use the S2/S3 count and log checks from Stage 04. Record that the lab queue was manual: nothing was uploaded while disconnected.

   ```bash
   bash "$KIT/branch-submit.sh" branch-01-v2 "$PENDING_ID" TC-22
   ```

   ```bash
   bash "$KIT/branch-submit.sh" branch-01-v2 "$PENDING_ID" TC-22-retry
   ```

## 3. Save the Stage 05 checkpoint

- [ ] **TC-07:** Stage 04 proved acceptance → revocation → refusal, with unchanged storage for the refusal and an elapsed time recorded against the policy target.
- [ ] **TC-08:** Both timers are installed, the branch warning reached the operator inbox, and the operator acknowledged it.
- [ ] **TC-18:** The Client uses the new serial with the same device identity; retries survive rotation; the old certificate is revoked and removed from enrollment. The expiry inventory tracks the replacement.
- [ ] **TC-17:** The signed cache worked while current, the Client stopped before sending a POST after expiry, Nginx separately refused stale local status, and normal status and uploads were restored.
- [ ] **R7 policy:** Both signed CRLs are published and current. A4 records the verifier decisions, their rationale, and the remaining risk during the Client cache window.
- [ ] **R9 / TC-20:** Key inventory, incident procedures, and file-access evidence are saved without key material.
- [ ] **TC-22:** The full-link outage, manual retry and independent emergency-report rehearsal have evidence. If the genuine PDF isn't ready, finish the network/retry portion now, then return after Stage 06 to complete the alternate delivery drill.

**Gate:** Continue to [Stage 06 — PDF signing and verification](06-pdf.md) once the lifecycle checks are recorded. Finish the emergency-report evidence before the final test run.
