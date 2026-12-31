# Changelog

All notable changes to QwenBar are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project follows
[Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.1.0] - 2026-12-31

First release. The app is universal (Apple Silicon and Intel) and needs macOS 14 or later. It has no Apple certificate:
after the first refusal, allow it in System Settings → Privacy & Security → Open Anyway.

### Added

- Start and stop `qwen daemon` from the menu bar, with the bearer token from `remoteUrlFile`.
- Reverse SSH tunnel that reconnects while it is enabled.
- `brew upgrade qwen-code` with a restart of the daemon if it was running.
- Open the web interface in a chosen browser, copy the link for a phone, sign in to Qwen without a terminal.
- Launch at login.
- The Qwen icon from the installed Qwen Code, with a dot for the state.

[Unreleased]: https://github.com/oviron/qwen-bar/compare/v0.1.0...HEAD
[0.1.0]: https://github.com/oviron/qwen-bar/releases/tag/v0.1.0
