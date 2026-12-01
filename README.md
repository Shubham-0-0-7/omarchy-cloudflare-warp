# Cloudflare WARP for Omarchy

![Cloudflare WARP panel](preview.png)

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
| Left click | Open the panel |
| Right click | Quick connect / disconnect |

The panel scrolls when its content is taller than the screen allows. It shows:

- **Header**: status, Cloudflare data center, latency, and an on/off switch
- **Details**: account (free, WARP+, or Zero Trust team), mode, network health, tunnel protocol, traffic
- **Mode**: WARP, WARP + DoH, DNS only (DoH), Tunnel only, Local proxy
- **Virtual networks** and **Local network access**: Zero Trust accounts only
- **Split tunnel**: the routes and hosts that skip WARP (or the only ones that use it, in include mode)
- **Join / change Zero Trust team** and **Update or repair WARP**

When WARP is not installed, not running, or not registered, the panel shows a single **Set up WARP** button instead.

| Icon | State |
|---|---|
| Solid cloud | Connected |
| Dimmed outline cloud | Disconnected |
| Cloud with arrows | Connecting / disconnecting |
| Crossed-out cloud | Not installed, service stopped, or not registered |
| Cloud with `!` | `warp-cli` not responding |

Keyboard (panel open): `t` or Space toggles the connection, arrow keys scroll, Esc closes.

IPC:

```bash
omarchy-shell io.github.shubham-0-0-7.cloudflare-warp toggle
omarchy-shell io.github.shubham-0-0-7.cloudflare-warp refresh
omarchy-shell io.github.shubham-0-0-7.cloudflare-warp setup
omarchy-shell io.github.shubham-0-0-7.cloudflare-warp open
```

Setting (in `~/.config/omarchy/shell.json`): `refreshIntervalSec`, default `5`.

## Updating WARP on aarch64

`yay` / `paru` refuse to update `cloudflare-warp-bin` on aarch64 because the AUR package lists x86_64 only. Right-click the bar icon instead. Setup rebuilds only when the AUR has a newer version. To force a rebuild:

```bash
~/.config/omarchy/plugins/io.github.shubham-0-0-7.cloudflare-warp/setup --force
```

## Uninstall

Remove the plugin:

```bash
omarchy plugin remove io.github.shubham-0-0-7.cloudflare-warp
```

Optionally remove the WARP client too:

```bash
warp-cli disconnect
warp-cli registration delete
sudo systemctl disable --now warp-svc
sudo pacman -Rns cloudflare-warp-bin
rm -rf ~/.cache/omarchy-cloudflare-warp
```

## Dependencies and permissions

- The Cloudflare WARP client (`cloudflare-warp-bin`, proprietary, Cloudflare's license), installed by `setup` from the AUR. On aarch64 the source is Cloudflare's official arm64 `.deb` from `pkg.cloudflareclient.com`.
- `setup` uses `sudo` to install the package and enable `warp-svc`, and installs `base-devel`, `git`, `curl` and `jq` if they are missing.
- Registering WARP requires accepting Cloudflare's Terms of Service; `warp-cli` asks you in the terminal.
- The plugin never edits your configuration. The widget only calls `warp-cli`.

## License

MIT for this plugin. The WARP client itself is Cloudflare's software under its own terms.

## Files

- `WarpPanel.qml`: the bar icon and panel
- `warp`: helper around `warp-cli` (`status`, `info`, `connect`, `disconnect`, `toggle`, `mode`, `vnet`, `local-network`); prints one-line JSON
- `setup`: installer / updater
- `team`: join or switch a Zero Trust team (replaces the device registration after asking)
- `i18n/en.json`: strings
