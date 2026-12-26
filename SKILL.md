---
name: home-residential-exit
description: Let a cloud agent operate domestic (e.g. Chinese) accounts through your home broadband residential IP instead of a datacenter IP, using a Tailscale private network + a lightweight sing-box proxy on a home Mac + a local forwarder + a self-hosted browser on the cloud VM.
---

# Home Residential Exit for Cloud Agents

## Problem

A cloud VM's IP is a datacenter IP, often overseas. Domestic platforms
(Xiaohongshu, Douyin, etc.) flag it: login challenges, rate limits, bans.
Buying residential proxies costs money and trust. If you already have a home
computer that stays on, use **your own home broadband as the exit** — the
platform sees the same residential IP as when you log in yourself.

## Architecture

```
Cloud VM                                   Home Mac (always on)
┌──────────────────────────────┐           ┌────────────────────────────┐
│ Self-hosted Chromium / curl  │           │ sing-box mixed proxy       │
│        │ 127.0.0.1:18081     │ Tailscale │  listen: <tailnet-ip>:18080│
│ Local forwarder (this skill) ├──────────►│  outbound: direct          │
│                              │  private  │  bind_interface: <Wi-Fi>   │
└──────────────────────────────┘  network  └─────────────┬──────────────┘
                                                         ▼
                                                  Home broadband exit
                                                  (residential IP)
```

Key points, learned the hard way:

1. **Only account-operation traffic uses this path.** Everything else on the
   VM keeps its normal route. One account = one fixed exit; never log the
   same account in from both the cloud IP and the home IP.
2. **Bind the physical interface.** If the home Mac also runs a VPN/proxy
   TUN (e.g. a Japan node), a plain `direct` outbound gets captured by the
   TUN and your "home exit" silently becomes the VPN exit. sing-box
   `bind_interface` on the direct outbound forces traffic out the physical
   Wi-Fi/Ethernet interface. Verify the exit IP after setup — do not assume.
3. **Listen only on the tailnet IP**, with username/password auth. Never
   expose the proxy on LAN/WAN.
4. **Lightweight**: sing-box single process ~25 MB RSS. Log level `warn`,
   rotate logs at 1 MB.
5. **Background service**: macOS LaunchAgent (RunAtLoad + KeepAlive) so it
   survives reboot and needs no terminal window.
6. **Self-hosted browser on the VM**: a built-in/cloud browser may not route
   through your tunnel. Run your own headless Chromium with
   `--proxy-server=http://127.0.0.1:18081` and a persistent profile dir so
   login cookies survive restarts.

## Setup

### 1. Tailscale private network

- Install official Tailscale on the home Mac, log in, enable
  "Start at login".
- Join the cloud VM to the same tailnet (approve the device from the
  owner's account). Note the Mac's tailnet IP (`100.x.y.z`).

### 2. Home Mac exit proxy

Copy `scripts/home-exit-daemon.sh` and
`scripts/install-home-exit.command` to the Mac, set a strong
username/password (environment or first-run config — never commit real
credentials), then double-click the installer. It:

- installs the daemon to `~/Library/Application Support/HomeExit/`
- writes a LaunchAgent `com.example.home-exit`
- the daemon waits for the Tailscale IP, auto-detects the physical
  interface (Wi-Fi/Ethernet with a LAN IP, skipping TUN), generates a
  sing-box config (mixed inbound on `<tailnet-ip>:18080`, direct outbound
  with `bind_interface`), validates it with `sing-box check`, and execs it.

sing-box binary: use an official release. The daemon searches common
locations (`/opt/homebrew/bin`, `/usr/local/bin`, app bundles).

### 3. Cloud VM forwarder

`scripts/cloud_forwarder.py` listens on `127.0.0.1:18081` and chains
CONNECT through your tunnel to the Mac proxy, injecting proxy auth:

```bash
MAC_TAILNET_IP=100.x.y.z MAC_PROXY_USER=<user> MAC_PROXY_PASS=<pass> \
  python3 scripts/cloud_forwarder.py 18081
```

(If your VM reaches the tailnet directly, point Chromium/curl straight at
`<tailnet-ip>:18080` and skip the forwarder.)

### 4. Verify the exit IP (mandatory)

```bash
curl --proxy http://127.0.0.1:18081 https://api.ipify.org
curl --proxy http://127.0.0.1:18081 https://ipinfo.io/json
```

The IP must be your home broadband IP with your city/ISP — **not** a
datacenter or VPN exit. If it shows your VPN location, `bind_interface`
is missing/wrong. Only then log into accounts.

### 5. Operate

```bash
chromium --headless --proxy-server=http://127.0.0.1:18081 \
  --user-data-dir=$HOME/.agent-browser-profile about:blank
```

First login: screenshot the QR code, owner scans with the platform app.
Cookies persist in the profile dir.

## Safety boundaries

- Proxy binds tailnet IP only + auth; no LAN/WAN exposure.
- Credentials live only on the two machines, never in git/chat/logs.
- Home IP is exposed only to the platforms you operate — same as logging
  in yourself.
- If the Mac sleeps/reboots/offline, operations pause; accounts are not
  harmed. Keep the Mac awake (no auto-sleep) for 24/7 operation.
- Respect each platform's terms; this is about network location of your
  own accounts, not evading bans for abuse.

## Uninstall

```bash
launchctl bootout gui/$(id -u)/com.example.home-exit
rm ~/Library/LaunchAgents/com.example.home-exit.plist
rm -rf "$HOME/Library/Application Support/HomeExit"
```
