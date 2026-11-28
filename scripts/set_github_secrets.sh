#!/usr/bin/env bash
# Записывает ключ подписи Android в секреты GitHub-репозитория (для android-release.yml).
# Значения НЕ печатаются. Нужен gh, авторизованный с правом admin на репозиторий.
#   bash scripts/set_github_secrets.sh [owner/repo] [path/to/key.properties]
set -euo pipefail
REPO="${1:-dbdenbrovin-ai/remember-app}"
PROPS="${2:-$(dirname "$0")/../keys/key.properties}"
get() { grep -E "^$1=" "$PROPS" | head -1 | cut -d= -f2-; }
KS="$(get storeFile)"
[ -f "$KS" ] || KS="$(dirname "$PROPS")/$(basename "$KS")"
[ -f "$KS" ] || { echo "keystore не найден"; exit 1; }
base64 -w0 "$KS" | gh secret set ANDROID_KEYSTORE_BASE64 --repo "$REPO"
get storePassword | tr -d '\n' | gh secret set KEYSTORE_PASSWORD --repo "$REPO"
get keyAlias      | tr -d '\n' | gh secret set KEY_ALIAS --repo "$REPO"
get keyPassword   | tr -d '\n' | gh secret set KEY_PASSWORD --repo "$REPO"
echo "Секреты записаны в $REPO:"
gh secret list --repo "$REPO"
