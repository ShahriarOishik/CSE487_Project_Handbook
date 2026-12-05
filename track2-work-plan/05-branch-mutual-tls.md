# 05 — Mutual TLS for branch uploads

**Requirement:** R6 (per-device mutual TLS); depends on R4/R5 and connects to R7.  
**Prerequisites:** Verified HTTPS service from [stage 4](04-https-services.md) and separate server and branch certificate profiles.  
**Result:** An approved branch device can store a synthetic payload; invalid or unauthorized clients never reach storage.

## 1. Decide how to bind certificates to devices

- [ ] Pick the authoritative device identity from the verified certificate and keep a small registry of enrolled branch devices and owners. The reference should be stable enough to support renewal and should not confuse two devices from one branch.
- [ ] Define who approves enrollment and how a device is disabled, replaced, or retired. Document the difference between removing device authorization and revoking a particular certificate.
- [ ] Keep branch keys on their own devices or in their designated protected storage. Use the Client VM to represent one device; use separate test identities where you need another simulated device.

## 2. Enforce TLS authentication and application authorization

- [ ] Enable mandatory client certificate verification on the upload hostname. Keep the patient portal usable without a client certificate. Verify branch certificate chain, expiry, and client-authentication purpose before accepting uploads.
- [ ] Restrict uploads to verified, approved device identities. If a proxy passes identity to the app, strip client-supplied identity headers, forward only trusted verifier results, and make the backend reachable only through the trusted proxy path.
- [ ] Enable writes only after the certificate and device checks succeed. Start with a small synthetic payload, a predictable receipt, and a storage count or equivalent way to prove whether records were written.
- [ ] Capture failures in the component that rejects them. Some failures happen during the TLS handshake and will appear in proxy/TLS logs, not app logs. Use timestamps and a test ID or other correlation marker; never log credentials, keys, or payload contents for the evidence.

## 3. Test one variable at a time

- [ ] **Positive:** Upload with an authorized client certificate; record the success response, device identity, and exactly one stored record.
- [ ] **Missing:** Repeat without a client certificate; expect rejection and unchanged record count.
- [ ] **Untrusted:** Use a purpose-correct certificate from a separate lab-only CA; expect rejection and unchanged record count.
- [ ] **Expired:** Use an otherwise acceptable expired test certificate; expect rejection and unchanged record count.
- [ ] **Wrong type:** Use a trusted server-only certificate for client authentication; expect rejection and unchanged record count. Separately confirm the reverse direction required by R4 (branch client cert used as a TLS server cert).
- [ ] **Not enrolled:** If device authorization is separate from CA issuance, use an otherwise valid but unapproved lab device identity and verify rejection.
- [ ] **Revoked:** Carry this open case into [stage 6](06-certificate-lifecycle.md), where you can prove the same authorized certificate goes from accepted to rejected after revocation. Do not count this case as passed yet.

**Exit gate:** The valid upload works, each applicable refusal is logged and stores nothing, the portal still works without a client certificate, and revoked-client enforcement is tracked. Continue with [06 — Certificate lifecycle](06-certificate-lifecycle.md).
