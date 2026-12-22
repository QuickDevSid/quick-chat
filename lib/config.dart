/// Every server address the app uses, in one place.
///
/// Addresses only: passwords, tokens and secret keys never belong in this file,
/// because anybody can read what is inside an app.
library;

/// CityLink ERP. Login, messages, files and staff photos: `<cityLinkUrl>chat-app/...`
///
/// For a test against XAMPP, with the phone on USB (see README.md):
/// `flutter run --dart-define=CITYLINK_URL=http://localhost:8080/cargo-compare-ai/`
const cityLinkUrl = String.fromEnvironment('CITYLINK_URL', defaultValue: 'https://seekhelp.in/cargo-compare-ai/');

/// Socket.IO server for live messages and typing, the same one the web chat uses.
/// Full address: https://codestudiodev.com/socket-io-server/socket.io
const socketUrl = 'https://codestudiodev.com';
const socketPath = '/socket-io-server/socket.io';

/// Namespace and project name on that server.
const socketNamespace = '/chat';
const socketProject = 'cargocompare';
