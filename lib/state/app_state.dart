import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../data/repository.dart';
import '../models/models.dart';
import 'stats.dart';

/// Holds everything the screens show and forwards changes to the repository.
class AppState extends ChangeNotifier {
  AppState(Repository repo, {int? year})
      : _year = year ?? christmasYearFor(DateTime.now()) {
    _attach(repo);
  }

  static const _uuid = Uuid();
  static String newId() => _uuid.v4();

  late Repository _repo;
  Repository get repo => _repo;
  final _subs = <StreamSubscription<dynamic>>[];
  final _loaded = <String>{};

  int _year;
  int get year => _year;

  List<Person> people = [];
  List<Giver> givers = [];
  List<Paper> papers = [];
  List<Gift> allGifts = [];

  bool get loaded => _loaded.length == Collections.all.length;

  void _attach(Repository repo) {
    _repo = repo;
    _loaded.clear();
    void listen<T>(String c, T Function(String, Map<String, dynamic>) parse,
        void Function(List<T>) assign) {
      _subs.add(repo.watch(c).listen((docs) {
        assign([for (final d in docs) parse(d.id, d.data)]);
        _loaded.add(c);
        notifyListeners();
      }));
    }

    listen(Collections.people, Person.fromMap,
        (v) => people = v..sort((a, b) => _cmp(a.name, b.name)));
    listen(Collections.givers, Giver.fromMap,
        (v) => givers = v..sort((a, b) => _cmp(a.name, b.name)));
    listen(Collections.papers, Paper.fromMap,
        (v) => papers = v..sort((a, b) => _cmp(a.name, b.name)));
    listen(Collections.gifts, Gift.fromMap,
        (v) => allGifts = v..sort((a, b) => b.updatedAt.compareTo(a.updatedAt)));
  }

  static int _cmp(String a, String b) => a.toLowerCase().compareTo(b.toLowerCase());

  Future<void> setRepository(Repository repo) async {
    for (final s in _subs) {
      await s.cancel();
    }
    _subs.clear();
    final old = _repo;
    people = [];
    givers = [];
    papers = [];
    allGifts = [];
    _attach(repo);
    notifyListeners();
    await old.dispose();
  }

  void setYear(int year) {
    _year = year;
    notifyListeners();
  }

  /// Years that have at least one gift, plus the current one, newest first.
  List<int> get years =>
      ({_year, christmasYearFor(DateTime.now()), ...allGifts.map((g) => g.year)}.toList()
        ..sort((a, b) => b.compareTo(a)));

  // ---- Lookups ----------------------------------------------------------

  List<Gift> get gifts => allGifts.where((g) => g.year == _year).toList();

  Person? person(String? id) => _find(people, id, (p) => p.id);
  Giver? giver(String? id) => _find(givers, id, (g) => g.id);
  Paper? paper(String? id) => _find(papers, id, (w) => w.id);

  static T? _find<T>(List<T> list, String? id, String Function(T) key) {
    if (id == null) return null;
    for (final x in list) {
      if (key(x) == id) return x;
    }
    return null;
  }

  /// The paper this gift should go in: its own override, else its giver's.
  Paper? wrapFor(Gift g) => paper(g.paperId) ?? paper(giver(g.giverId)?.paperId);

  /// The (still existing) people a gift is for, in list order.
  List<Person> recipientsOf(Gift g) =>
      [for (final p in people) if (g.isFor(p.id)) p];

  /// "Emma", "Emma & Jack", "Emma, Jack & Lily", or "All the kids".
  String recipientLabel(Gift g, {String none = 'Not assigned yet'}) {
    final rs = recipientsOf(g);
    if (rs.isEmpty) return none;
    final kids = people.where((p) => p.compare).toList();
    if (rs.length >= 3 && kids.length == rs.length && kids.every(rs.contains)) {
      return 'All the kids';
    }
    return joinNames(rs.map((p) => p.name).toList());
  }

  static String joinNames(List<String> names) => names.length <= 1
      ? names.join()
      : '${names.sublist(0, names.length - 1).join(', ')} & ${names.last}';

  List<Gift> giftsWithUpc(String upc) =>
      gifts.where((g) => g.upc != null && g.upc == upc).toList();

  YearStats get stats => YearStats(gifts);

  /// Every gift from any year for one person (for "what did we get him in 2025").
  List<Gift> historyFor(String personId) =>
      allGifts.where((g) => g.isFor(personId)).toList()
        ..sort((a, b) => b.year.compareTo(a.year));

  // ---- Changes ----------------------------------------------------------

  Future<void> savePerson(Person p) =>
      _repo.put(Collections.people, p.id, p.toMap());
  Future<void> deletePerson(Person p) => _repo.delete(Collections.people, p.id);

  Future<void> saveGiver(Giver g) =>
      _repo.put(Collections.givers, g.id, g.toMap());
  Future<void> deleteGiver(Giver g) => _repo.delete(Collections.givers, g.id);

  Future<void> savePaper(Paper w) => _repo.put(Collections.papers, w.id, w.toMap());
  Future<void> deletePaper(Paper w) async {
    if (w.photoId != null) await _repo.deletePhoto(w.photoId!);
    await _repo.delete(Collections.papers, w.id);
  }

  Future<void> saveGift(Gift g) {
    g.updatedAt = DateTime.now();
    return _repo.put(Collections.gifts, g.id, g.toMap());
  }

  Future<void> deleteGift(Gift g) async {
    for (final id in g.photoIds) {
      await _repo.deletePhoto(id);
    }
    await _repo.delete(Collections.gifts, g.id);
  }

  Future<void> setStatus(Gift g, GiftStatus s) {
    final copy = g.copy()..status = s;
    return saveGift(copy);
  }

  Future<String> addPhoto(Uint8List bytes) => _repo.putPhoto(bytes);
  Future<Uint8List?> photo(String id) => _repo.getPhoto(id);
  Future<void> deletePhoto(String id) => _repo.deletePhoto(id);

  /// Starter data for a brand-new tracker: Santa and Parents, each with
  /// their own paper.
  Future<void> seedDefaults() async {
    final santaPaper = Paper(
        id: newId(),
        name: 'Santa paper',
        color: 0xFFC62828,
        tag: 'Printed "From Santa" tag – no handwriting',
        ribbon: 'None');
    final familyPaper =
        Paper(id: newId(), name: 'Family paper', color: 0xFF2E7D32, ribbon: 'Gold bow');
    await savePaper(santaPaper);
    await savePaper(familyPaper);
    await saveGiver(Giver(
        id: newId(), name: 'Santa', color: 0xFFC62828, paperId: santaPaper.id));
    await saveGiver(Giver(
        id: newId(), name: 'Mom & Dad', color: 0xFF2E7D32, paperId: familyPaper.id));
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _repo.dispose();
    super.dispose();
  }
}
