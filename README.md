# ВДорогу

Офлайн-приложение для Android. Создавайте поездки, распределяйте вещи между участниками, ведите бюджет, планируйте дни и сохраняйте фотографии и впечатления. Для демонстрации нажмите «Загрузить демо-поездку» на пустом главном экране.

## Проверка проекта

Проект разработан на Flutter 3.41.9 и Dart 3.11.5. Из корня проекта выполните:

```powershell
flutter pub get
flutter analyze
flutter test
```

Тесты охватывают правила сборов, доли и переводы с округлением до копейки, форматирование сводок, связи и откат транзакций в SQLite, а также переходы между экранами демо-поездки.

В `lib/domain` находится бизнес-логика. `lib/core` содержит настройки SQLite и темы. `lib/data` загружает данные и работает с файлами. `lib/presentation` содержит экраны и состояние приложения. Фото копируются во внутреннее хранилище. Системное меню Android получает только текст сводки, выбранной пользователем.

## Подписанная сборка Android

1. Установите Android SDK с платформой API 36, Build-Tools 36 и NDK `28.2.13676358`, а также JDK 17. Ознакомьтесь с условиями в `flutter doctor --android-licenses`. После принятия проверьте окружение командой `flutter doctor`.
2. Если у приложения ещё нет ключа, создайте свой. В PowerShell укажите каталог, доступный только вам:

   ```powershell
   keytool -genkeypair -v -keystore C:/path/to/vdorogu-release.p12 -storetype PKCS12 -keyalg RSA -keysize 2048 -validity 10000 -alias vdorogu
   ```

3. Скопируйте `android/key.properties.example` в `android/key.properties`, укажите путь и данные своего ключа. Храните резервную копию ключа отдельно от проекта. Gradle использует эту конфигурацию для release-сборок.
4. Создайте нужный артефакт и проверьте его подпись:

   ```powershell
   flutter build appbundle --release
   jarsigner -verify build/app/outputs/bundle/release/app-release.aab

   flutter build apk --release
   apksigner verify --verbose build/app/outputs/flutter-apk/app-release.apk
   ```

   `apksigner` входит в Android SDK Build-Tools. Для проверки разрешений APK выполните `apkanalyzer manifest permissions build/app/outputs/flutter-apk/app-release.apk`: `android.permission.INTERNET` должен отсутствовать.

5. Установите APK на Android и откройте демо-поездку в авиарежиме. Проверьте выбор фото из галереи, повторное открытие фото после перезапуска и открытие системного меню «Поделиться» для списка вещей и бюджета.
6. Перед первой публикацией проверьте идентификатор `ru.vdorogu.vdorogu` в `android/app/build.gradle.kts`. Перед обновлением уже опубликованного приложения сохраните его идентификатор и ключ подписи и увеличьте номер сборки после `+` в `pubspec.yaml`. Загрузите подписанный APK или AAB через RuStore Консоль. Для AAB следуйте инструкции RuStore по настройке подписи и сертификата загрузки.

[Сборка Android в документации Flutter](https://docs.flutter.dev/deployment/android) · [Загрузка AAB в RuStore](https://www.rustore.ru/help/developers/publishing-and-verifying-apps/app-publication/upload-aab)
