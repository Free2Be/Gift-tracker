import 'package:firebase_core/firebase_core.dart';

/// Firebase settings are passed in at build time so they never live in the
/// (public) repository:
///
///   flutter build apk --dart-define-from-file=firebase_config.json
///
/// where firebase_config.json holds FIREBASE_API_KEY, FIREBASE_APP_ID,
/// FIREBASE_SENDER_ID and FIREBASE_PROJECT_ID. Without them the app still works
/// but keeps data on the phone only (no sharing).
const _apiKey = String.fromEnvironment('FIREBASE_API_KEY');
const _appId = String.fromEnvironment('FIREBASE_APP_ID');
const _senderId = String.fromEnvironment('FIREBASE_SENDER_ID');
const _projectId = String.fromEnvironment('FIREBASE_PROJECT_ID');

FirebaseOptions? get firebaseOptions {
  if ([_apiKey, _appId, _senderId, _projectId].any((v) => v.isEmpty)) {
    return null;
  }
  return const FirebaseOptions(
    apiKey: _apiKey,
    appId: _appId,
    messagingSenderId: _senderId,
    projectId: _projectId,
  );
}
