import 'dart:typed_data';

/// Collection names used by both storage backends.
abstract final class Collections {
  static const people = 'people';
  static const givers = 'givers';
  static const papers = 'papers';
  static const gifts = 'gifts';
  static const all = [people, givers, papers, gifts];
}

/// A record as stored: its id plus its fields.
typedef Doc = ({String id, Map<String, dynamic> data});

/// Storage backend. Implemented by [LocalRepository] (this phone only) and
/// [FirestoreRepository] (shared household).
abstract class Repository {
  /// Emits the full contents of [collection] now and on every change.
  Stream<List<Doc>> watch(String collection);

  Future<void> put(String collection, String id, Map<String, dynamic> data);

  Future<void> delete(String collection, String id);

  /// Stores a (compressed) JPEG and returns its id.
  Future<String> putPhoto(Uint8List bytes);

  Future<Uint8List?> getPhoto(String id);

  Future<void> deletePhoto(String id);

  /// Short description shown in Settings.
  String get description;

  Future<void> dispose() async {}
}
