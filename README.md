<div align="center">

<a href="https://github.com/oviron/qwen-bar"><img src="https://raw.githubusercontent.com/oviron/oviron/main/brand/banner-qwen-bar.jpg" alt="QwenBar: Qwen Code daemon and its SSH tunnel in the macOS menu bar" width="100%"></a>

**English** · [Русский](README.ru.md)

<p>
  <a href="https://github.com/oviron/qwen-bar/releases/latest"><img src="https://img.shields.io/github/v/release/oviron/qwen-bar?style=flat-square&color=FFB45A&logo=github" alt="Latest release"></a>
  <a href="https://github.com/oviron/qwen-bar/actions/workflows/check.yml"><img src="https://img.shields.io/github/actions/workflow/status/oviron/qwen-bar/check.yml?branch=main&style=flat-square&logo=githubactions&logoColor=white&label=CI" alt="CI status"></a>
  <a href="https://github.com/oviron/qwen-bar/releases/latest"><img src="https://img.shields.io/badge/macOS-14%2B%20·%20Intel%20%26%20Apple%20Silicon-162B3D?style=flat-square&logo=apple&logoColor=white" alt="macOS 14 or later, Intel and Apple Silicon"></a>
  <a href="LICENSE"><img src="https://img.shields.io/github/license/oviron/qwen-bar?style=flat-square&color=2B6CB0" alt="MIT license"></a>
</p>

</div>

# QwenBar

[Qwen Code](https://github.com/QwenLM/qwen-code) can run as a background daemon with a web interface. QwenBar puts that
daemon in the macOS menu bar: start and stop it, open the web interface, update Qwen Code, and keep a reverse SSH tunnel
up so that you can reach the same sessions from your phone.

It is a small native app in Swift without external packages. It is for people who already use Qwen Code from Homebrew and
want its web interface at hand without a terminal window.

**Status:** early release, 0.2. macOS 14 or later, Apple Silicon and Intel. The menu is in English or
Russian, like your Mac.

<p align="center">
  <img src="docs/screenshots/menu.png" width="358" alt="QwenBar menu: Qwen is running, the tunnel is connected to relay.example.com">
  <br><sub>The menu with the daemon and the tunnel running. The host is an example.</sub>
</p>

## Features

- Starts and stops `qwen daemon`, with a bearer token if you set one.
- Keeps a reverse SSH tunnel up and reconnects it 5 seconds after it drops.
- Updates Qwen Code with `brew upgrade qwen-code` and restarts the daemon if it was running.
- Opens the web interface in the browser you choose, already signed in, or copies the link for your phone.
- Starts the Qwen sign-in in the browser without a terminal.
- Shows the state as a dot on the icon: green for running, orange for starting, updating or reconnecting, red for an error.

## Install

1. Install Qwen Code, if you do not have it:

   ```bash
   brew install qwen-code
   ```

2. Download `QwenBar-<version>.zip` from [Releases](https://github.com/oviron/qwen-bar/releases/latest), unpack it and move
   QwenBar to Applications. To check the download, put `SHA256SUMS` next to it and run `shasum -a 256 -c SHA256SUMS`.
3. Open it. QwenBar has no Apple certificate and is not notarized, so macOS refuses the first time: go to **System
   Settings → Privacy & Security**, find QwenBar at the bottom and choose **Open Anyway**.

Or [build it yourself](#development), which avoids the warning.

## Quick start

1. Click the icon in the menu bar and choose **Open Config**. Set `workspace` to the folder that Qwen
   Code should work in; by default it is your home folder.
2. Choose **Start**. The dot turns green.
3. Choose **Open Web UI**.

If Qwen Code is not signed in yet, choose **Sign In to Qwen (/auth)** first.

## The menu

| Item | What it does |
|---|---|
| Qwen: … | Shows whether the daemon answers on its port, and its version. While it does not, shows the last error |
| Tunnel: … | Shows whether the `ssh` process is running, and to which host |
| Start / Stop | Starts the daemon and the tunnel, or stops both. Start replaces a daemon that already runs on this port |
| Update Qwen | Stops the daemon, runs `brew upgrade qwen-code`, and starts the daemon again if it was running |
| Open Web UI | Opens `http://<bindHost>:<port>/` with the token |
| Copy Link for Phone | Copies the content of `remoteUrlFile` |
| Sign In to Qwen (/auth) | Opens the authorization page and copies its address. Waits up to 10 minutes |
| Open Config | Opens `~/.config/qwen-bar/config.json` |
| Open Log | Opens `~/.local/log/qwen-bar.log` |
| Launch at Login | Adds or removes a LaunchAgent |
| Quit | Closes the tunnel and, with `stopOnQuit`, stops the daemon |

## Configuration

On first launch QwenBar creates `~/.config/qwen-bar/config.json`, readable only by you. It reads the file again every time
you open the menu. All fields except `browserApp` are required.

| Field | Default | Meaning |
|---|---|---|
| `workspace` | `~` | Folder for `qwen daemon start --workspace` |
| `bindHost` | `127.0.0.1` | Interface that the daemon listens on |
| `port` | `4170` | TCP port of the daemon |
| `remoteUrlFile` | `~/.qwen/remote-url.txt` | File with your public link, `https://...#token=...`. The token of the daemon is taken from it |
| `browserApp` | not set | Name of a macOS app, such as `"Safari"`. Without it the default browser opens |
| `stopOnQuit` | `true` | Stop the daemon when QwenBar quits. The tunnel closes in any case |
| `tunnel.enabled` | `false` | Keep the reverse SSH tunnel up |
| `tunnel.sshHost` | `user@example.com` | Destination for `ssh`, or a host from `~/.ssh/config` |
| `tunnel.sshPort` | `22` | SSH port |
| `tunnel.remoteBind` | `127.0.0.1:4170` | Address and port on the server |
| `tunnel.localTarget` | `127.0.0.1:4170` | Address and port of the daemon on this Mac |

There is a full example in [config.example.json](config.example.json). Choose **Stop** before you change the
port, not after: QwenBar stops the daemon on the port that is in the config at that moment, and the daemon on the old port
would keep running. Change `tunnel.localTarget` together with the port. After a change of the token or the tunnel, stop and start the daemon.

## Access from your phone

You need a server with SSH and a web server with HTTPS on it. QwenBar only brings the port of the daemon to the server.

1. Choose **Stop** if the daemon is running: it does not take a new token until the next start. Then make a token
   and save the link that you will open on the phone:

   ```bash
   mkdir -p ~/.qwen
   (umask 077; echo "https://qwen.example.com/#token=$(openssl rand -hex 32)" > ~/.qwen/remote-url.txt)
   ```

2. Set up key access to the server and connect once by hand, `ssh user@example.com`, so that its host key is known. QwenBar
   runs `ssh` in batch mode: it cannot ask for a password or a confirmation.
3. Choose **Start** while the tunnel is still off, and check that the daemon asks for the token. The answer must be `401`:

   ```bash
   curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1:4170/capabilities
   ```

   Then fill in `tunnel` in the config, set `enabled` to `true`, and stop and start the daemon.
4. Point your HTTPS site at the port. The daemon accepts only its own address in the `Host` and `Origin` headers, so the
   proxy has to replace them. For Caddy:

   ```caddyfile
   qwen.example.com {
       reverse_proxy 127.0.0.1:4170 {
           header_up Host 127.0.0.1:4170
           header_up Origin http://127.0.0.1:4170
       }
   }
   ```

5. Choose **Copy Link for Phone** and send the link to your phone.

> [!WARNING]
> Never enable the tunnel without a token. On `127.0.0.1` Qwen Code asks for no token unless one is set, and the web
> interface can run commands on your Mac. If `remoteUrlFile` is missing or has no `#token=`, QwenBar starts the daemon
> without one. With the tunnel enabled, QwenBar also connects a daemon that was already running when it opened, and does not
> check whether that daemon asks for a token.

## Limits

- QwenBar looks for `qwen`, `brew` and `node` only in `/opt/homebrew/bin`, `/usr/local/bin`, `/usr/bin` and `/bin`. It does not
  see a copy installed with nvm, and updates work only for Qwen Code from Homebrew.
- "Tunnel: connected" means that `ssh` is running. It does not check the server side.
- "Qwen: running" means that something answers `200` on the configured address. QwenBar does not check that it is Qwen Code.
- Launch at login starts QwenBar, not the daemon. A daemon that is already running is picked up, and the tunnel with it.
- Sign-in uses internal modules of the installed Qwen Code, because there is no command for it. A new version of Qwen Code
  can break this item; `/auth` in the terminal still works.
- The token is a part of the link: it is in the clipboard after you copy the link, and in the history of the browser.

## Update and uninstall

QwenBar does not update itself. Quit it, download the new version and replace the app; the configuration stays. **Update
Qwen** updates Qwen Code, not QwenBar.

To remove it, turn off **Launch at Login**, choose **Quit** and delete the app. Then delete what is left:

```bash
rm -rf ~/.config/qwen-bar ~/.local/log/qwen-bar.log
rm -f ~/Library/LaunchAgents/io.github.oviron.qwen-bar.plist
```

Qwen Code and its `~/.qwen` folder are not touched. To cut off a phone that has the link, put a new token into
`remoteUrlFile`, then stop and start the daemon.

## Troubleshooting

While the daemon is not running, the first line of the menu shows the last error. While it runs, the line says so and hides
errors, for example of copying the link. **Open Log** has the details of a failed start, sign-in and tunnel.

| Message | Meaning | What to do |
|---|---|---|
| `config error` | The config cannot be read | Check the JSON. All fields except `browserApp` must be there |
| `qwen not found` | `qwen` was not found | `brew install qwen-code`; see [Limits](#limits) for the folders |
| `failed to start` | The daemon did not start | The log has the message of `qwen daemon start` |
| `update failed` | `brew upgrade` failed | Run `brew upgrade qwen-code` in a terminal |
| `no remote-url.txt` | `remoteUrlFile` is missing or empty | Create it as in [Access from your phone](#access-from-your-phone) |
| `sign-in not completed` | Sign-in was not completed | Try again, or use `/auth` in `qwen` |
| `Tunnel: reconnecting…` | The tunnel keeps dropping | Look for `ssh stderr` in the log. Usual reasons: an unknown host key, no key access, a busy port on the server |

If the phone shows `Invalid Host header` or `Request denied by CORS policy`, the proxy does not replace `Host` or `Origin`.

## Development

You need Swift 6 (Xcode or its command-line tools).

```bash
git clone https://github.com/oviron/qwen-bar && cd qwen-bar
swift format lint -s -r Sources Tests Package.swift
swift test
./scripts/build-app.sh
```

The app is built for your Mac in `/tmp/qwen-bar-build/QwenBar.app`; `QWEN_BAR_OUTPUT_DIR` changes the folder. The texts of the
menu are in `Localization/`; a test checks that every language is complete. Releases are made by CI with `QWEN_BAR_ARCHS="arm64 x86_64"`, and the packed app is started on both processors before it is published.

[Changelog](CHANGELOG.md) · [Contributing](https://github.com/oviron/.github/blob/main/CONTRIBUTING.md) ·
[Security](https://github.com/oviron/.github/blob/main/SECURITY.md)

## Related projects

- [Drowse](https://github.com/oviron/drowse): puts idle Claude Code sessions to sleep and shares MCP servers between apps.
- [Awake](https://github.com/oviron/Awake): keeps the Mac awake, also with the lid closed, for example while an agent works.

## License

[MIT](LICENSE). QwenBar is an independent project and is not affiliated with the Qwen team. The icon in the menu bar is read
from the Qwen Code installed on your Mac and is not a part of this repository.
