# REMsg

Самостоятельный мессенджер REMsg (Flutter, Android + iOS) в стиле Telegram: чаты, группы, каналы,
галочки подтверждения, аватары, сообщения в реальном времени, медиа, поиск, профиль и настройки.

- Android applicationId / iOS bundle id: `com.karmin.remsg`
- Бэкенд: общий Supabase-проект (только publishable-ключ; секретный ключ в приложение не попадает).
- Отдельно от Remember!: собственные вход/регистрация и настройка профиля при первом запуске.

Сборка:

    flutter pub get
    flutter test
    flutter build apk --release

iOS (unsigned IPA) собирается в GitHub Actions: `.github/workflows/remsg-standalone-ipa.yml`.
