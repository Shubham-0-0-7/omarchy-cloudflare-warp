# Cloudflare WARP for Omarchy

One-click Cloudflare WARP from the Omarchy bar. It works on **aarch64 (Apple Silicon / Asahi)** and x86_64.

It is not a wrapper around a separate VPN layer. The widget drives the official Cloudflare client (`warp-svc` / `warp-cli`) directly.

## Install

```bash
omarchy plugin add https://github.com/Shubham-0-0-7/omarchy-cloudflare-warp --enable
```

Then click the cloud icon in the bar. If WARP is not set up yet, a terminal opens and runs `setup`, which:

1. Builds `cloudflare-warp-bin` from the AUR. On aarch64, the AUR package lists only x86_64, so setup switches the source to Cloudflare's official arm64 `.deb`. It pins the SHA256 published in Cloudflare's own package index (`pkg.cloudflareclient.com/dists/<codename>/main/binary-arm64/Packages`).
2. Runs `sudo systemctl enable --now warp-svc`.
3. Runs `warp-cli registration new` if this device is not registered yet. You are shown Cloudflare's Terms of Service and asked to accept them.
4. Connects.

## Usage

| Action | Result |
|---|---|
| Left click | Connect / disconnect |
| Right click | Install, update, or repair the WARP client (re-runs `setup`) |

| Icon | State |
|---|---|
| Solid cloud | Connected |
| Dimmed outline cloud | Disconnected |
| Cloud with arrows | Connecting / disconnecting |
| Crossed-out cloud | Not installed, service stopped, or not registered |
| Cloud with `!` | `warp-cli` not responding |

IPC:

```bash
omarchy-shell io.github.shubham-0-0-7.cloudflare-warp toggle
omarchy-shell io.github.shubham-0-0-7.cloudflare-warp refresh
omarchy-shell io.github.shubham-0-0-7.cloudflare-warp setup
```

Setting (in `~/.config/omarchy/shell.json`): `refreshIntervalSec`, default `5`.

## Updating WARP on aarch64

`yay` / `paru` refuse to update `cloudflare-warp-bin` on aarch64 because the AUR package lists x86_64 only. Right-click the bar icon instead. Setup rebuilds only when the AUR has a newer version. To force a rebuild:

```bash
~/.config/omarchy/plugins/io.github.shubham-0-0-7.cloudflare-warp/setup --force
```

## Files

- `BarWidget.qml`: the bar widget
- `warp`: status / connect / disconnect / toggle helper; prints one-line JSON
- `setup`: installer / updater
- `i18n/en.json`: strings
