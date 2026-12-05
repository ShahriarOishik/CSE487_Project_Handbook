# X2 — Use a token-backed issuing CA key

**Pass:** the intermediate key is generated and marked non-extractable in a SoftHSM token, OpenSSL issues a disposable leaf by referring to the token, and the Client verifies the leaf chain. This is a software-token exercise. A privileged administrator can copy or alter the SoftHSM store, so document that it does not provide a hardware trust boundary. Use a separate extension root and issuer.

## Server setup

### S1 — Prepare and test the token integration

1. Install these tools before removing temporary package access in Stage 01. Mint 22 has OpenSSL 3 with legacy engine support; the engine is used only for this extension. Record versions and use the installed module path rather than guessing it.

   ```bash
   sudo apt install softhsm2 opensc libengine-pkcs11-openssl python3-pykcs11
   ```

   ```bash
   openssl engine -t pkcs11
   ```

   ```bash
   dpkg -L libsofthsm2
   ```

2. On the isolated Server, load the lab environment and create a private token directory. Write a separate SoftHSM config so the exercise cannot modify another token store. Export the config path and module path in every Server operator terminal used for X2; `/usr/lib/softhsm/libsofthsm2.so` is the reference path.

   ```bash
   source "$HOME/pki-lab/lab.env"
   ```

   ```bash
   install -d -m 700 "$LAB/extensions/x2/tokens"
   ```

   ```bash
   printf 'directories.tokendir = %s\nobjectstore.backend = file\n' "$LAB/extensions/x2/tokens" > "$LAB/extensions/x2/softhsm2.conf"
   ```

   ```bash
   export SOFTHSM2_CONF="$LAB/extensions/x2/softhsm2.conf"
   ```

   ```bash
   export PKCS11_MODULE_PATH=/usr/lib/softhsm/libsofthsm2.so
   ```

3. Initialize one free slot only once. Choose distinct security officer and user PINs when prompted; do not pass them as CLI flags. Generate an RSA key pair directly in the token, enabling signing and disabling private-key extraction. `--private` makes the object visible only after login.

   ```bash
   softhsm2-util --init-token --free --label Track2X2
   ```

   ```bash
   pkcs11-tool --module "$PKCS11_MODULE_PATH" --token-label Track2X2 --login --keypairgen --key-type rsa:3072 --label issuer --id 01 --usage-sign --private --sensitive
   ```

4. List the private object's attributes. Confirm the listed key is `issuer`, ID `01`, with signing usage and access metadata including `never extractable`. Then use the second command to check the attributes and attempt an authenticated read of the RSA private exponent through PKCS#11. Expect `PASS`; the helper never prints private values. OpenSC's generic read command may reject the operation at the CLI instead, which does not test how the token handles it.

   ```bash
   pkcs11-tool --module "$PKCS11_MODULE_PATH" --token-label Track2X2 --login --list-objects --type privkey
   ```

   ```bash
   /usr/bin/python3 "$KIT/extensions/x2-check-token.py" "$PKCS11_MODULE_PATH"
   ```

### S2 — Request and use the issuing certificate

1. Create the intermediate CSR using the private object URI. The engine performs the signing operation through PKCS#11 and prompts for the token PIN. Verify the CSR and send **only** `x2-issuing.csr` to Client C1. Give the reviewer the digest separately.

   ```bash
   openssl req -new -sha256 -engine pkcs11 -keyform engine -key 'pkcs11:token=Track2X2;object=issuer;type=private' -subj /CN=X2-Issuing.dhrubotara.test -out "$LAB/xfer/x2-issuing.csr"
   ```

   ```bash
   openssl req -in "$LAB/xfer/x2-issuing.csr" -noout -verify -subject
   ```

   ```bash
   sha256sum "$LAB/xfer/x2-issuing.csr"
   ```

2. After C1 returns the two public certificates, compare the root fingerprint to the approved value. Verify the intermediate, then confirm its key matches the CSR with the helper from Stage 02.

   ```bash
   openssl x509 -in "$LAB/xfer/x2-root.pem" -noout -fingerprint -sha256
   ```

   ```bash
   openssl verify -CAfile "$LAB/xfer/x2-root.pem" "$LAB/xfer/x2-issuing.pem"
   ```

   ```bash
   source "$KIT/ca-workflow.sh"
   ```

   ```bash
   check_certificate_key csr "$LAB/xfer/x2-issuing.csr" "$LAB/xfer/x2-issuing.pem"
   ```

3. Generate a distinct disposable TLS leaf key and request. After review, sign it using the token-backed issuing key and the server-only X.509 profile. `EXT_STATE` and `EXT_NAME` are inputs to the supplied configuration. Expect a PIN prompt and a public certificate, not a software issuing-key file. This one-off issuer demonstration uses `openssl x509 -req`; record its leaf serial and approval in the extension log rather than editing the core issuance index. Send only `x2-leaf.pem` to the Client.

   ```bash
   make_leaf_csr x2-leaf token.dhrubotara.test
   ```

   ```bash
   env EXT_STATE="$LAB/extensions/x2" EXT_NAME=token.dhrubotara.test openssl x509 -req -sha256 -days 7 -in "$LAB/xfer/x2-leaf.csr" -CA "$LAB/xfer/x2-issuing.pem" -CAkey 'pkcs11:token=Track2X2;object=issuer;type=private' -CAkeyform engine -engine pkcs11 -CAcreateserial -extfile "$KIT/extensions/ext-issuer.cnf" -extensions server -out "$LAB/xfer/x2-leaf.pem"
   ```

   ```bash
   openssl x509 -in "$LAB/xfer/x2-leaf.pem" -noout -issuer -serial -ext extendedKeyUsage,subjectAltName
   ```

## Client setup

### C1 — Approve the intermediate offline

1. Receive the CSR and compare the digest supplied independently. Follow [Stage 02 C1](../02-ca.md#c1--receive-the-issuing-request-and-prepare-the-offline-environment) to disconnect networking and shares and mount the existing encrypted root volume. Work in the disconnected **guest terminal**. Set the actual mount path; proceed only when `findmnt` shows the intended unlocked encrypted filesystem. Review the exact CN `X2-Issuing.dhrubotara.test` and RSA 3072 public key before signing.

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
   sha256sum "$LAB/xfer/x2-issuing.csr"
   ```

   ```bash
   openssl req -in "$LAB/xfer/x2-issuing.csr" -noout -verify -subject -text
   ```

2. Create a separate X2 root CA once under the encrypted volume's writable `root-state` parent. Sign the approved intermediate and export only the public root. Record the fingerprint and shut down the ceremony using [Stage 02 C4](../02-ca.md#c4--export-public-files-and-take-the-root-offline) before reconnecting and sending `x2-root.pem` and `x2-issuing.pem` to the Server.

   ```bash
   bash "$KIT/extensions/ca.sh" init "$ROOT_MOUNT/root-state/x2" X2-Root.dhrubotara.test
   ```

   ```bash
   bash "$KIT/extensions/ca.sh" sign-ca "$ROOT_MOUNT/root-state/x2" "$LAB/xfer/x2-issuing.csr" "$LAB/xfer/x2-issuing.pem"
   ```

   ```bash
   cp "$ROOT_MOUNT/root-state/x2/ca.pem" "$LAB/xfer/x2-root.pem"
   ```

   ```bash
   openssl x509 -in "$LAB/xfer/x2-root.pem" -noout -fingerprint -sha256
   ```

### C2 — Verify the token-issued leaf

1. After the Server sends `x2-leaf.pem`, verify it as a TLS server leaf with the expected hostname. Save the public result, issuance approval and serial with the Server's non-extractable attribute evidence. Describe recovery from loss of the token (a new token-backed key and new intermediate, followed by leaf reissue and status/trust changes under the relevant policy).

   ```bash
   openssl verify -purpose sslserver -verify_hostname token.dhrubotara.test -CAfile "$LAB/xfer/x2-root.pem" -untrusted "$LAB/xfer/x2-issuing.pem" "$LAB/xfer/x2-leaf.pem"
   ```
