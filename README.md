# Quick Chat

Android chat app for CityLink staff, built with Flutter. Staff log in with their ERP email and
password and share the same conversations as the web chat (`/chats` in the ERP).

## Server addresses

All addresses are in one file: [lib/config.dart](lib/config.dart).

| What | Address |
|---|---|
| CityLink ERP | https://seekhelp.in/cargo-compare-ai/ |
| App API | https://seekhelp.in/cargo-compare-ai/chat-app/ |
| Socket.IO server | https://codestudiodev.com/socket-io-server/socket.io |
| Socket.IO namespace / project | `/chat` / `cargocompare` |

This repository is public. Keep passwords, tokens, the socket secret, `google-services.json` and
signing keys out of it; `.gitignore` already excludes the usual files.

## Features

- One-to-one chats and a personal "message yourself" chat
- Photos, videos, documents, audio and voice messages (up to 25 MB, 10 files at once)
- Replies (swipe), reactions (double-tap for ❤️), edit, delete for everyone, search
- Sent, delivered and read ticks with times, online state, last seen, "typing..."
- Push notifications, light and dark theme, fingerprint / face / PIN app lock
- Failed messages stay in the chat and can be sent again

## Run

Needs Flutter 3.50 or newer and the Android SDK.

```sh
flutter pub get
flutter test
flutter run
```

Against a local XAMPP server, with the phone connected by USB:

```sh
adb reverse tcp:8080 tcp:80
flutter run --dart-define=CITYLINK_URL=http://localhost:8080/cargo-compare-ai/
```

Plain `http` works in debug builds only.

## Push notifications

Without this step the app works, but only shows notifications while it is still running in the background.

1. Open the CityLink project in the [Firebase console](https://console.firebase.google.com/).
2. Add an Android app with the package name `com.quickensol.quickchat`.
3. Download `google-services.json` and save it as `android/app/google-services.json`.
4. Build the app again.

The ERP sends the notifications (`application/libraries/Chat_push.php`).

## Release build

Create a signing key once and keep it safe; every update must be signed with the same key.

```sh
keytool -genkey -v -keystore android/quick-chat.jks -keyalg RSA -keysize 2048 -validity 10000 -alias quickchat
```

Then create `android/key.properties`:

```properties
storeFile=quick-chat.jks
storePassword=...
keyAlias=quickchat
keyPassword=...
```

```sh
flutter build apk --release
```

Without `key.properties` the release build is signed with a debug key, which is for testing only.

## Server side

The API is part of the CityLink ERP (CodeIgniter 3):

| File in the ERP | Purpose |
|---|---|
| `controllers/api/chat_app/Chat_app_login_controller.php` | Login and logout |
| `controllers/api/chat_app/Chat_app_controller.php` | Contacts, messages, files, tokens |
| `models/api/Chat_app_model.php` | Login check, app tokens, push tokens |
| `database/033_chat_app_tokens.sql`, `034_chat_app_push.sql` | Tables |

After login every request carries the header `X-Chat-Token`. Staff need the "chats" privilege in the ERP.

## Code

| Folder | Contents |
|---|---|
| `lib/config.dart` | Server addresses |
| `lib/core/` | API, socket, shared state, one controller per chat, push, files |
| `lib/screens/` | Login, home, chat, contact info, search, media |
| `lib/widgets/` | Message bubble, composer, attachments, app lock |
