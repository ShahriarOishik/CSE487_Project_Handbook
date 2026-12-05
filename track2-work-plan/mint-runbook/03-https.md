# 03 — Build and verify the HTTPS portal and upload endpoint

**Specification:** R5 and the chain/trust and downgrade tests in §7. This stage also publishes the two signed CRLs for R7. Complete the [Stage 02 checkpoint](02-ca.md#3-save-the-stage-02-checkpoint) first. The **Server** runs Nginx; the **Client** checks it from the isolated lab network. Run one command block at a time and check the result before continuing.

| Name | What this stage serves |
|---|---|
| `portal.dhrubotara.test` | A synthetic patient portal over HTTPS; HTTP redirects to HTTPS |
| `upload.dhrubotara.test` | An HTTPS `/health` response; `/submit` returns `503` until Stage 04 enables mTLS |
| `pki.dhrubotara.test:8081` | Public, signed `/root.crl` and `/issuing.crl` files |

**TLS policy:** Use TLS 1.3 only with `TLS_AES_128_GCM_SHA256` or `TLS_AES_256_GCM_SHA384`. There is no TLS 1.2 exception in this lab. For the old branch PC, document the approved supported workstation that will submit uploads, who operates it, and how the branch moves the synthetic input to it. Keep the same TLS policy for both endpoints. Refer to the decision in [Stage 00](00-decisions.md) when writing the report.

## 1. Server setup

### S1 — Load the lab settings and check the input files

1. In a **Server VM** terminal, load the settings and confirm the lab interface has `$SERVER_IP` (by default `192.168.56.10/24`). Nginx will listen on this address specifically and needs it to be configured before it starts.

   ```bash
   source "$HOME/pki-lab/lab.env"
   ```

   ```bash
   ip -br addr
   ```

2. Check for the public root and issuer, both public TLS leaves, both server keys, and the two signed CRLs from Stage 02. `ls -ld` reports names and file metadata without displaying their contents. Stop if any input is missing.

   ```bash
   ls -ld "$LAB/public/"{root,issuing,portal,upload}.pem "$LAB/keys/"{portal,upload}.key "$LAB/xfer/"{root,issuing}.crl.pem
   ```

3. If you copied the kit before this revision, copy `portal-index.html` and `nginx-upload-disabled.conf` into the Server's `~/pki-lab/kit/` using the public exchange. Confirm both are present. They provide a ready-to-serve HTML page and a disabled upload configuration.

   ```bash
   ls -l "$KIT/portal-index.html" "$KIT/nginx-upload-disabled.conf"
   ```

4. Check Nginx is installed. The reference Mint 22 package uses OpenSSL 3 and supports the directives in `nginx-lab.conf`. On a fresh run `systemctl` should print `inactive`, as set in Stage 01. If it is already active, inspect what it serves before replacing anything. These steps assume Stage 04 has not been enabled yet.

   ```bash
   nginx -V
   ```

   ```bash
   systemctl is-active nginx
   ```

### S2 — Install public files, TLS chains, and private keys

1. Create the Nginx configuration directory and two separate web roots. Only the two `/var/www` directories are used to serve files. `/etc/nginx/pki` holds configuration and certificates/keys.

   ```bash
   sudo install -d -m 755 /etc/nginx/pki /var/www/track2-portal /var/www/track2-status
   ```

2. Assemble a chain for each name. The first certificate is that endpoint's leaf; the second is the intermediate. Sending the intermediate lets clients complete the validation path to the lab root they trust locally. Do not append the root to these files.

   ```bash
   cat "$LAB/public/portal.pem" "$LAB/public/issuing.pem" > "$LAB/public/portal.chain.pem"
   ```

   ```bash
   cat "$LAB/public/upload.pem" "$LAB/public/issuing.pem" > "$LAB/public/upload.chain.pem"
   ```

3. Install the chain files for Nginx. Install the public root separately; Stage 04 will use it to trust branch certificates.

   ```bash
   sudo install -m 644 "$LAB/public/portal.chain.pem" /etc/nginx/pki/portal.chain.pem
   ```

   ```bash
   sudo install -m 644 "$LAB/public/upload.chain.pem" /etc/nginx/pki/upload.chain.pem
   ```

   ```bash
   sudo install -m 644 "$LAB/public/root.pem" /etc/nginx/pki/root.pem
   ```

4. Install the matching private keys with owner and group `root` and mode `0600`. The Nginx master reads them when it loads the TLS configuration. Check their ownership and modes without reading the key files.

   ```bash
   sudo install -o root -g root -m 600 "$LAB/keys/portal.key" /etc/nginx/pki/portal.key
   ```

   ```bash
   sudo install -o root -g root -m 600 "$LAB/keys/upload.key" /etc/nginx/pki/upload.key
   ```

   ```bash
   sudo stat -c '%a %U:%G %n' /etc/nginx/pki/{portal,upload}.key
   ```

5. Install the synthetic portal page. Create `devices.map`, which the Nginx template expects even though no branch device is enrolled at this stage. Install the disabled upload include; `/health` can now be served while `/submit` has no write path.

   ```bash
   sudo install -m 644 "$KIT/portal-index.html" /var/www/track2-portal/index.html
   ```

   ```bash
   sudo touch /etc/nginx/pki/devices.map
   ```

   ```bash
   sudo install -m 644 "$KIT/nginx-upload-disabled.conf" /etc/nginx/pki/upload-mode.conf
   ```

### S3 — Publish the first signed CRLs

1. Check the dates on both CRLs. The `lastUpdate` must be in the past or current, and `nextUpdate` must be in the future. They have different lifetimes: four hours for the issuing CRL and 30 days for the root CRL.

   ```bash
   openssl crl -in "$LAB/xfer/issuing.crl.pem" -noout -lastupdate -nextupdate -crlnumber
   ```

   ```bash
   openssl crl -in "$LAB/xfer/root.crl.pem" -noout -lastupdate -nextupdate -crlnumber
   ```

2. **Only if the issuing CRL is stale:** if the issuing container is stopped, start it, then generate a fresh issuing CRL with the existing CA state. Enter the issuing-key passphrase at the prompt. If the **root** CRL is stale, follow the offline ceremony in [Stage 05 C5](05-lifecycle.md#c5--refresh-the-root-crl-offline-when-due) and bring the fresh public root CRL back before running the initial publisher in S3. Do not regenerate either CA or reset its counters to refresh status.

   ```bash
   podman start track2-issuing
   ```

   ```bash
   podman exec -it track2-issuing openssl ca -config /pki/issuing.cnf -gencrl -out /exchange/issuing.crl.pem
   ```

3. Publish the signed status files. `--initial` is for a service that has not started yet. The helper verifies freshness and signatures, creates the DER files for port `8081`, and prepares the PEM bundle later used by Nginx for branch mTLS. Expect `verify OK` for both signatures.

   ```bash
   bash "$KIT/publish-crls.sh" --initial
   ```

### S4 — Configure Nginx and start the services

1. Back up the original Nginx configuration on a fresh install, then install the kit's site configuration in `conf.d`. If the original backup already exists, leave it in place. The template binds the portal and upload on TCP `80`/`443` and CRL publication on TCP `8081`, all on the Server lab IP.

   ```bash
   sudo cp -n /etc/nginx/nginx.conf /etc/nginx/nginx.conf.stage03-orig
   ```

   ```bash
   sudo install -m 644 "$KIT/nginx-lab.conf" /etc/nginx/conf.d/track2.conf
   ```

2. If Stage 01 used a different subnet, edit each `listen` address in `track2.conf` to match the Server's actual guest IP. Keep the `.test` hostnames and ports, which are used by the certificates and CRL URLs.

   ```bash
   sudoedit /etc/nginx/conf.d/track2.conf
   ```

3. Disable the stock site so it doesn't listen on all interfaces. Inspect the path first. Run `unlink` **only** if it is the stock `default` symlink. If there is no file at the path, skip the unlink command.

   ```bash
   ls -l /etc/nginx/sites-enabled/default
   ```

   ```bash
   sudo unlink /etc/nginx/sites-enabled/default
   ```

4. Edit `/etc/nginx/nginx.conf`:
   - In the `http { ... }` block, comment out the distro's `ssl_protocols` line by adding `#` at the start. The effective `ssl_protocols TLSv1.3;` should come only from `track2.conf`. Leaving both can retain older protocols even when the configuration test succeeds.
   - Add `worker_shutdown_timeout 10s;` at the top level (outside `http { ... }`) if it isn't already set. This limits how long old workers can continue after later CRL reloads.
   - Keep the `include /etc/nginx/conf.d/*.conf;` line inside `http { ... }` so Nginx reads the new site. Save and exit the editor.

   ```bash
   sudoedit /etc/nginx/nginx.conf
   ```

5. Test the configuration **before** starting Nginx. Expect `syntax is ok` and `test is successful`, with no duplicate TLS-protocol warning. If it fails, correct the file and line reported. Missing `.pem` or `.key` paths point back to S1–S2; a key mismatch means the chain leaf and key do not belong together. A bind error points to the guest IP or another listener.

   ```bash
   sudo nginx -t
   ```

6. Start and enable Nginx, then check that it is active. The listener list should show Nginx on the Server lab IP at `80`, `443`, and `8081` without a wildcard listener for the stock site.

   ```bash
   sudo systemctl enable --now nginx
   ```

   ```bash
   sudo systemctl status nginx --no-pager
   ```

   ```bash
   sudo ss -lntp
   ```

7. If Nginx does not start, read the service journal. If it is active on the right address but the Client times out, first recheck Stage 01 reachability. If the Server uses an active firewall, inspect the rules and allow only the expected Client-to-Server lab traffic on TCP `80`, `443`, and `8081` under that firewall's policy.

   ```bash
   sudo journalctl -u nginx -n 30 --no-pager
   ```

   If the guest uses UFW, check its status. Only if it is active and you need this allow rule, add the rule scoped to the two lab IPs. Keep existing unrelated rules and use the VM console for this adjustment.

   ```bash
   sudo ufw status verbose
   ```

   ```bash
   sudo ufw allow from "$CLIENT_IP" to "$SERVER_IP" port 80,443,8081 proto tcp
   ```

## 2. Client setup and verification

### C1 — Check name resolution and both HTTPS responses

1. Load lab settings on the **Client VM**, then confirm all three service names resolve to the Server (`192.168.56.10` by default). If they don't, fix the Client `/etc/hosts` mapping from Stage 01 before testing certificate names. `--noproxy '*'` in the curl tests ensures the requests go directly to your lab guest.

   ```bash
   source "$HOME/pki-lab/lab.env"
   ```

   ```bash
   getent hosts portal.dhrubotara.test upload.dhrubotara.test pki.dhrubotara.test
   ```

2. Open each endpoint using the independently verified Stage 02 root. Expect `200` and the synthetic page for the portal, `200` and `upload service online` for `/health`. Save the response headers. Do not use `-k`, which skips server certificate verification.

   ```bash
   curl --noproxy '*' --cacert "$LAB/public/root.pem" -i "https://$PORTAL/"
   ```

   ```bash
   curl --noproxy '*' --cacert "$LAB/public/root.pem" -i "https://$UPLOAD/health"
   ```

3. Check that `/submit` stays closed. This sends a POST without a payload directly over HTTPS. Expect `503`, no upload receipt, and no storage backend in this stage. Stage 04 enables writes only after client certificate checks and device enrollment are configured.

   ```bash
   curl --noproxy '*' --cacert "$LAB/public/root.pem" -i -X POST "https://$UPLOAD/submit"
   ```

### C2 — Verify redirects and HSTS on both services (TC-21)

1. Send a header-only HTTP request to each name. Expect `308` and a `Location` pointing to the matching HTTPS host and path. Do not send upload data over HTTP and rely on a redirect for protection.

   ```bash
   curl --noproxy '*' -I "http://$PORTAL/"
   ```

   ```bash
   curl --noproxy '*' -I "http://$UPLOAD/health"
   ```

2. Check the header on each **HTTPS** response. Expect `Strict-Transport-Security: max-age=86400`. This instructs compatible browsers to use HTTPS for that name after a successful trusted visit. The redirect and HSTS observations are separate pieces of evidence. The lab uses a per-host one-day policy without subdomain expansion or preloading.

   ```bash
   curl --noproxy '*' --cacert "$LAB/public/root.pem" -I "https://$PORTAL/"
   ```

   ```bash
   curl --noproxy '*' --cacert "$LAB/public/root.pem" -I "https://$UPLOAD/health"
   ```

### C3 — Verify certificate chains, hostname rejection, and browser trust

1. Inspect the actual chain served on each name (TC-01). `-servername` selects the Nginx TLS site (SNI); `-verify_hostname` independently checks the requested name. The checks must succeed using the lab root. Expect TLS 1.3, one allowed AES-GCM suite, and two certificates in the served chain: that site's leaf followed by the issuing CA. Save only public certificate metadata, negotiated protocol/cipher, and the verification result from the output.

   ```bash
   openssl s_client -connect "$SERVER_IP:443" -servername "$PORTAL" -verify_hostname "$PORTAL" -verify_return_error -CAfile "$LAB/public/root.pem" -showcerts -tls1_3 </dev/null
   ```

   ```bash
   openssl s_client -connect "$SERVER_IP:443" -servername "$UPLOAD" -verify_hostname "$UPLOAD" -verify_return_error -CAfile "$LAB/public/root.pem" -showcerts -tls1_3 </dev/null
   ```

2. Keep portal SNI correct but ask OpenSSL to verify a different hostname (TC-03). Expect `hostname mismatch`; a rejected SNI or timeout would test a different condition.

   ```bash
   openssl s_client -connect "$SERVER_IP:443" -servername "$PORTAL" -verify_hostname wrong-name.dhrubotara.test -verify_return_error -CAfile "$LAB/public/root.pem" -brief </dev/null
   ```

3. Try the portal with Mint's default CA bundle, which should not contain the lab root (TC-24). Expect curl to reject the issuer. Keep the default system trust bundle unchanged. The trusted request in C1 is the positive control.

   ```bash
   curl --noproxy '*' --cacert /etc/ssl/certs/ca-certificates.crt "https://$PORTAL/"
   ```

4. In the **Client's Firefox**, open `about:profiles` and create a dedicated lab profile. Launch it, then visit `https://portal.dhrubotara.test/` before importing the root. Expect an issuer warning; close it without adding an exception. In that lab profile open **Settings → Privacy & Security → Certificates → View Certificates → Authorities → Import**. Choose `~/pki-lab/public/root.pem`, whose fingerprint you verified in Stage 02, and trust it for identifying websites. Revisit the portal and visit `https://upload.dhrubotara.test/health`. Both should open without a warning. From the address-bar security controls, view the site certificate and compare the name and issuer to the CLI results. Keep the lab CA trust inside this guest/profile.

### C4 — Verify both published CRLs from the Client

1. Check the public URLs on port `8081`. Expect `200` for both. This endpoint carries signed public status; it does not carry keys or personal data.

   ```bash
   curl --noproxy '*' -fsSI "$STATUS/root.crl"
   ```

   ```bash
   curl --noproxy '*' -fsSI "$STATUS/issuing.crl"
   ```

2. Fetch and verify both signed CRLs with the kit helper. It checks the signature, validity window, and CRL number against local trust/status data, then builds a PEM bundle for curl. Use a dedicated Stage 03 cache so this check is separate from later branch and PDF caches.

   ```bash
   bash "$KIT/refresh-status.sh" --require-live "$LAB/stage03-status"
   ```

3. Check trusted connections to both endpoints using the fetched bundle. This exercises server-certificate status with curl in addition to basic chain and name validation. Each should return `200`. Browser viewing in C3 is not evidence of browser-side CRL enforcement; Stage 05 tests actual rejection after revocation.

   ```bash
   curl --noproxy '*' --cacert "$LAB/public/root.pem" --crlfile "$LAB/stage03-status/crls.pem" -fsSI "https://$PORTAL/"
   ```

   ```bash
   curl --noproxy '*' --cacert "$LAB/public/root.pem" --crlfile "$LAB/stage03-status/crls.pem" -fsSI "https://$UPLOAD/health"
   ```

### C5 — Scan both TLS sites and test protocol and cipher refusals

1. Use the scanner prepared in Stage 01. Run these checks **before Stage 04** requires client certificates. The commands use Mint 22's `testssl` executable; substitute `testssl.sh` if that is the installed command. The selected flags check supported protocols (`-p`), defaults and certificate details (`-S`), and supported cipher suites per protocol (`-E`) for the named lab site. `--add-ca` supplies the lab root to the scanner without changing system trust. `tee` preserves the output for evidence; inspect the scan for setup errors before using it. Expect no protocols below TLS 1.3 and only the kit's two AES-GCM TLS 1.3 suites. If the scan flags the lab CA's short sequential serials against public-PKI guidance, record it as a lab design limitation; it is not a protocol or cipher failure.

   ```bash
   testssl --color 0 --add-ca "$LAB/public/root.pem" -p -S -E "$PORTAL:443" | tee "$LAB/evidence/stage03-portal-tls.txt"
   ```

   ```bash
   testssl --color 0 --add-ca "$LAB/public/root.pem" -p -S -E "$UPLOAD:443" | tee "$LAB/evidence/stage03-upload-tls.txt"
   ```

2. **TC-09 — prove an old version is refused.** Force TLS 1.0 and check that the transcript shows an outgoing `ClientHello` and a server protocol-version alert. The `@SECLEVEL=0` applies only to this one diagnostic client process so it can send the legacy offer; it does not change Nginx or the guest's global policy. An error before `ClientHello` is a test-client limitation, not a pass. If that happens, use the scanner's protocol result to troubleshoot and repeat with a lab client that can emit the offer. You can also confirm TLS 1.2 is refused with the second command.

   ```bash
   openssl s_client -connect "$SERVER_IP:443" -servername "$PORTAL" -tls1 -cipher 'AES128-SHA:@SECLEVEL=0' -msg -brief </dev/null
   ```

   ```bash
   openssl s_client -connect "$SERVER_IP:443" -servername "$PORTAL" -tls1_2 -brief </dev/null
   ```

3. **TC-10 — prove a weaker cipher is refused even at the allowed version.** `TLS_AES_128_CCM_8_SHA256` has a shorter (64-bit) authentication tag than the allowed GCM suites (128-bit), so it is excluded by this lab's policy. First check that the local OpenSSL can select it for TLS 1.3. Expect the exact cipher name in the first command's output. Then offer **only** that suite, at TLS 1.3, to each site. Expect an outgoing ClientHello with suite `13 05` (`0x1305`), a server handshake-failure alert, and no negotiated cipher. An error stating `no ciphers available` before sending the ClientHello is not a server refusal.

   ```bash
   openssl ciphers -s -tls1_3 -ciphersuites TLS_AES_128_CCM_8_SHA256
   ```

   ```bash
   openssl s_client -connect "$SERVER_IP:443" -servername "$PORTAL" -tls1_3 -ciphersuites TLS_AES_128_CCM_8_SHA256 -msg -brief </dev/null
   ```

   ```bash
   openssl s_client -connect "$SERVER_IP:443" -servername "$UPLOAD" -tls1_3 -ciphersuites TLS_AES_128_CCM_8_SHA256 -msg -brief </dev/null
   ```

4. **TC-10 positive control.** Repeat at TLS 1.3 with a single allowed suite. Check that both handshakes now succeed and negotiate `TLS_AES_128_GCM_SHA256`. The endpoint and TLS version are the same as in the negative test; the offered suite is what changed. If a rubric expects a legacy RSA/CBC offer specifically, the TC-09 command documents that it is excluded by protocol; the same-version TC-10 test is the separate evidence for cipher filtering.

   ```bash
   openssl s_client -connect "$SERVER_IP:443" -servername "$PORTAL" -verify_hostname "$PORTAL" -verify_return_error -CAfile "$LAB/public/root.pem" -tls1_3 -ciphersuites TLS_AES_128_GCM_SHA256 -brief </dev/null
   ```

   ```bash
   openssl s_client -connect "$SERVER_IP:443" -servername "$UPLOAD" -verify_hostname "$UPLOAD" -verify_return_error -CAfile "$LAB/public/root.pem" -tls1_3 -ciphersuites TLS_AES_128_GCM_SHA256 -brief </dev/null
   ```

## 3. Save the Stage 03 checkpoint

- [ ] **Server:** Nginx validates and listens only on the intended lab IP. The two keys are protected, both CRLs are current, and `/submit` has no write path.
- [ ] **Client:** both HTTPS chains verify with the correct names (TC-01); hostname mismatch and missing lab trust fail as expected (TC-03/TC-24); both names redirect and send HSTS (TC-21); the lab Firefox profile opens the pages.
- [ ] **TLS policy:** save the scans and refusal/positive-control results for TC-09/TC-10. Record the old-PC workaround and your TLS 1.3-only rationale. Capture only the relevant protocol, cipher, headers and public certificate metadata.
- [ ] **Status:** both CRL URLs work and curl's CRL-aware connections succeed (C4). Keep the evidence and configuration versions in the build log.

**Gate:** These checks cover the HTTPS portion of **R5**. Continue to [Stage 04](04-mtls.md) for client authentication, enrollment, and storage under **R6**. The permitted placeholder application makes a static patient page and upload health endpoint sufficient at this stage.
