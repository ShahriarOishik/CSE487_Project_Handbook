# 01 — Configure the installed Mint Xfce VMs

Mint **22.x** is the reference. Use an Xfce terminal **inside the named VM** unless a step says **Hypervisor**, which means the VM manager on your physical computer. Run one command block at a time and check its result before going on. This stage ends with a working isolated network and two pre-key snapshots.

| Role | Name | Lab IPv4 address | What it will do later |
|---|---|---|---|
| Server | `pki-server` | `192.168.56.10/24` | Run the issuing CA container, Nginx, the upload backend, and PDF signing |
| Client | `pki-client` | `192.168.56.20/24` | Act as the patient, branch device, and doctor; briefly host the offline root container |

**Order:** Prepare the [Server](#1-server-setup) through S4 and the [Client](#2-client-setup) through C4 while package access is available. Then do the [hypervisor network switch](#3-switch-over-and-check-the-two-vms-together). Return to S5 and C5 to set the static addresses. Finish the joint checks and Client root-storage rehearsal before taking snapshots.

## 1. Server setup

### S1 — Identify the Server and check its resources

1. Choose which VM will be the Server and label it in the hypervisor so you don't accidentally configure the same VM twice. Boot it and log in with the regular account that will operate the lab.
2. Check the release and architecture. Record them in A8 so others know which package versions to expect.

   ```bash
   cat /etc/os-release
   ```

   ```bash
   uname -m
   ```

3. Check available memory and disk space. Around 2 GB of RAM per guest is a starting point if the host can spare it; leave disk room for the CA image, logs, and snapshots.

   ```bash
   free -h
   ```

   ```bash
   df -h /
   ```

### S2 — Copy the kit into the Server's home directory

1. Create a private working directory. Mode `700` gives only your guest account access.

   ```bash
   install -d -m 700 "$HOME/pki-lab"
   ```

2. On the host, locate the project's `track2-work-plan/mint-runbook/kit` folder. Copy the **folder** into `~/pki-lab` in the Server using Thunar and a temporary hypervisor shared folder, the hypervisor's file-copy feature, or removable exchange media. Keep the copy on the VM's disk. Disconnect the share or media after copying.
3. Check that the files are one level under `kit`, not in `kit/kit`. Expect `Containerfile`, `root.cnf`, `issuing.cnf`, `pdf-requirements.txt`, and `stage01-check.sh` among the files.

   ```bash
   ls "$HOME/pki-lab/kit"
   ```

4. Create the directories later stages expect. `xfer` is for public handoffs; `public` is for locally installed public certificates; `keys` is private; `evidence`, `requests`, and `approvals` hold the project records.

   ```bash
   install -d -m 700 "$HOME/pki-lab/"{xfer,public,keys,evidence,requests,approvals}
   ```

5. Install the shared lab settings. On an existing setup, inspect `lab.env` first so you don't overwrite custom addresses.

   ```bash
   install -m 600 "$HOME/pki-lab/kit/lab.env" "$HOME/pki-lab/lab.env"
   ```

### S3 — Install Server packages and prepare the tools

1. **Hypervisor:** if you need internet access for installation, use temporary **NAT** with no inbound port forwarding. Update the package index inside the guest so apt uses the current Mint repositories.

   ```bash
   sudo apt update
   ```

2. Install the container tools, OpenSSL, curl, Python virtual-environment support, and network utilities. `uidmap`, `netavark`, `aardvark-dns`, and `slirp4netns` support rootless Podman; Stage 02 depends on the internal network working as your regular user.

   ```bash
   sudo apt install podman uidmap netavark aardvark-dns slirp4netns openssl curl ca-certificates python3-venv iproute2 iputils-ping tcpdump
   ```

3. Install Nginx. It will serve the portal, uploads, and CRLs in later stages.

   ```bash
   sudo apt install nginx
   ```

4. Stop and disable the stock Nginx service until Stage 03 installs the lab configuration. On a previously configured VM, review the existing service before changing it.

   ```bash
   sudo systemctl disable --now nginx
   ```

5. Verify the command is installed, then check that the service is stopped. Expect `inactive` from the second command; `systemctl is-active` returns a nonzero status when it is inactive.

   ```bash
   nginx -v
   ```

   ```bash
   systemctl is-active nginx
   ```

6. Make a Python environment for the sample PDF signing tools. This keeps the project's dependencies separate from Mint's system Python packages.

   ```bash
   python3 -m venv "$HOME/pki-lab/pdf-venv"
   ```

7. Install the versions listed in the kit while NAT is still available.

   ```bash
   "$HOME/pki-lab/pdf-venv/bin/pip" install -r "$HOME/pki-lab/kit/pdf-requirements.txt"
   ```

8. Check dependency consistency and confirm the PDF tool starts. Expect `No broken requirements found` and help listing `report`, `sign`, `edit`, and `verify`.

   ```bash
   "$HOME/pki-lab/pdf-venv/bin/pip" check
   ```

   ```bash
   "$HOME/pki-lab/pdf-venv/bin/python" "$HOME/pki-lab/kit/pdf-tool.py" --help
   ```

9. Check that the Xfce NetworkManager editor is available for S5. Expect a path to the command. On a minimal guest, if it is missing, install the editor while NAT is still available.

   ```bash
   command -v nm-connection-editor
   ```

   Only if the command is missing:

   ```bash
   sudo apt install network-manager-gnome
   ```

### S4 — Build and test the Server's issuing-CA container image

1. Build the CA image while package access is available. This downloads the Ubuntu base and installs the OpenSSL and IP tools inside it. Run Podman **without** `sudo`, using the same guest account in Stage 02.

   ```bash
   podman build -t localhost/track2-ca:1 "$HOME/pki-lab/kit"
   ```

2. Run the local image with networking disabled. `--pull=never` confirms it can start later without retrieving anything. Expect the image's OpenSSL version.

   ```bash
   podman run --rm --pull=never --network none localhost/track2-ca:1 openssl version
   ```

3. Run the Server rehearsal. It creates a temporary rootless internal network, makes sure the container has no IPv4 or IPv6 default route, verifies that it can write to a mounted guest directory, and then cleans up. Expect `PASS: rootless internal network and writable mount`.

   ```bash
   bash "$HOME/pki-lab/kit/stage01-check.sh" server
   ```

4. If the rehearsal fails, check the network backend and your subordinate-ID entries while package access is available. Missing entries in `/etc/subuid` or `/etc/subgid` must be corrected by the VM administrator with unused, nonoverlapping ranges. Don't switch to `sudo podman`, which uses a different image and container store.

   ```bash
   podman info --format '{{.Host.NetworkBackend}}'
   ```

   ```bash
   grep "^$(id -un):" /etc/subuid /etc/subgid
   ```

### S5 — Set the Server name and static lab address

**Do this after the [hypervisor network switch](#3-switch-over-and-check-the-two-vms-together).**

1. Name the guest so the prompt, logs, and snapshots can be identified.

   ```bash
   sudo hostnamectl set-hostname pki-server
   ```

2. Edit the guest's local hostname and lab name mappings. Put `pki-server` on the `127.0.1.1` line if that line still names the old hostname. Keep `127.0.0.1 localhost`. Add the lab mapping below once; all four names belong on the **Server IP**. `wrong-name` is for a later certificate-name test. If there is a matching old lab mapping, replace it rather than adding a duplicate. Save and exit the editor (in Nano, **Ctrl+O**, **Enter**, then **Ctrl+X**).

   ```bash
   sudoedit /etc/hosts
   ```

   ```text
   192.168.56.10 portal.dhrubotara.test upload.dhrubotara.test pki.dhrubotara.test wrong-name.dhrubotara.test
   ```

3. Identify the wired interface so you edit the right connection profile. Names vary by hypervisor, such as `enp0s3` or `ens33`.

   ```bash
   ip -br link
   ```

4. Open the connection editor, select the **Wired** profile for that lab interface, and edit it. Under **IPv4 Settings** choose **Manual** and enter address `192.168.56.10`, netmask `255.255.255.0` (or prefix `24`), and leave **Gateway**, **DNS servers**, and **Search domains** empty. If shown, enable **Use this connection only for resources on its network**. Under **IPv6 Settings** choose **Disabled**. Save, then disconnect and reconnect the wired profile from the Xfce network menu. This gives the Server a stable address without an external route.

   ```bash
   nm-connection-editor
   ```

5. Verify the address is applied to the intended interface. Expect `192.168.56.10/24`. If you still see an old DHCP address, select the saved manual profile and check that another wired profile hasn't reactivated on the same interface.

   ```bash
   ip -br addr
   ```

## 2. Client setup

### C1 — Identify the Client and check its resources

1. Label the other VM as the Client in the hypervisor. Use its regular guest account for the branch, browser, PDF verifier, and offline root container.
2. Record the Mint release and architecture in A8.

   ```bash
   cat /etc/os-release
   ```

   ```bash
   uname -m
   ```

3. Check the available memory and disk space. The Client needs room for the CA image, browser, PDF environment, and snapshot as well as the desktop.

   ```bash
   free -h
   ```

   ```bash
   df -h /
   ```

### C2 — Copy the kit into the Client's home directory

1. Create the working directory with access limited to the guest account.

   ```bash
   install -d -m 700 "$HOME/pki-lab"
   ```

2. Copy the same project `kit` folder into `~/pki-lab` on the Client using the temporary transfer method from S2. Copy it onto the local guest disk; this is important because the offline root container must be usable after the share is disconnected. Check the expected files are visible directly inside `kit`.

   ```bash
   ls "$HOME/pki-lab/kit"
   ```

3. Make the standard directories with mode `700`. The branch key will stay in `keys` on the Client; only the CSR and public files will go through `xfer`.

   ```bash
   install -d -m 700 "$HOME/pki-lab/"{xfer,public,keys,evidence,requests,approvals}
   ```

4. Copy the shared lab settings into place. If you use a custom subnet, both VMs must use the same Server and Client values in this file.

   ```bash
   install -m 600 "$HOME/pki-lab/kit/lab.env" "$HOME/pki-lab/lab.env"
   ```

### C3 — Install Client packages and prepare the verification tools

1. **Hypervisor:** use temporary NAT if needed, with no inbound port forwarding. In the guest, refresh the package index.

   ```bash
   sudo apt update
   ```

2. Install the common tools. The Client needs its own Podman image for the root ceremony, curl and OpenSSL for TLS/CRL checks, and Python for PDF verification.

   ```bash
   sudo apt install podman uidmap netavark aardvark-dns slirp4netns openssl curl ca-certificates python3-venv iproute2 iputils-ping tcpdump
   ```

3. Install the Client tools: Zenity for the PDF file picker, Disks for managing removable storage, and `cryptsetup-bin` for Linux encrypted volumes.

   ```bash
   sudo apt install zenity gnome-disk-utility cryptsetup-bin
   ```

4. Install the TLS scanner. If apt can't find it, use the package search below, then install the matching distribution package or an official release while package access is available. Record the executable path for Stage 03.

   ```bash
   sudo apt install testssl.sh
   ```

   Only if the package can't be found:

   ```bash
   apt-cache search testssl
   ```

5. Confirm the scanner starts. The Ubuntu-based Mint package normally provides `testssl`; if your install provides `testssl.sh` instead, run the second command.

   ```bash
   testssl --version
   ```

   ```bash
   testssl.sh --version
   ```

6. Check the curl backend. The first line must include `OpenSSL` for the branch CRL-checking command used later. Also open **Firefox** and **Disks** from the Mint menu once to check they're available.

   ```bash
   curl -V
   ```

7. Create the Client's own Python environment and install the kit's dependencies. It will verify the signed PDFs rather than sign them.

   ```bash
   python3 -m venv "$HOME/pki-lab/pdf-venv"
   ```

   ```bash
   "$HOME/pki-lab/pdf-venv/bin/pip" install -r "$HOME/pki-lab/kit/pdf-requirements.txt"
   ```

8. Check the dependencies and verify the CLI starts. Expect no broken requirements and help for the four PDF subcommands.

   ```bash
   "$HOME/pki-lab/pdf-venv/bin/pip" check
   ```

   ```bash
   "$HOME/pki-lab/pdf-venv/bin/python" "$HOME/pki-lab/kit/pdf-tool.py" --help
   ```

9. Check that the NetworkManager editor is installed for C5. If the command is missing, install it before disconnecting NAT.

   ```bash
   command -v nm-connection-editor
   ```

   Only if the command is missing:

   ```bash
   sudo apt install network-manager-gnome
   ```

### C4 — Build and test the Client's offline-root container image

1. Build the same image locally as the regular guest user. The Server's image store is separate, so building it there does not make it available here.

   ```bash
   podman build -t localhost/track2-ca:1 "$HOME/pki-lab/kit"
   ```

2. Confirm the image runs without network access or an image pull. Expect an OpenSSL version. If Podman reports missing subordinate IDs, use the checks in S4 on this guest before disconnecting NAT.

   ```bash
   podman run --rm --pull=never --network none localhost/track2-ca:1 openssl version
   ```

### C5 — Set the Client name and static lab address

**Do this after the [hypervisor network switch](#3-switch-over-and-check-the-two-vms-together).**

1. Set the guest name to distinguish its evidence from the Server's.

   ```bash
   sudo hostnamectl set-hostname pki-client
   ```

2. Edit the local host mappings. Update the old name on the `127.0.1.1` line to `pki-client` if needed and keep the localhost line. Add the same `.test` mapping as on the Server. These are **service names** and must resolve to `192.168.56.10`, even on the Client.

   ```bash
   sudoedit /etc/hosts
   ```

   ```text
   192.168.56.10 portal.dhrubotara.test upload.dhrubotara.test pki.dhrubotara.test wrong-name.dhrubotara.test
   ```

3. Find the lab interface to identify the matching wired profile.

   ```bash
   ip -br link
   ```

4. Open the connection editor and edit the **Wired** profile for the lab interface. In **IPv4 Settings** choose **Manual**, set `192.168.56.20` with netmask `255.255.255.0` (or prefix `24`), and leave **Gateway**, **DNS servers**, and **Search domains** empty. If shown, enable **Use this connection only for resources on its network**. Disable IPv6 for this profile. Save, disconnect, and reconnect it from the Xfce network menu. The Client should now have a direct route to the Server's subnet.

   ```bash
   nm-connection-editor
   ```

5. Verify the Client has `192.168.56.20/24` on the intended lab interface. An old DHCP address means you should select the manual profile and check for competing active profiles.

   ```bash
   ip -br addr
   ```

### C6 — Rehearse the detachable offline-root storage

**Do this after joint network and file-transfer checks.** Use the root environment agreed with your instructor. If it is a dedicated VM instead of the Client, prepare and test the CA image and detachable storage there.

1. In the **hypervisor**, disconnect the Client's virtual network cable and all host shares. Disable shared clipboard and drag-and-drop during this rehearsal and the Stage 02 ceremony. Attach a **separate empty USB or secondary virtual disk**. If your hypervisor cannot hot-attach or detach the disk, shut down the guest for those actions. Use a separate disk from any public exchange media.
2. Open **Disks** on the Client. Identify the newly attached device by its size and device name. For an empty disk only: select the new device, use the disk menu to initialize a partition table if needed, and create a password-protected ext4 (LUKS) partition. Name the filesystem `TRACK2-ROOT`. Formatting erases the selected disk, so verify it is the new device and not the Mint system disk. An existing dedicated LUKS volume can be unlocked without formatting. If using a virtual disk, keep its backing file separate from the VM system disk and restrict access to it on the host.
3. Unlock and mount the volume in Disks or Thunar. Check that the encrypted partition shows `crypto_LUKS` and the decrypted filesystem beneath it has a mount point. Record the actual mount path for Stage 02; it may differ from the example.

   ```bash
   lsblk -o NAME,TYPE,FSTYPE,LABEL,MOUNTPOINTS
   ```

4. Set the mount-path variable in the terminal. Substitute the exact path you just confirmed if different. Check the mount point in a separate command. Continue only if the output is the intended decrypted filesystem.

   ```bash
   ROOT_MOUNT="/media/$USER/TRACK2-ROOT"
   ```

   ```bash
   findmnt --mountpoint "$ROOT_MOUNT"
   ```

5. Run the storage rehearsal. The script confirms the path is an actual mount backed by a decrypted block device, then creates the inner `root-state` directory for the regular guest account. It starts the local CA image without networking, writes a temporary marker, and removes it. It creates no keys. Expect `PASS: offline root container can write to the mounted root volume`.

   ```bash
   bash "$HOME/pki-lab/kit/stage01-check.sh" root "$ROOT_MOUNT"
   ```

6. Unmount the filesystem, then lock the encrypted device in Disks. Detach it from the VM in the hypervisor. The mount lookup below should produce no output and return nonzero; the hypervisor settings should show the root disk is detached. Reconnect the Client's lab cable only after those checks.

   ```bash
   findmnt --mountpoint "$ROOT_MOUNT"
   ```

7. Confirm the Client can reach the Server again. If you opened a new terminal during the disk rehearsal, load the settings before running the ping. If you used the HTTP fallback because ICMP was blocked, repeat that fallback instead.

   ```bash
   source "$HOME/pki-lab/lab.env"
   ```

   ```bash
   ping -c 2 "$SERVER_IP"
   ```

## 3. Switch over and check the two VMs together

### A — Switch the hypervisor to the lab network

1. After S1–S4 and C1–C4 pass, shut down both guests from their desktops. In the **hypervisor**, remove or disable all NAT/bridged adapters and port forwards. Give each VM **one** lab adapter. Use the same isolated network on both VMs:
   - **VirtualBox:** choose **Internal Network**, enter `track2-lab` on both, and tick **Cable Connected**. If using a host-only network, choose the same one on both, avoid DHCP/address conflicts and ensure the host isn't forwarding traffic onto other networks.
   - **VMware:** choose the same **LAN Segment**, or a host-only network without forwarding.
   - **KVM/virt-manager:** select the same isolated virtual network with no forwarding (not the default NAT network), and ensure the virtual NIC's link is active.
2. Keep the reference subnet if it doesn't conflict with a host-only network's existing assignments. If you choose a different free subnet, record both static addresses, substitute them in S5 and C5 (including the `/etc/hosts` mapping), update `~/pki-lab/lab.env` on both guests, and update the Stage 03 Nginx `listen` addresses before starting it.
3. Boot both guests. Return to [S5](#s5--set-the-server-name-and-static-lab-address) for the Server and [C5](#c5--set-the-client-name-and-static-lab-address) for the Client before checking reachability.

### B — Verify the resulting addresses, routes, names, and clocks

1. **On each guest**, load the lab settings in the terminal. These supply `$LAB`, `$SERVER_IP` and `$CLIENT_IP`. Repeat this in any new terminal for commands that use those values.

   ```bash
   source "$HOME/pki-lab/lab.env"
   ```

2. Confirm the expected hostname (`pki-server` or `pki-client`). The two guest names should differ.

   ```bash
   hostnamectl --static
   ```

3. Review the IPv4 route table. With the reference addresses, expect a connected route for `192.168.56.0/24` and **no `default` route**. The IPv6 default route check should be empty. A default route means a guest profile or hypervisor adapter still needs attention. Use these local checks and the hypervisor settings to verify isolation.

   ```bash
   ip -4 route
   ```

   ```bash
   ip -6 route show default
   ```

4. Look up the four lab names. Each must map to the Server address, even when the lookup runs on the Client.

   ```bash
   getent hosts portal.dhrubotara.test upload.dhrubotara.test pki.dhrubotara.test wrong-name.dhrubotara.test
   ```

5. Compare both guests' UTC time to a trusted clock. If either is off, correct it before issuing any certificates; even an out-of-sync guest can look healthy until OpenSSL starts checking validity dates. `timedatectl` may show the time service isn't synchronized while offline; check the displayed time itself.

   ```bash
   date -u
   ```

   ```bash
   timedatectl
   ```

6. Review the listening sockets on both guests to record the starting exposure. Local-only services on `127.0.0.1` are different from services listening on the lab IP or every interface. Nginx should be stopped at this point. Investigate unexpected lab-facing listeners before continuing.

   ```bash
   sudo ss -lntup
   ```

### C — Check reachability in both directions

1. **Server:** ping the Client. Replies show that the path works from Server to Client.

   ```bash
   ping -c 2 "$CLIENT_IP"
   ```

2. **Client:** ping the Server. This is the direction later used by browser and branch uploads.

   ```bash
   ping -c 2 "$SERVER_IP"
   ```

3. If pings fail, first recheck the addresses, `/24` prefixes, virtual network name, active profile, and cable state. If ICMP alone is filtered, after approval use a temporary HTTP listener **only on the Server's lab IP** to prove that the Client can reach it. Leave the Server command running while you run the Client command below.

   **Server:**

   ```bash
   python3 -m http.server 8090 --bind "$SERVER_IP" --directory "$LAB/public"
   ```

   **Client:**

   ```bash
   curl --noproxy '*' --fail --max-time 5 "http://$SERVER_IP:8090/"
   ```

   Expect an HTML directory listing. Stop the listener on the Server with **Ctrl+C** and note that you used the fallback.

### D — Rehearse the public-file exchange

1. **Server:** create a harmless file to send to the Client.

   ```bash
   printf 'Public Stage 01 transfer from Server\n' > "$LAB/xfer/stage01-server.txt"
   ```

2. **Client:** create a different file to send back to the Server.

   ```bash
   printf 'Public Stage 01 transfer from Client\n' > "$LAB/xfer/stage01-client.txt"
   ```

3. Copy only those two files between guests. For example, in the hypervisor temporarily attach a dedicated **public-exchange** folder and use Thunar to copy each file from its source `~/pki-lab/xfer` to the destination's `~/pki-lab/xfer`. If shared folders are unavailable, use separate exchange media. This is how later stages move CSRs, public certificates, CRLs and test PDFs. Disconnect the share or exchange media after the rehearsal.
4. **On each guest**, check both file hashes. The corresponding hash on the two guests must match. The real CA state, `keys/`, and the encrypted root disk stay outside the public exchange.

   ```bash
   sha256sum "$LAB/xfer/stage01-server.txt" "$LAB/xfer/stage01-client.txt"
   ```

5. Do [C6](#c6--rehearse-the-detachable-offline-root-storage) now. Then save the checkpoint below.

## 4. Save the Stage 01 checkpoint

- [ ] Server and Client roles, resource checks, software versions, and PDF environment checks are recorded in A8. Both CA images start with `--pull=never`; the Server's internal network test passed.
- [ ] Both guests are on the same isolated network, with the expected addresses, names, reachable peer, and close UTC times. No NAT/bridged adapters, port forwards, or guest default routes remain. Unexpected listeners were resolved.
- [ ] Public-file hashes match in both directions and the exchange is disconnected. The intended encrypted root volume was mounted, written to by the network-disabled container, then locked and detached. The Client reconnected to the lab afterward.
- [ ] Use the hypervisor to save a named **pre-key baseline snapshot of each guest** (for example, `stage01-baseline-server` and `stage01-baseline-client`). Power down first if required by your hypervisor. Keep the root volume detached while taking snapshots.
- [ ] In `~/pki-lab/evidence/build-log.md` on each guest, record UTC date, operator, hypervisor network and adapter settings, address/route and reachability results, software versions, transfer hashes, root storage rehearsal result, and snapshot names. Record the actual root mount path for Stage 02, never its password.

Open or create that evidence file from the guest terminal. In Nano, save with **Ctrl+O**, press **Enter**, then exit with **Ctrl+X**.

```bash
nano "$HOME/pki-lab/evidence/build-log.md"
```

**Gate:** Complete the checklist, then continue to [Stage 02](02-ca.md) once approved.
