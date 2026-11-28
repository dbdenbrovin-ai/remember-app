# Как выпустить новую версию Remember! (Android, автообновление и iOS IPA)

Приложение при запуске (и при появлении интернета, не чаще раза в 6 часов) смотрит
`https://api.github.com/repos/dbdenbrovin-ai/remember-app/releases/latest`.
Если тег релиза новее установленной версии — показывает «Доступно обновление vX»,
качает файл `Remember.apk` из релиза и открывает установщик Android.

## Один раз: секреты для подписи
APK обязан быть подписан тем же ключом, что и установленная версия, иначе Android
не поставит его поверх. Ключ в репозиторий НЕ кладём — только в секреты
(Settings → Secrets and variables → Actions):

| Секрет | Что это |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | файл `keys/remember-release.jks` в base64 (одной строкой) |
| `KEYSTORE_PASSWORD` | `storePassword` из `keys/key.properties` |
| `KEY_ALIAS` | `keyAlias` из `keys/key.properties` |
| `KEY_PASSWORD` | `keyPassword` из `keys/key.properties` |

Быстро через gh: `bash scripts/set_github_secrets.sh` (значения не печатаются).

## Каждый релиз
1. Поднять версию в `app/pubspec.yaml`: `version: 1.4.1+6`
   — первая часть (1.3.0) видна пользователю и сравнивается с тегом,
   — число после `+` (versionCode) **обязано расти** с каждым релизом.
2. (по желанию) описать изменения в `release-notes/v1.4.1.md` — это текст
   «Что нового» в окне обновления. Если файла нет — возьмутся последние коммиты.
3. Закоммитить и поставить тег:
   ```
   git commit -am "Remember! 1.3.0"
   git tag v1.3.0
   git push && git push origin v1.3.0
   ```
4. GitHub Actions → **Android release** соберёт подписанный APK, проверит
   отпечаток сертификата и опубликует релиз `v1.4.1` с файлом `Remember.apk`.
   Workflow **iOS unsigned IPA** соберёт `Remember.ipa` и добавит его в тот же релиз.
   Можно запустить и вручную (Run workflow) — тег возьмётся из pubspec.

Тег должен совпадать с версией в pubspec (`v1.3.0` ↔ `1.3.0`), иначе сборка остановится.

## Важно
- Версии 1.0 и 1.1 не умеют обновляться сами — 1.2 нужно один раз поставить вручную.
  Начиная с 1.2 все следующие версии предлагаются автоматически.
- Версия в «Профиль → О приложении» берётся из сборки (package_info_plus), руками её
  нигде менять не нужно.
- iPhone: автообновления нет (IPA из релиза ставится через Sideloadly/AltStore).
- Если в релизе есть изменения базы — сначала выполните `supabase/migration.sql`
  в Supabase (SQL Editor), потом публикуйте релиз.
