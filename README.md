# asuswrt-merlin-bandwidth-nodes

Learnings and reusable scripts from running bandwidth-sharing nodes (**Honeygain** and **EarnApp**) on an **ASUS TUF-AX3000 V2** router running **ASUSWRT-Merlin `388.13_2-gnuton1`** (`Linux 4.19.183 armv7l`).

> **AI Assistance & Disclaimer:** Documentation and scripts were created with assistance from **Antigravity (Google DeepMind)**. Provided as-is for experimental/educational use; running third-party bandwidth-sharing binaries on a router may violate ISP/service Terms of Service, expose your residential IP to third-party traffic, or impact router stability. No credentials, keys, or proprietary binaries are included in this repository.

## Hardware & OS Environment

| Property | Value |
| --- | --- |
| Router | ASUS TUF-AX3000 V2 |
| Firmware | ASUSWRT-Merlin `388.13_2-gnuton1` |
| Kernel / Arch | `Linux 4.19.183 armv7l` (CPU has `vfp neon vfpv3 vfpv4`) |
| Userspace ABI | **soft-float (`armel`)**, `/lib/ld-linux.so.3`, Entware glibc `2.27` |
| RAM / Swap | `508 MB` RAM + `2 GB` swap on USB SSD (`/tmp/mnt/<USB_LABEL>`) |
| Storage | `128 GB` SATA SSD via USB bridge, ext4 **with journal** |

## Summary of Results

| Service | Status | Notes |
| --- | --- | --- |
| **Honeygain** (`honeygain/honeygain:latest`, `linux/arm/v7`) | Working | Bundled container's `armhf` glibc + `ld-linux-armhf.so.3` alongside `honeygain`, `libhg.so.2.0.0`, and `libmsquic.so.2`. Authenticates, logs to `logger -t honeygain`, auto-restarts, persists across reboots. |
| **EarnApp** (`earnapp-ssl3-arm7l-1.665.73`) | Removed | Statically linked `arm7l` binary runs natively (same `1.665.73` build timestamp as `aarch64`), connects to Bright Data (`perr_20_svc_connected`, `perr_21_svc_tun_ready`, active `:443` sockets), **but** linking URL returned `"The device is not found"` even after resetting `/etc/earnapp` and regenerating the UUID. |

## Key Learnings

### 1. Honeygain (`armhf` on `armel` without Docker or `chroot`)
- `honeygain/honeygain:latest` on Docker Hub publishes a `linux/arm/v7` manifest, but the binary is **hard-float (`armhf`)** requesting `/lib/ld-linux-armhf.so.3`.
- ASUSWRT-Merlin userspace is **soft-float (`armel`)** (`/lib/ld-linux.so.3`), even though the ARMv7 CPU supports hardware VFPv3/v4/NEON.
- **Solution:** Pull the image layers directly from the Docker Registry HTTP API using `curl`, `jq`, and `tar` (no Docker daemon needed), extract `app/honeygain`, `usr/lib/libhg.so.2.0.0`, `usr/lib/libmsquic.so.2`, and the minimal `armhf` glibc libraries from the base layer, and run via:
  ```sh
  ./lib/ld-linux-armhf.so.3 --library-path ./lib ./honeygain "$@"
  ```
- This leaves `/lib` and `/opt/lib` completely untouched.
- If a device name is already active on your Honeygain account, startup fails with `Please choose a different device name. Device with this name is already active.` — change `HG_DEVICE` in `honeygain.conf`.

### 2. EarnApp (`arm7l` static binary)
- Despite official docs mentioning 64-bit OS requirements, `https://brightdata.com/static/earnapp/install.sh` still references `earnapp-ssl3-arm7l-1.665.73` (and `earnapp-arm7l-1.665.73`).
- Both `arm7l` and `aarch64` builds had the exact same `Last-Modified` header (`Thu, 03 Sep 2026 18:03:50 GMT`).
- The `arm7l` binary is **statically linked** (`~37.6 MB`) and runs directly on ASUSWRT-Merlin with no dynamic loader wrapper.
- It stores state in `/etc/earnapp` (volatile tmpfs on Merlin), so it must be symlinked to persistent storage (e.g., `/tmp/mnt/<USB_LABEL>/earnapp/etc`).
- `earnapp run` exits immediately until `/etc/earnapp/status` contains `enabled`.
- **Unresolved linking issue:** After starting with `status=enabled`, EarnApp established `:443` connections and wrote `perr_20_svc_connected` / `perr_21_svc_tun_ready` / `perr_22_svc_tun_1b`. However, `earnapp.com/r/sdk-node-...` consistently returned `"The device is not found"`, even after wiping `/etc/earnapp` and regenerating a fresh UUID. Likely causes include:
  - Running alongside `tor`, `snowflake-proxy`, and `honeygain` on the same IP.
  - `netstat` showing sockets bound across multiple interfaces including VPN and link-local addresses in addition to the WAN IP.
  - Propagation delay, account device limit, or backend rejection of `arm7l` / router environments.
- EarnApp was cleanly uninstalled from the router (`/tmp/mnt/<USB_LABEL>/earnapp`, `/etc/earnapp`, and its `/jffs/scripts/services-start` line removed).

## Repository Contents

- [`honeygain/extract-honeygain-armv7.sh`](honeygain/extract-honeygain-armv7.sh) — Downloads and packages `honeygain` (`linux/arm/v7`) + minimal `armhf` runtime libs into a tarball-ready directory without Docker.
- [`honeygain/run.sh`](honeygain/run.sh) — Wrapper script invoking `ld-linux-armhf.so.3`.
- [`honeygain/start.sh`](honeygain/start.sh) — Supervisor loop with PID guard, credential check, `logger -t honeygain`, and 15s restart backoff.
- [`honeygain/honeygain.conf.example`](honeygain/honeygain.conf.example) — Credentials template (`chmod 600` on router).
- [`earnapp/start.sh`](earnapp/start.sh) — Reference supervisor script with `/etc/earnapp` persistence symlink.
- [`services-start.snippet.sh`](services-start.snippet.sh) — Example `/jffs/scripts/services-start` hook inside an Entware-wait block.

## Quick Start (Honeygain)

1. Run on a Linux workstation:
   ```sh
   ./honeygain/extract-honeygain-armv7.sh ./honeygain-bundle
   ```
2. Copy the bundle and scripts to `/tmp/mnt/<USB_LABEL>/honeygain/` on the router:
   ```sh
   tar -C ./honeygain-bundle -czf - . | ssh <user>@<router> 'mkdir -p /tmp/mnt/<USB_LABEL>/honeygain && tar -xzf - -C /tmp/mnt/<USB_LABEL>/honeygain'
   ```
3. Copy `honeygain.conf.example` to `honeygain.conf`, set `chmod 600`, fill in `HG_EMAIL`, `HG_PASS`, `HG_DEVICE`, and set `HG_TOU_ACCEPT=1`.
4. Add `/tmp/mnt/<USB_LABEL>/honeygain/start.sh &` to `/jffs/scripts/services-start` (see `services-start.snippet.sh`).
5. Start it:
   ```sh
   /tmp/mnt/<USB_LABEL>/honeygain/start.sh &
   ```
6. Monitor logs:
   ```sh
   grep honeygain /jffs/syslog.log | tail -n 20
   ```
