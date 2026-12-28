# Reproduce the reference lab

Read [Security and scope](SECURITY.md) first. This is a **manual, gated reference setup**, not a zero-touch installer. Public code has safer defaults than the original experiments; this exact public tree has host-side tests, not a clean-device installation result. A setup mismatch is a reason to stop, not to weaken SELinux, SSH or TLS.

## 1. Preflight the phone and host

1. Start from an **already rooted SM-A920F** you own, with Magisk and SELinux enforcing. Prepare recovery media first. Rooting, flashing and bootloader unlock are intentionally out of scope. Do not flash firmware from this repository; none is shipped.
2. Install Android platform tools on your Linux workstation using your distribution's package manager. Authorize only your workstation via USB. Pick the serial of the device *you* see in `adb devices -l`; use the same shell for the rest of this guide:

   ```bash
   adb devices -l
   export ANDROID_SERIAL='REPLACE_WITH_YOUR_USB_SERIAL'
   adb shell 'getprop ro.product.model; getenforce; su -c id'
   ```

3. Confirm that root can use `unshare -m`, chroot and both legacy `iptables` and `ip6tables` with conntrack and `*-restore --test --noflush`. Check Magisk BusyBox at `/data/adb/magisk/busybox`. This reference expects `swlan0` with `192.168.43.1/24` and the Android dnsmasq lease format at `/data/misc/dhcp/dnsmasq.leases`. If these differ, stop; adjust every consumer and retest together. Keep the workstation on an independent uplink while testing hotspot transitions.
4. Run the device-free tests from the repository root:

   ```bash
   ./tests/check.sh
   ```

## 2. Bootstrap Debian and USB SSH first

Obtain a Debian Bookworm ARM64 rootfs from a source you independently trust. Verify its provenance, checksum and archive paths before extraction. On a fresh target stage it via USB, then extract only into a **new** `/data/local/debian` with numeric ownership; preserve permissions. Do not overlay an existing phone install. The `a9-debian` launcher requires `dev`, `proc`, `sys` and `run` mountpoint directories in the rootfs and creates a private mount namespace. It does **not** create a network namespace. Use it first to confirm `dpkg --print-architecture` is `arm64`.

Inside the new chroot install `openssh-server`, `openssh-client`, `nginx`, `openssl`, `git`, `perl`, `iproute2`, `util-linux` and `ca-certificates` using Debian packages; do not enable default listeners or services during package installation. The lab account in the examples is `tee`. On a fresh rootfs only, ensure UID/GID 55000 and supplemental GID 3003 are free before creating `tee` (UID/GID 55000) and `android_inet` (GID 3003), and grant the group to the account. SSH is key only: use an account with a non-login password hash such as `*`, not an empty password, and verify public-key login. Put only a locally generated workstation public key into `/home/tee/.ssh/authorized_keys`; set user ownership 55000:55000, `.ssh` 0700 and `authorized_keys` 0600. Never copy the workstation private key to A9.

For USB mode install `sshd-a9.conf` as `/etc/ssh/sshd_config.d/00-a9.conf` **inside Debian** and ensure the main config includes that directory and no other file opens a listener. Generate and pin the phone's own `/etc/ssh/ssh_host_ed25519_key` (root 0600). Read the public key via the trusted USB root path, check its fingerprint, and add its entry under `[127.0.0.1]:2222` in `$HOME/.ssh/a9_known_hosts`. Use `$HOME/.ssh/a9_debian` for the workstation's SSH key, or edit your local wrapper. Test the config and login before configuring Hotspot services:

```bash
adb shell "su -c '/data/local/a9-debian /bin/sh -c \"mkdir -p /run/sshd && /usr/sbin/sshd -t && /usr/sbin/sshd -T\"'"
# Review effective listenaddress/authentication; then manually run a9-start once installed.
adb forward --no-rebind tcp:2222 tcp:2222
bash debian/scripts/ssh-usb id -un
```

Expect loopback `127.0.0.1:2222` only, `permitrootlogin no`, `passwordauthentication no` and USB login as `tee`. Do not continue if any check fails. Skip the forward command when the intended mapping already exists.

## 3. Stage the AP stack (do not enable boot hooks yet)

Use `adb push` to stage **only the named source files** in a temporary location you control. Compare SHA-256 to your local source before a trusted root shell copies them to their destinations. The following are device paths; prepend `/data/local/debian` on Android for paths marked **inside Debian**. Root owns scripts and configuration; use mode 0700 for executables/guard directories unless noted. Check ownership, SELinux labels and mount prerequisites on your device before running; do not make directories world-writable to fix errors.

| Source | Destination |
| --- | --- |
| `debian/scripts/a9-{debian,start,watch,status}` | Android `/data/local/`, same names |
| `network/firewall/{guard,rollback.sh,sync-stateful.sh,check-stateful.sh,watch-health.sh,watch-lifecycle.sh}` | Android `/data/local/a9-fw/` (root 0700) |
| `debian/scripts/a9-ap`, `a9-log` | `/usr/local/sbin/` inside Debian |
| `debian/scripts/{nginx-hotspot.in,sshd-hotspot.in}` | `/etc/a9/` inside Debian, root-only directory |
| `debian/scripts/a9-index.html` | `/var/www/a9/index.html` inside Debian, root 0644; web root root 0755 |
| `debian/scripts/a9-ai`, `a9-rag` (optional) | `/usr/local/bin/` inside Debian, root 0755 so the non-root user can run them |

Create `/var/lib/a9-lifecycle` inside Debian as root 0700 and keep `/var/www/a9/live` root-owned at mode 0755, mounted as a dedicated `tmpfs` before enabling status writes. Put TLS materials at the template's paths inside `/etc/a9/pki` (root-only directory). The nginx package must create its runtime directories. If a minimal rootfs lacks OpenSSL defaults or `/var/lib/nginx` children, repair the package installation before proceeding.

For TLS, follow the [lab PKI walkthrough](PKI.md) to generate and sign certificates without transferring private keys. Generate separate server and client keys on their respective endpoints. Create your own CA offline; sign CSRs with `serverAuth` + SAN `IP:192.168.43.1` (optionally `DNS:a9.local` if you set up resolution) for the server, and `clientAuth` for the client. Verify certificates, key pairing, hostname/IP and validity dates. Place only `a9-ca.crt`, `a9-server.crt` and the locally generated `a9-server.key` at the server's configured paths. Place the CA public certificate and client cert/key in `$HOME/.config/a9/` on your workstation as `a9-ca.crt`, `a9-notebook.crt`, `a9-notebook.key`; restrict key permissions. For an mTLS walkthrough, use the template's explicit trust (`ssl_verify_client on`) rather than installing the private CA into the OS-wide trust store. Never export the CA signing key to the phone.

Register your own Notebook MAC in Android `/data/local/.a9-notebook` and the optional web-only client in `.a9-client` (make an empty file if unused), both root 0600. They are local inputs, not public config. Verify active DHCP leases match the registrations. Add only non-sensitive demo files under `/var/www/a9/files`, if needed; directory listing is off. Use direct known URLs.

## 4. Verify, then enable lifecycle deliberately

With no hotspot clients connected, keep USB working. On a clean filter without `A9LAB_IN`, `bash network/firewall/stateful-preview.sh` proves parser acceptance and checks tables did not change. Rehearse the `guard` transaction with `arm 30`, `status <id>`, `rehearse <id>` and let the timer expire without confirmation (invoke via root under `/data/local/a9-fw/`; the rehearsal inserts RETURN-only hooks). Verify that both tables match the baseline. Don't rehearse on a live lab chain and don't apply generic iptables examples to Android global rules.

Mount the dedicated status tmpfs first (the `90-a9-server.sh` source shows how on the reference device). Then start `a9-watch` manually from a USB root shell in a controlled window, check `a9-ap` starts only after the firewall readback, and keep a recovery shell. Test syntax in the service namespace (`sshd -t/-T` and `nginx -t -c /run/ap-web.conf`), and verify runtime from the workstation:

```bash
python3 network/firewall/check-stateful.py --samples 3 --interval 5
bash debian/scripts/ssh-hotspot id -un
p="$HOME/.config/a9"
curl --noproxy '*' -fsS --max-time 5 --cacert "$p/a9-ca.crt" --cert "$p/a9-notebook.crt" --key "$p/a9-notebook.key" https://192.168.43.1:8080/status.json
```

Start with hotspot OFF (clean chain, USB only), then ON (rules verified before AP listeners), then OFF again (ACK before cleanup). Test a registered client, a missing client certificate, and a Guest with a different IP; confirm Guest Internet passes but service ports time out and firewall counters agree. Keep USB attached and don't repurpose the last active uplink. Only after manual recovery has worked, optionally install `90-a9-server.sh` and `91-a9-ap.sh` into `/data/adb/service.d/` as root 0700 and test after an explicitly scheduled reboot. Do not reboot just because a checker passes. `/data/local/a9-disabled` stops startup; it does not immediately undo active services or firewall rules. In recovery stop the watcher and verify AP listeners are gone before using the lab-only rollback script.

## 5. Optional Git and local inference

Create a bare Git repo as the non-root Debian account (e.g. `mkdir -p ~/git && git init --bare ~/git/lab.git`) and use SSH with the same pinned host key. Keep personal notes and Vault data outside Git. For AI, build a trusted ARMv8-A-compatible `llama-completion` executable from a pinned upstream source and verify your chosen GGUF separately before entering the chroot. Place them at the paths in `a9-ai` (or adjust a local copy), and run as a non-root user. The wrappers and model are optional; no inference process starts at boot. Point `A9_NOTES_DIR` to **your own** notes; treat all retrieved text and model responses as data, not shell commands.
