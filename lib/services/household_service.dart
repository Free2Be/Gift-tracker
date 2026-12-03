import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/firestore_repository.dart';
import '../data/local_repository.dart';
import '../data/repository.dart';
import 'firebase_config.dart';

/// Creates and joins shared households.
///
/// Layout in Firestore:
///   households/{id}           {name, code, members: [uid...], createdAt}
///   households/{id}/people|givers|papers|gifts|photos/{docId}
///   joinCodes/{CODE}          {householdId, name}
class HouseholdService {
  HouseholdService._(this._prefs, this.available);

  final SharedPreferences _prefs;

  /// False when the app was built without Firebase settings.
  final bool available;

  static const _idKey = 'householdId';
  static const _nameKey = 'householdName';
  static const _codeKey = 'householdCode';

  static Future<HouseholdService> init(SharedPreferences prefs) async {
    final options = firebaseOptions;
    if (options == null) return HouseholdService._(prefs, false);
    try {
      await Firebase.initializeApp(options: options);
      FirebaseFirestore.instance.settings = const Settings(
        persistenceEnabled: true,
        cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
      );
      return HouseholdService._(prefs, true);
    } catch (_) {
      return HouseholdService._(prefs, false);
    }
  }

  String? get householdId => _prefs.getString(_idKey);
  String? get householdName => _prefs.getString(_nameKey);
  String? get joinCode => _prefs.getString(_codeKey);
  bool get inHousehold => available && householdId != null;

  FirestoreRepository? repository() {
    final id = householdId;
    if (!available || id == null) return null;
    return FirestoreRepository(
        FirebaseFirestore.instance, id, householdName ?? 'Household');
  }

  Future<String> _uid() async {
    final auth = FirebaseAuth.instance;
    final user = auth.currentUser ?? (await auth.signInAnonymously()).user;
    return user!.uid;
  }

  static String _newCode() {
    // No 0/O or 1/I/L, so codes are easy to read out loud.
    const chars = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
    final r = Random.secure();
    return List.generate(6, (_) => chars[r.nextInt(chars.length)]).join();
  }

  /// Creates a household. If [copyFrom] is given, everything saved on this
  /// phone so far (including photos) is copied into it.
  Future<FirestoreRepository> create(String name,
      {LocalRepository? copyFrom}) async {
    final uid = await _uid();
    final db = FirebaseFirestore.instance;
    final home = db.collection('households').doc();
    String code;
    do {
      code = _newCode();
    } while ((await db.collection('joinCodes').doc(code).get()).exists);

    await home.set({
      'name': name,
      'code': code,
      'members': [uid],
      'createdAt': FieldValue.serverTimestamp(),
    });
    await db
        .collection('joinCodes')
        .doc(code)
        .set({'householdId': home.id, 'name': name});

    await _remember(home.id, name, code);
    final repo = FirestoreRepository(db, home.id, name);
    if (copyFrom != null) await _copy(copyFrom, repo);
    return repo;
  }

  /// Joins the household with [code]. Throws [HouseholdException] if the code
  /// is unknown.
  Future<FirestoreRepository> join(String code) async {
    code = code.trim().toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    final uid = await _uid();
    final db = FirebaseFirestore.instance;
    final snap = await db.collection('joinCodes').doc(code).get();
    final data = snap.data();
    if (data == null) {
      throw HouseholdException('No household found for code "$code".');
    }
    final id = data['householdId'] as String;
    final name = (data['name'] as String?) ?? 'Household';
    await db.collection('households').doc(id).update({
      'members': FieldValue.arrayUnion([uid]),
    });
    await _remember(id, name, code);
    return FirestoreRepository(db, id, name);
  }

  /// Stops using the shared household on this phone. Data stays in the cloud
  /// for the other members.
  Future<void> leave() async {
    await _prefs.remove(_idKey);
    await _prefs.remove(_nameKey);
    await _prefs.remove(_codeKey);
  }

  Future<void> _remember(String id, String name, String code) async {
    await _prefs.setString(_idKey, id);
    await _prefs.setString(_nameKey, name);
    await _prefs.setString(_codeKey, code);
  }

  Future<void> _copy(LocalRepository from, Repository to) async {
    for (final entry in from.allData.entries) {
      for (final doc in entry.value.entries) {
        final data = Map<String, dynamic>.from(doc.value);
        // Photos get new ids in the cloud; remap them.
        if (entry.key == Collections.gifts && data['photoIds'] is List) {
          final ids = <String>[];
          for (final pid in (data['photoIds'] as List).whereType<String>()) {
            final bytes = await from.getPhoto(pid);
            if (bytes != null) ids.add(await to.putPhoto(bytes));
          }
          data['photoIds'] = ids;
        }
        if (entry.key == Collections.papers && data['photoId'] is String) {
          final bytes = await from.getPhoto(data['photoId'] as String);
          data['photoId'] = bytes == null ? null : await to.putPhoto(bytes);
        }
        await to.put(entry.key, doc.key, data);
      }
    }
  }
}

class HouseholdException implements Exception {
  HouseholdException(this.message);
  final String message;
  @override
  String toString() => message;
}
