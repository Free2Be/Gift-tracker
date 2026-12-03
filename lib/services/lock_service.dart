import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// PIN / fingerprint lock so kids can't peek. Settings are per phone.
class LockService {
  LockService(this._prefs);

  final SharedPreferences _prefs;
  final _auth = LocalAuthentication();

  /// True while the lock screen is showing.
  final locked = ValueNotifier<bool>(false);

  static const _pinKey = 'pinHash';
  static const _bioKey = 'useBiometrics';

  bool get enabled => _prefs.getString(_pinKey) != null;
  bool get useBiometrics => _prefs.getBool(_bioKey) ?? false;

  static String _hash(String pin) =>
      sha256.convert(utf8.encode('gift-tracker:$pin')).toString();

  Future<void> setPin(String pin) => _prefs.setString(_pinKey, _hash(pin));

  Future<void> disable() async {
    await _prefs.remove(_pinKey);
    await _prefs.remove(_bioKey);
  }

  bool checkPin(String pin) => _prefs.getString(_pinKey) == _hash(pin);

  Future<void> setUseBiometrics(bool v) => _prefs.setBool(_bioKey, v);

  Future<bool> biometricsAvailable() async {
    try {
      return await _auth.isDeviceSupported() &&
          await _auth.canCheckBiometrics;
    } catch (_) {
      return false;
    }
  }

  Future<bool> authenticateBiometric() async {
    try {
      return await _auth.authenticate(
        localizedReason: 'Unlock Gift Tracker',
        biometricOnly: true,
      );
    } catch (_) {
      return false;
    }
  }
}
