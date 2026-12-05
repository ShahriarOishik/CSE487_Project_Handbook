# 04 — HTTPS portal and upload service

**Requirement:** R5 (TLS policy, trust chain, HSTS, and HTTP redirect); establishes the base for R6.  
**Prerequisites:** Stable names, working VM connectivity, and server certs from [stage 3](03-certificate-authorities.md).  
**Result:** The Client VM reaches the service over verified HTTPS without accepting a warning or disabling verification.

## 1. Stand up minimal services

- [ ] Set up a portal hostname serving a small page with synthetic content or a synthetic report link. Set up a separate upload hostname and a placeholder health route so you can verify HTTPS without allowing uploads before mTLS is enabled.
- [ ] Put both names behind the chosen web server or reverse proxy. If an application listens separately, bind it to a local/private interface inaccessible directly from the Client VM. Keep upload writes disabled through this stage.
- [ ] Deploy each certificate and the issuing chain for the correct hostname. Restrict access to the paired server key and ensure the TLS service uses the intended certificate on each name.

## 2. Apply TLS and HTTP policy

- [ ] Enable TLS 1.3. If the group has a documented need for TLS 1.2, specify the permitted strong suites and verify the downgrade policy reflects that exception. Disable older versions.
- [ ] Redirect requests on HTTP to the correct HTTPS hostname. Do not serve sensitive content over HTTP. In the client workflow, configure uploads to **start at HTTPS** so a redirect is never relied on to protect a request body.
- [ ] Send the HSTS header on HTTPS responses and check it on both hosts. Select and document its scope; avoid including other subdomains unless they are all ready for HTTPS under that policy.
- [ ] Record the old-PC workflow separately. Do not lower the public-facing or upload TLS policy just to accommodate it. Check that the alternate workstation or process remains practical for staff.

## 3. Verify from the Client VM

- [ ] Open the portal normally and verify hostname, public issuer chain, leaf expiry, and negotiated protocol. Confirm the HTTPS health response for the upload name before enabling upload writes.
- [ ] Check that a lab trust store without the lab root refuses the certificate and that a hostname not present in the certificate fails hostname verification. Restore the baseline trust and hostname before moving on.
- [ ] Check the HTTP redirect and the HSTS header independently. Record both results; one does not prove the other.
- [ ] Run the chosen TLS scanner only against your lab endpoints and save the result. Check refusal of an old protocol and a weak suite. Verify that the test tool can actually offer the disallowed setting, or record the tool limitation and use a suitable lab tool. If TLS 1.3-only is the policy, distinguish a TLS 1.2 version refusal from evidence about the enabled cipher list.
- [ ] Save sanitized configs and evidence: positive chain and version, trust failure, hostname mismatch, redirect/HSTS, and the TLS policy scan. Record what each check proves.

**Exit gate:** Both service names present the intended chain and meet TLS policy; the client can verify HTTPS without bypasses; unauthenticated upload storage is still unavailable. Continue with [05 — Branch mutual TLS](05-branch-mutual-tls.md).
