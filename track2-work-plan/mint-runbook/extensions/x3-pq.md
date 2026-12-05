# X3 — Post-quantum readiness

**Pass:** a complete cryptographic inventory, either a verified hybrid TLS handshake or documented lack of tool support, and a signature migration plan. Separate confidentiality (TLS key exchange) from authenticity (certificates and report signatures).

## Server setup

1. Load the lab variables. Record the actual installed OpenSSL version and Nginx build/runtime library; a newer shell binary does not upgrade the library linked by Nginx.

   ```bash
   source "$HOME/pki-lab/lab.env"
   ```

   ```bash
   openssl version -a
   ```

   ```bash
   nginx -V
   ```

2. Inventory the root/issuer/leaf algorithms and key sizes, TLS ciphers and group, PDF signature and digest, CRL signature, and protection of encrypted backups/root volume. Use `asset | location | algorithm/key size | dependency or verifier | migration priority`. Use the issued certs and configuration rather than assumptions. These are example public-metadata checks; repeat with each public cert that appears in your inventory. Include any selected extension that adds cryptography.

   ```bash
   openssl x509 -in "$LAB/public/portal.pem" -noout -text
   ```

   ```bash
   openssl crl -in "$LAB/xfer/issuing.crl.pem" -noout -text
   ```

3. Check TLS group support. Some releases do not expose `-tls-groups`; capture that result and check whether the group is recognized using the Client C1 probe. If Nginx is linked against a library without this hybrid group, keep the core site working and document the limitation.

   ```bash
   openssl list -tls1_3 -tls-groups
   ```

4. **Only if both sides support the hybrid group:** use a spare TLS listener on port `8443` with the existing portal chain and hostname. Add the following separate file using `sudoedit`, adjust the listen address if needed, and validate before reloading. If the lab firewall is active, allow only the Client to reach that port. This test listener requires the hybrid group. Its rejection of classical-only clients is expected; the existing lab portal on 443 is your classical control. If the candidate fails to validate, remove the candidate file before any reload and save the exact configuration error.

   ```bash
   sudoedit /etc/nginx/conf.d/track2-x3.conf
   ```

   ```nginx
   server {
       listen 192.168.56.10:8443 ssl;
       server_name portal.dhrubotara.test;
       ssl_protocols TLSv1.3;
       ssl_ecdh_curve X25519MLKEM768;
       ssl_certificate /etc/nginx/pki/portal.chain.pem;
       ssl_certificate_key /etc/nginx/pki/portal.key;
       location / { return 200 "X3 hybrid TLS test\n"; }
   }
   ```

   ```bash
   sudo nginx -t
   ```

   ```bash
   sudo systemctl reload nginx
   ```

5. After the Client collects its evidence, remove only the extension vhost. Validate and reload to close port `8443`.

   ```bash
   sudo rm -- /etc/nginx/conf.d/track2-x3.conf
   ```

   ```bash
   sudo nginx -t
   ```

   ```bash
   sudo systemctl reload nginx
   ```

## Client setup

### C1 — Check capability and negotiated groups

1. Load the lab variables and record the Client library version and group capability. The final command is a normal verified connection to the existing portal. If the client reports a local unknown group, that proves the client limitation, not a rejection by the Server. If it recognizes the group but the core listener rejects it, use the Server library/version check to distinguish configuration from missing support.

   ```bash
   source "$HOME/pki-lab/lab.env"
   ```

   ```bash
   openssl version -a
   ```

   ```bash
   openssl s_client -connect "$SERVER_IP:443" -servername "$PORTAL" -verify_hostname "$PORTAL" -verify_return_error -CAfile "$LAB/public/root.pem" -tls1_3 -brief -groups X25519MLKEM768 </dev/null
   ```

2. If the spare listener is running, require the hybrid group on `8443` and inspect the negotiated group and successful verification. With only one offered group, a verified success demonstrates it was used. Then offer only classical X25519 to the same listener and expect refusal. Save output from both. If the hybrid listener could not be built, save the specific supported version/options or error instead, as allowed by the specification.

   ```bash
   openssl s_client -connect "$SERVER_IP:8443" -servername "$PORTAL" -verify_hostname "$PORTAL" -verify_return_error -CAfile "$LAB/public/root.pem" -tls1_3 -brief -groups X25519MLKEM768 </dev/null
   ```

   ```bash
   openssl s_client -connect "$SERVER_IP:8443" -servername "$PORTAL" -verify_hostname "$PORTAL" -verify_return_error -CAfile "$LAB/public/root.pem" -tls1_3 -brief -groups X25519 </dev/null
   ```

3. Include the doctor's PDF tool and branch clients in the compatibility inventory. Write a migration sequence: inventory every peer, trial a hybrid group while tracking fallback, test FIPS 204 ML-DSA and FIPS 205 SLH-DSA signature support in CAs, TLS clients and PDF verifiers, then plan phased issuance, trust-update and archival validation changes. Define triggers, rollback criteria, remaining classical dependencies and performance/certificate-size measurements. A hybrid handshake does not replace the signing algorithms. Stop or remove the spare listener after collecting evidence.

4. Record a verified classical connection to the ordinary portal so any unsupported hybrid result is distinguishable from a general trust or connectivity problem.

   ```bash
   openssl s_client -connect "$SERVER_IP:443" -servername "$PORTAL" -verify_hostname "$PORTAL" -verify_return_error -CAfile "$LAB/public/root.pem" -tls1_3 -brief -groups X25519 </dev/null
   ```
