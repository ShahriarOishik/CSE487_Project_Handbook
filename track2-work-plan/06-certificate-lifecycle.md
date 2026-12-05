# 06 — Revocation, expiry, renewal, and outages

**Requirements:** R7 (status, expiry alerts, renewal and revocation procedures), R9 (compromise response); completes the revoked-client test for R6 and supplies revocation information for R8.  
**Prerequisites:** A working issuing CA, a valid branch upload, and agreed certificate status URLs.  
**Result:** Verifiers act on revocation, the team can renew and replace certificates, and expected behavior during outages is documented and tested.

## 1. Decide what each verifier does

- [ ] Choose CRLs, OCSP, or both. Check what the upload verifier, branch TLS client, and PDF tool support before promising automatic checking. A published status file or URL alone does not make any verifier enforce it.
- [ ] Make a small policy table for each verifier: certificate checked, status source, refresh/cache period, maximum acceptable age, action on stale/unavailable status, logging, and any exception. If using a time-limited cached status, say precisely when it stops being accepted.
- [ ] Set a measurable maximum time between revocation approval and rejection. Account for publication, refresh, cache age, reload behavior, and whether existing or resumed sessions can continue after a certificate is revoked.
- [ ] Document remaining risks and justify fail-open or fail-closed choices in A4. Distinguish a known revoked cert from status that cannot be checked; never display an unknown status as verified.

## 2. Publish and enforce status

- [ ] Configure the issuing CA to publish status at the agreed lab location. For CRLs, record issuer, current/next update, how replacements are published, and how verifiers detect stale information. Include root-issued status if your validation policy checks the issuing CA’s revocation.
- [ ] Keep the status endpoint usable by relying components without requiring a client certificate whose status they are trying to discover. Restrict write access to publishing components; verifiers need only read access.
- [ ] Configure the upload verifier to load and enforce current branch-certificate status. Record how updates are applied without unintended disruption, including any reload and cache behavior.
- [ ] Exercise the full revocation path with a disposable authorized branch certificate: first show an accepted upload, approve and record revocation, publish new status, then retry and capture the rejection log, elapsed time, and unchanged record count. Leave a different valid fixture available for other tests.

## 3. Add expiry monitoring and exercise renewal

- [ ] Choose expiry warning thresholds and a named recipient. Include server, branch, signing, and CA certificates in the inventory; record alert date, certificate identity, remaining lifetime, and responsible owner.
- [ ] Trigger and observe a warning using a short-lived lab fixture or a temporary test threshold. Verify the notification actually reaches the intended operator and that ordinary certs do not generate spurious alerts.
- [ ] Document the renewal sequence: identify expiring cert → confirm owner and authorization → generate key/CSR as the policy requires → approve and issue → deploy → verify a new connection or signing run → retire or revoke the old cert as appropriate.
- [ ] Exercise at least one renewal end to end. Record old/new serials, continuity on the relevant service, and how a bad deployment would be recovered without reverting issuance or revocation state.

## 4. Exercise link failures and recovery

- [ ] Separate two outage cases: **(a)** a relying component can reach the service but not its status source and **(b)** the branch loses its entire link to head office. Test them separately so a dropped connection is not mistaken for a revocation decision.
- [ ] Capture what happens before status becomes stale, after the policy limit, and when access returns, as relevant. Record alerts and whether a connection succeeded, was explicitly blocked, or was impossible because the link was down.
- [ ] Exercise the alternate authenticated emergency-report workflow from stage 1. Record who activated it, how the recipient verified the report, and elapsed time. Mark anything simulated or untested; do not claim a production one-hour guarantee from a mock run.
- [ ] Check how pending branch uploads resume without exposing synthetic records or silently duplicating submissions. If queuing is only designed and not built, record the boundary of the demonstration and remaining operational risk.

## 5. Finish the incident runbook

- [ ] Write short runbooks for ordinary expiry, leaf key compromise, issuing CA compromise, and suspected root compromise. Include escalation, preserving relevant evidence, revocation or trust replacement, reissue, verification, and notifications.
- [ ] Record the responsible person and fallback approver, especially outside office hours. Link the approval controls to the AI role-play in [stage 8](08-tests-demo-submission.md).
- [ ] Save status metadata, logs, alert evidence, timelines, and test IDs. Preserve only public certificate data and sanitized operational records in the report artifacts.

**Exit gate:** A revoked branch certificate is refused within policy, the warning and renewal were exercised, and outage choices have attributable test evidence. Continue with or finish [07 — PDF signing](07-pdf-signing.md).
