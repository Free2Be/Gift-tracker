import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:uuid/uuid.dart';

import 'repository.dart';

/// Keeps everything in a JSON file plus a photos folder on this phone.
class LocalRepository extends Repository {
  LocalRepository._(this._dir, this._data);

  final Directory _dir;
  final Map<String, Map<String, Map<String, dynamic>>> _data;
  final _controllers = <String, StreamController<List<Doc>>>{};
  Future<void> _pendingWrite = Future.value();

  File get _file => File('${_dir.path}/gift_tracker.json');
  Directory get _photoDir => Directory('${_dir.path}/photos');

  /// True when no data file existed (first launch).
  bool isNew = false;

  static Future<LocalRepository> open(Directory dir) async {
    await dir.create(recursive: true);
    final file = File('${dir.path}/gift_tracker.json');
    final data = <String, Map<String, Map<String, dynamic>>>{
      for (final c in Collections.all) c: {},
    };
    var isNew = true;
    if (await file.exists()) {
      isNew = false;
      final raw = jsonDecode(await file.readAsString());
      if (raw is Map) {
        for (final c in Collections.all) {
          final coll = raw[c];
          if (coll is Map) {
            data[c] = {
              for (final e in coll.entries)
                '${e.key}': Map<String, dynamic>.from(e.value as Map),
            };
          }
        }
      }
    }
    return LocalRepository._(dir, data)..isNew = isNew;
  }

  List<Doc> _snapshot(String c) => [
        for (final e in _data[c]!.entries)
          (id: e.key, data: Map<String, dynamic>.from(e.value)),
      ];

  @override
  Stream<List<Doc>> watch(String collection) {
    final controller = _controllers.putIfAbsent(
        collection, () => StreamController<List<Doc>>.broadcast());
    // Emit the current state to each new listener, then follow changes.
    late StreamController<List<Doc>> out;
    StreamSubscription<List<Doc>>? sub;
    out = StreamController<List<Doc>>(
      onListen: () {
        out.add(_snapshot(collection));
        sub = controller.stream.listen(out.add);
      },
      onCancel: () => sub?.cancel(),
    );
    return out.stream;
  }

  void _changed(String c) => _controllers[c]?.add(_snapshot(c));

  Future<void> _save() {
    // Serialise writes so the file is never written by two calls at once.
    _pendingWrite = _pendingWrite.then((_) async {
      final tmp = File('${_file.path}.tmp');
      await tmp.writeAsString(jsonEncode(_data));
      await tmp.rename(_file.path);
    });
    return _pendingWrite;
  }

  @override
  Future<void> put(String collection, String id, Map<String, dynamic> data) {
    _data[collection]![id] = jsonDecode(jsonEncode(data)) as Map<String, dynamic>;
    _changed(collection);
    return _save();
  }

  @override
  Future<void> delete(String collection, String id) {
    _data[collection]!.remove(id);
    _changed(collection);
    return _save();
  }

  @override
  Future<String> putPhoto(Uint8List bytes) async {
    await _photoDir.create(recursive: true);
    final id = const Uuid().v4();
    await File('${_photoDir.path}/$id.jpg').writeAsBytes(bytes);
    return id;
  }

  @override
  Future<Uint8List?> getPhoto(String id) async {
    final f = File('${_photoDir.path}/$id.jpg');
    return await f.exists() ? f.readAsBytes() : null;
  }

  @override
  Future<void> deletePhoto(String id) async {
    final f = File('${_photoDir.path}/$id.jpg');
    if (await f.exists()) await f.delete();
  }

  /// Everything as JSON (used to copy local data into a shared household).
  Map<String, Map<String, Map<String, dynamic>>> get allData => _data;

  @override
  String get description => 'Saved on this phone only';

  @override
  Future<void> dispose() async {
    await _pendingWrite;
    for (final c in _controllers.values) {
      await c.close();
    }
  }
}
