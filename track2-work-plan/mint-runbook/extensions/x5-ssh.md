# X5 — Short-lived SSH user certificates

**Pass:** the approved user logs in with a certificate, the bare key does not work, and the same certificate fails on a new connection after expiry. Use a dedicated unprivileged account and a separate lab-only SSH listener on port `2225`.

## Server setup

1. Install the package during Stage 01. If this is a vanilla guest with no other SSH use, stop/disable any distro `ssh.socket` and `ssh.service` after installation. Run each command only if that unit exists. The extension starts its own dedicated daemon later, so the distribution default is unnecessary. Add a firewall rule for Client-to-Server TCP `2225` only if needed by your guest firewall.

   ```bash
   sudo apt install openssh-server
   ```

   ```bash
   sudo systemctl disable --now ssh.socket
   ```

   ```bash
   sudo systemctl disable --now ssh.service
   ```

2. On the isolated Server, create the dedicated user once. This account should have no sudo or administrator group. Set a distinct strong password through the prompt so the local account is not locked on systems that check account state; the dedicated SSH daemon disables both password and keyboard-interactive authentication.

   ```bash
   source "$HOME/pki-lab/lab.env"
   ```

   ```bash
   sudo useradd --create-home --shell /bin/bash lab-ssh
   ```

   ```bash
   sudo passwd lab-ssh
   ```

   ```bash
   id lab-ssh
   ```

3. Generate the **user-signing CA** and a separate **server host key** once. Protect the user CA with a passphrase. The host key is root-owned and left unencrypted for unattended daemon startup. Install the public user CA and the dedicated daemon configuration. If needed, edit the installed config's `ListenAddress` to match your lab.

   ```bash
   ssh-keygen -t ed25519 -f "$LAB/keys/x5-user-ca" -C track2-x5-user-ca
   ```

   ```bash
   sudo install -d -m 700 /etc/track2-x5
   ```

   ```bash
   sudo ssh-keygen -t ed25519 -N '' -f /etc/track2-x5/host -C track2-x5-host
   ```

   ```bash
   sudo install -m 644 "$LAB/keys/x5-user-ca.pub" /etc/track2-x5/user-ca.pub
   ```

   ```bash
   sudo install -m 644 "$KIT/extensions/x5-sshd.conf" /etc/track2-x5/sshd.conf
   ```

4. Check and start the daemon. A fresh system sometimes needs `/run/sshd` after disabling the distro service. Confirm the listener is bound to the Server lab address and port `2225` only. Record and export **the public host key** for the Client's server identity check.

   ```bash
   sudo install -d -m 755 /run/sshd
   ```

   ```bash
   sudo /usr/sbin/sshd -t -f /etc/track2-x5/sshd.conf
   ```

   ```bash
   sudo systemd-run --unit=track2-x5-sshd /usr/sbin/sshd -D -e -f /etc/track2-x5/sshd.conf
   ```

   ```bash
   sudo ss -lntp
   ```

   ```bash
   sudo ssh-keygen -lf /etc/track2-x5/host.pub
   ```

   ```bash
   sudo install -m 644 /etc/track2-x5/host.pub "$LAB/xfer/x5-host.pub"
   ```

5. After Client C1 sends `x5-user.pub`, verify the approved fingerprint. Sign the approved public key for `lab-ssh` only, giving the Client a two-minute validity window. Have the Client ready before signing. Send `x5-user-cert.pub` and `x5-host.pub`, and communicate the host fingerprint independently. The signed certificate is public.

   ```bash
   ssh-keygen -lf "$LAB/xfer/x5-user.pub"
   ```

   ```bash
   ssh-keygen -s "$LAB/keys/x5-user-ca" -I track2-x5-admin -n lab-ssh -V -1m:+2m "$LAB/xfer/x5-user.pub"
   ```

   ```bash
   ssh-keygen -Lf "$LAB/xfer/x5-user-cert.pub"
   ```

6. Check the journal for the accepted certificate, a denied bare-key attempt, and the expired certificate result. After Client C2, stop this listener. Preserve the sanitized logs and that certificate's public metadata.

   ```bash
   sudo journalctl -u track2-x5-sshd.service --utc --no-pager
   ```

   ```bash
   sudo systemctl stop track2-x5-sshd.service
   ```

## Client setup

### C1 — Create the user key and pin the server

1. Generate the user key in the Client's private directory and set its passphrase. Copy only the public `.pub` file to the exchange. Give the fingerprint independently to the Server reviewer. If SSH tools are not installed, install `openssh-client` during Stage 01 package access.

   ```bash
   source "$HOME/pki-lab/lab.env"
   ```

   ```bash
   ssh-keygen -t ed25519 -f "$LAB/keys/x5-user" -C track2-x5-client
   ```

   ```bash
   ssh-keygen -lf "$LAB/keys/x5-user.pub"
   ```

   ```bash
   cp "$LAB/keys/x5-user.pub" "$LAB/xfer/x5-user.pub"
   ```

2. Compare the received host fingerprint to the independently supplied Server fingerprint, then create a dedicated `known_hosts` file for that host and port. The login below requires this pinned server identity. Keep the signed user cert in `xfer/` so the bare-key test does not auto-load a certificate beside `keys/x5-user`.

   ```bash
   ssh-keygen -lf "$LAB/xfer/x5-host.pub"
   ```

   ```bash
   printf '[%s]:2225 %s\n' "$SERVER_IP" "$(cat "$LAB/xfer/x5-host.pub")" > "$LAB/public/x5-known-hosts"
   ```

### C2 — Check valid, bare-key and expired access

1. Check the printed validity window and use the certificate immediately. Expect `lab-ssh` from `whoami`. Supply the user-key passphrase when prompted.

   ```bash
   ssh-keygen -Lf "$LAB/xfer/x5-user-cert.pub"
   ```

   ```bash
   ssh -F /dev/null -p 2225 -o StrictHostKeyChecking=yes -o UserKnownHostsFile="$LAB/public/x5-known-hosts" -o IdentitiesOnly=yes -o IdentityAgent=none -o CertificateFile="$LAB/xfer/x5-user-cert.pub" -i "$LAB/keys/x5-user" "lab-ssh@$SERVER_IP" whoami
   ```

2. Before expiry, run an attempt without `CertificateFile`. Expect `Permission denied (publickey)` because this listener accepts only signed user certificates. Check that the above certificate was not copied into `keys/` as an auto-discoverable sidecar.

   ```bash
   ssh -F /dev/null -p 2225 -o StrictHostKeyChecking=yes -o UserKnownHostsFile="$LAB/public/x5-known-hosts" -o IdentitiesOnly=yes -o IdentityAgent=none -i "$LAB/keys/x5-user" "lab-ssh@$SERVER_IP" whoami
   ```

3. After the printed deadline (do not change either clock), repeat the **exact** certificate command from step 1. It must now be refused, with the Server journal showing certificate expiry. Existing sessions are a separate policy question; this test uses a new connection each time. Record the UTC test time and both outcomes.

   ```bash
   date -u
   ```
