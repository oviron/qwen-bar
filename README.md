# QwenBar

Native macOS menu bar app (`NSStatusItem`) to start/stop the local `qwen-code` Web UI daemon, upgrade `qwen-code` via Homebrew, manage a reverse SSH tunnel, and trigger `/auth` OAuth device-code login.

## Features

- Start / stop `qwen daemon` with token authentication (`QWEN_SERVER_TOKEN` extracted from `#token=` in `remoteUrlFile`).
- Managed reverse SSH tunnel (`ssh -N -R ...`) with automatic reconnect while enabled.
- One-click `brew upgrade qwen-code` with automatic daemon restart if running.
- Open local Web UI in your configured browser, copy remote URL to clipboard, or start `/auth` device-code sign-in.
- Launch at login toggle via `~/Library/LaunchAgents/io.github.oviron.qwen-bar.plist`.

## Configuration

On first launch QwenBar creates `~/.config/qwen-bar/config.json` (`0600`). See `config.example.json` for all fields:

- `workspace`: workspace path passed to `qwen daemon start --workspace`
- `bindHost`, `port`: bind interface and TCP port
- `remoteUrlFile`: path to a file containing `https://...#token=...`
- `browserApp`: optional macOS app name (e.g. `"Safari"` or `null` for default browser)
- `stopOnQuit`: stop daemon and tunnel when quitting QwenBar
- `tunnel`: reverse SSH tunnel settings (`enabled`, `sshHost`, `sshPort`, `remoteBind`, `localTarget`)

## Build & Test

```sh
swift test
./scripts/build-app.sh
```

The app bundle is built outside the repository (by default `/tmp/qwen-bar-build/QwenBar.app`).
