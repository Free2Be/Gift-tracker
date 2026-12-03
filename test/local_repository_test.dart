import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gift_tracker/data/local_repository.dart';
import 'package:gift_tracker/data/repository.dart';

void main() {
  late Directory dir;
  setUp(() async => dir = await Directory.systemTemp.createTemp('gifts'));
  tearDown(() async => dir.delete(recursive: true));

  test('stores, streams and reloads data', () async {
    final repo = await LocalRepository.open(dir);
    expect(repo.isNew, isTrue);

    final seen = <List<Doc>>[];
    final sub = repo.watch(Collections.gifts).listen(seen.add);
    await Future<void>.delayed(Duration.zero);
    await repo.put(Collections.gifts, 'a', {'name': 'Bike'});
    await Future<void>.delayed(Duration.zero);
    expect(seen.first, isEmpty);
    expect(seen.last.single.data['name'], 'Bike');
    await sub.cancel();

    final photo = await repo.putPhoto(Uint8List.fromList([1, 2, 3]));
    await repo.dispose();

    final again = await LocalRepository.open(dir);
    expect(again.isNew, isFalse);
    final docs = await again.watch(Collections.gifts).first;
    expect(docs.single.id, 'a');
    expect(await again.getPhoto(photo), [1, 2, 3]);

    await again.delete(Collections.gifts, 'a');
    await again.deletePhoto(photo);
    expect(await again.watch(Collections.gifts).first, isEmpty);
    expect(await again.getPhoto(photo), isNull);
  });
}
