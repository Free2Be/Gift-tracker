import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:uuid/uuid.dart';

import 'repository.dart';

/// Stores everything under `households/{householdId}` in Cloud Firestore so
/// every phone in the household sees the same data. Firestore's offline cache
/// keeps the app working without signal; changes sync when it's back.
///
/// Photos are stored as compressed JPEG bytes in a `photos` subcollection, so
/// no Cloud Storage bucket (and no paid Firebase plan) is needed.
class FirestoreRepository extends Repository {
  FirestoreRepository(this.db, this.householdId, this.householdName);

  final FirebaseFirestore db;
  final String householdId;
  final String householdName;
  final _photoCache = <String, Uint8List>{};

  DocumentReference<Map<String, dynamic>> get _home =>
      db.collection('households').doc(householdId);

  @override
  Stream<List<Doc>> watch(String collection) => _home
      .collection(collection)
      .snapshots()
      .map((s) => [for (final d in s.docs) (id: d.id, data: d.data())]);

  @override
  Future<void> put(String collection, String id, Map<String, dynamic> data) {
    // Don't await the server: with offline persistence the write is applied
    // locally right away and synced in the background.
    _home.collection(collection).doc(id).set(data);
    return Future.value();
  }

  @override
  Future<void> delete(String collection, String id) {
    _home.collection(collection).doc(id).delete();
    return Future.value();
  }

  @override
  Future<String> putPhoto(Uint8List bytes) async {
    final id = const Uuid().v4();
    _photoCache[id] = bytes;
    _home.collection('photos').doc(id).set({'jpg': Blob(bytes)});
    return id;
  }

  @override
  Future<Uint8List?> getPhoto(String id) async {
    final cached = _photoCache[id];
    if (cached != null) return cached;
    final snap = await _home.collection('photos').doc(id).get();
    final blob = snap.data()?['jpg'];
    if (blob is Blob) {
      return _photoCache[id] = blob.bytes;
    }
    return null;
  }

  @override
  Future<void> deletePhoto(String id) async {
    _photoCache.remove(id);
    _home.collection('photos').doc(id).delete();
  }

  @override
  String get description => 'Shared household: $householdName';
}
