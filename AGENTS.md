# qwen-bar

Нативное macOS menu-bar приложение для управления `qwen daemon`, обновления `qwen-code` через Homebrew и обратным SSH-туннелем.

## Правила

- Сборки `.app` не класть внутрь `~/Developer/`: `scripts/build-app.sh` по умолчанию собирает в `/tmp/qwen-bar-build/QwenBar.app` (или `$QWEN_BAR_OUTPUT_DIR`).
- Личные домены, IP, пути и токены не попадают в репозиторий: локальный конфиг живёт в `~/.config/qwen-bar/config.json` (`0600`).

## Проверки

```sh
swift format lint -s -r Sources Tests Package.swift
swift test
bash scripts/build-app.sh
```
