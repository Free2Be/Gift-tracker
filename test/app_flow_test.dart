import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:gift_tracker/data/repository.dart';
import 'package:gift_tracker/main.dart';
import 'package:gift_tracker/models/models.dart';
import 'package:gift_tracker/services/app_services.dart';
import 'package:gift_tracker/services/household_service.dart';
import 'package:gift_tracker/services/link_import.dart';
import 'package:gift_tracker/services/lock_service.dart';
import 'package:gift_tracker/services/share_service.dart';
import 'package:gift_tracker/state/app_state.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Synchronous in-memory backend for widget tests.
class MemoryRepository extends Repository {
  final data = <String, Map<String, Map<String, dynamic>>>{
    for (final c in Collections.all) c: {},
  };
  final _ctrl = StreamController<String>.broadcast(sync: true);

  List<Doc> _snap(String c) =>
      [for (final e in data[c]!.entries) (id: e.key, data: Map.of(e.value))];

  @override
  Stream<List<Doc>> watch(String collection) async* {
    yield _snap(collection);
    yield* _ctrl.stream.where((c) => c == collection).map(_snap);
  }

  @override
  Future<void> put(String collection, String id, Map<String, dynamic> d) async {
    data[collection]![id] = Map.of(d);
    _ctrl.add(collection);
  }

  @override
  Future<void> delete(String collection, String id) async {
    data[collection]!.remove(id);
    _ctrl.add(collection);
  }

  @override
  Future<String> putPhoto(Uint8List bytes) async => 'photo';
  @override
  Future<Uint8List?> getPhoto(String id) async => null;
  @override
  Future<void> deletePhoto(String id) async {}
  @override
  String get description => 'memory';
}

Future<(AppState, MemoryRepository)> pumpApp(WidgetTester tester,
    {Map<String, Object> prefs = const {}, LinkImporter? links}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);

  SharedPreferences.setMockInitialValues(prefs);
  final p = await SharedPreferences.getInstance();
  final repo = MemoryRepository();
  final state = AppState(repo, year: 2026);
  await state.seedDefaults();
  await state.savePerson(Person(id: 'emma', name: 'Emma', budgets: {'2026': 100}));
  await tester.pumpWidget(GiftTrackerApp(
    state: state,
    links: links,
    services: AppServices(
      prefs: p,
      household: await HouseholdService.init(p),
      lock: LockService(p),
      share: ShareService(),
      openLocal: () => throw UnimplementedError(),
    ),
  ));
  await tester.pumpAndSettle();
  return (state, repo);
}

void main() {
  testWidgets('add a gift from Santa and see paper, totals and wrapping list',
      (tester) async {
    final (state, _) = await pumpApp(tester);
    expect(find.text('Christmas 2026'), findsOneWidget);
    expect(find.text('No gifts yet for 2026'), findsOneWidget);

    // Add a gift by hand.
    await tester.tap(find.byTooltip('Add without scanning'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Gift *'), 'Red bike');
    await tester.enterText(find.widgetWithText(TextFormField, 'Price'), '80');

    await tester.tap(find.widgetWithText(FilterChip, 'Emma'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(DropdownButtonFormField<String?>, 'From'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Santa').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(DropdownButtonFormField<GiftStatus>, 'Status'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Received').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('SAVE'));
    await tester.pumpAndSettle();

    final gift = state.gifts.single;
    expect(gift.name, 'Red bike');
    expect(gift.price, 80);
    expect(gift.recipientIds, ['emma']);
    expect(state.giver(gift.giverId)!.name, 'Santa');
    expect(state.wrapFor(gift)!.name, 'Santa paper');

    // Listed under Emma.
    expect(find.text('Red bike'), findsOneWidget);
    expect(find.text(r'1 · $80.00 of $100.00'), findsOneWidget);

    // Detail shows the wrap banner.
    await tester.tap(find.text('Red bike'));
    await tester.pumpAndSettle();
    expect(find.text('WRAP IN'), findsOneWidget);
    expect(find.text('Santa paper'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Wrapping checklist groups it under Santa paper; checking it wraps it.
    await tester.tap(find.text('Wrapping'));
    await tester.pumpAndSettle();
    expect(find.text('To wrap (1)'), findsOneWidget);
    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    expect(state.gifts.single.status, GiftStatus.wrapped);
    expect(find.text('To wrap (0)'), findsOneWidget);

    // Totals.
    await tester.tap(find.text('Totals'));
    await tester.pumpAndSettle();
    expect(find.text(r'$80.00'), findsWidgets);
    expect(find.text(r'1 gifts · $80.00 / $100.00'), findsOneWidget);

    // People tab shows the budget.
    await tester.tap(find.text('People'));
    await tester.pumpAndSettle();
    expect(find.text(r'1 gifts · $80.00 of $100.00'), findsOneWidget);
    expect(find.text('Santa'), findsOneWidget);
  });

  testWidgets('PIN lock blocks the app until the right PIN', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final p = await SharedPreferences.getInstance();
    await LockService(p).setPin('1225');
    await pumpApp(tester, prefs: {'pinHash': p.getString('pinHash')!});

    expect(find.text('Enter PIN'), findsOneWidget);
    for (final d in ['1', '2', '2', '4']) {
      await tester.tap(find.text(d));
    }
    await tester.pumpAndSettle();
    expect(find.text('Enter PIN'), findsOneWidget);
    for (var i = 0; i < 4; i++) {
      await tester.tap(find.byIcon(Icons.backspace_outlined));
    }
    for (final d in ['1', '2', '2', '5']) {
      await tester.tap(find.text(d));
    }
    await tester.pumpAndSettle();
    expect(find.text('Enter PIN'), findsNothing);
    expect(find.text('Christmas 2026'), findsOneWidget);
  });

  testWidgets('every screen opens without layout errors', (tester) async {
    final (state, _) = await pumpApp(tester);
    await state.saveGift(Gift(
        id: 'g', name: 'A very very long gift name that keeps going on',
        year: 2026, recipientId: 'emma', giverId: state.givers.first.id,
        price: 12, status: GiftStatus.underTree, location: 'Closet upstairs',
        trackingNumber: '1Z999AA10123456784', upc: '123'));
    await tester.pumpAndSettle();

    Future<void> openAndBack(Finder f, String expectText) async {
      await tester.tap(f);
      await tester.pumpAndSettle();
      expect(find.text(expectText), findsWidgets);
      await tester.pageBack();
      await tester.pumpAndSettle();
    }

    await openAndBack(find.byTooltip('Settings'), 'Sharing is not set up in this build');
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await openAndBack(find.text('Christmas morning mode'), 'Opened 0/1');
    await tester.pageBack();
    await tester.pumpAndSettle();

    await openAndBack(find.textContaining('A very very long'), 'WRAP IN');

    await tester.tap(find.text('People'));
    await tester.pumpAndSettle();
    await openAndBack(find.text('Emma'), 'Add gift');
    await openAndBack(find.text('Santa'), 'Their wrapping paper');
    await tester.tap(find.text('Add').first);
    await tester.pumpAndSettle();
    expect(find.text('Add person'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Wrapping'));
    await tester.pumpAndSettle();
    await openAndBack(find.text('Santa paper'), 'Edit paper');
    await openAndBack(find.text('Add paper'), 'Tap to take a photo of the paper');

    await tester.tap(find.text('Gifts'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Wish list'));
    await tester.pumpAndSettle();
    expect(find.text('Add an idea'), findsOneWidget);
  });

  testWidgets('compares several kids side by side, skipping non-kids',
      (tester) async {
    final (state, _) = await pumpApp(tester);
    final santa = state.givers.firstWhere((g) => g.name == 'Santa').id;
    final parents = state.givers.firstWhere((g) => g.name == 'Mom & Dad').id;
    await state.savePerson(Person(id: 'jack', name: 'Jack'));
    await state.savePerson(Person(id: 'lily', name: 'Lily'));
    await state.savePerson(Person(id: 'teach', name: 'Teacher', compare: false));
    var n = 0;
    Future<void> add(String kid, String giver, double price) => state.saveGift(Gift(
        id: '${n++}', name: 'g$n', year: 2026, recipientId: kid, giverId: giver,
        price: price, status: GiftStatus.received));
    await add('emma', santa, 40);
    await add('emma', santa, 20);
    await add('emma', parents, 30);
    await add('jack', santa, 25);
    await add('lily', parents, 10);
    await add('teach', parents, 15);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Totals'));
    await tester.pumpAndSettle();
    expect(find.text('Compare kids'), findsOneWidget);
    expect(find.text('Heads up: gift counts differ by 2 between kids.'),
        findsOneWidget);
    final table = find.byType(Table);
    expect(find.descendant(of: table, matching: find.text('Emma')), findsOneWidget);
    expect(find.descendant(of: table, matching: find.text('Jack')), findsOneWidget);
    expect(find.descendant(of: table, matching: find.text('Lily')), findsOneWidget);
    expect(find.descendant(of: table, matching: find.text('Teacher')), findsNothing);
    expect(find.descendant(of: table, matching: find.text('From Santa')), findsOneWidget);
    expect(find.descendant(of: table, matching: find.text(r'$90.00')), findsOneWidget);
    expect(state.stats.forRecipient('emma').countByGiver[santa], 2);
  });

  testWidgets('a link shared from a store app becomes a pre-filled gift, '
      'after unlocking', (tester) async {
    const channel = MethodChannel('gift_tracker/share');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel,
        (call) async => call.method == 'getInitialShare'
            ? {'text': 'Look at this https://www.target.com/p/bike/-/A-1', 'subject': null}
            : null);
    addTearDown(() =>
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));

    final links = LinkImporter(
      client: MockClient((_) async => http.Response(
          '<meta property="og:title" content="Huffy Kids Bike 20 in : Target">'
          '<meta property="product:price:amount" content="129.99">',
          200)),
    );
    SharedPreferences.setMockInitialValues({});
    final p = await SharedPreferences.getInstance();
    await LockService(p).setPin('1225');
    final (state, _) = await pumpApp(tester,
        prefs: {'pinHash': p.getString('pinHash')!}, links: links);

    // Locked: nothing is imported yet.
    expect(find.text('Enter PIN'), findsOneWidget);
    expect(find.text('New gift'), findsNothing);
    for (final d in ['1', '2', '2', '5']) {
      await tester.tap(find.text(d));
    }
    await tester.pumpAndSettle();

    // Unlocked: the edit screen opens with the store's info.
    expect(find.text('New gift'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, 'Huffy Kids Bike 20 in'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, '129.99'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, 'Target'), findsOneWidget);

    await tester.tap(find.text('SAVE'));
    await tester.pumpAndSettle();
    final g = state.gifts.single;
    expect(g.name, 'Huffy Kids Bike 20 in');
    expect(g.price, 129.99);
    expect(g.link, 'https://www.target.com/p/bike/-/A-1');
    expect(g.status, GiftStatus.idea);
  });

  testWidgets('a gift for everyone is shared and split in the totals',
      (tester) async {
    final (state, _) = await pumpApp(tester);
    await state.savePerson(Person(id: 'jack', name: 'Jack'));
    await state.savePerson(Person(id: 'teach', name: 'Teacher', compare: false));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Add without scanning'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Gift *'), 'Trampoline');
    await tester.enterText(find.widgetWithText(TextFormField, 'Price'), '300');
    await tester.tap(find.widgetWithText(ActionChip, 'Everyone'));
    await tester.pumpAndSettle();
    expect(find.text(r'Shared gift – the cost is split evenly: $150.00 each.'),
        findsOneWidget);
    await tester.tap(find.widgetWithText(DropdownButtonFormField<GiftStatus>, 'Status'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ordered').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('SAVE'));
    await tester.pumpAndSettle();

    final g = state.gifts.single;
    expect(g.recipientIds.toSet(), {'emma', 'jack'});
    expect(find.text('Shared: Emma & Jack'), findsWidgets);

    await tester.tap(find.text('Totals'));
    await tester.pumpAndSettle();
    expect(state.stats.forRecipient('emma').spend, 150);
    final table = find.byType(Table);
    expect(find.descendant(of: table, matching: find.text('Shared')), findsOneWidget);
    // Spent and average per gift, for each of the two kids.
    expect(find.descendant(of: table, matching: find.text(r'$150.00')), findsNWidgets(4));
  });
}
