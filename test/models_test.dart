import 'package:flutter_test/flutter_test.dart';
import 'package:gift_tracker/models/models.dart';
import 'package:gift_tracker/services/tracking.dart';
import 'package:gift_tracker/services/upc_lookup.dart';
import 'package:gift_tracker/state/stats.dart';

void main() {
  test('gift survives a round trip through a map', () {
    final g = Gift(
      id: 'g1',
      name: 'Lego set',
      year: 2026,
      recipientId: 'p1',
      giverId: 'santa',
      price: 49.99,
      status: GiftStatus.wrapped,
      photoIds: ['a', 'b'],
      stocking: true,
      returnBy: DateTime(2027, 1, 15),
      paperId: 'w1',
    );
    final back = Gift.fromMap('g1', g.toMap());
    expect(back.name, 'Lego set');
    expect(back.price, 49.99);
    expect(back.status, GiftStatus.wrapped);
    expect(back.photoIds, ['a', 'b']);
    expect(back.stocking, isTrue);
    expect(back.returnBy, DateTime(2027, 1, 15));
    expect(back.paperId, 'w1');
  });

  test('bad or missing fields fall back to defaults', () {
    final g = Gift.fromMap('x', {'status': 'nonsense', 'price': 'abc'});
    expect(g.status, GiftStatus.idea);
    expect(g.price, isNull);
    expect(g.name, 'Unnamed gift');
  });

  test('person budgets are per year', () {
    final p = Person(id: 'p', name: 'Emma', budgets: {'2026': 200});
    final back = Person.fromMap('p', p.toMap());
    expect(back.budgetFor(2026), 200);
    expect(back.budgetFor(2025), isNull);
  });

  test('January counts as last Christmas', () {
    expect(christmasYearFor(DateTime(2027, 1, 5)), 2026);
    expect(christmasYearFor(DateTime(2026, 12, 3)), 2026);
  });

  test('year stats total by recipient and giver, ideas separate', () {
    final gifts = [
      Gift(id: '1', name: 'a', year: 2026, recipientId: 'emma', giverId: 'santa',
          price: 30, status: GiftStatus.wrapped),
      Gift(id: '2', name: 'b', year: 2026, recipientId: 'emma', giverId: 'parents',
          price: 20, status: GiftStatus.received),
      Gift(id: '3', name: 'c', year: 2026, recipientId: 'jack', giverId: 'santa',
          price: 15, status: GiftStatus.ordered),
      Gift(id: '4', name: 'd', year: 2026, recipientId: 'jack', price: 99),
    ];
    final s = YearStats(gifts);
    expect(s.spend, 65);
    expect(s.bought, 3);
    expect(s.ideas, 1);
    expect(s.plannedSpend, 99);
    expect(s.inHand, 2);
    expect(s.wrapped, 1);
    expect(s.forRecipient('emma').spend, 50);
    expect(s.forRecipient('emma').spendByGiver, {'santa': 30.0, 'parents': 20.0});
    expect(s.forGiver('santa').count, 2);
    expect(s.forGiver('santa').spend, 45);
    expect(s.countSpread(['emma', 'jack']), 1);
  });

  test('parses a UPCitemdb response', () {
    final info = UpcLookup.parseUpcItemDb({
      'code': 'OK',
      'items': [
        {
          'title': 'LEGO Classic Bricks',
          'brand': 'LEGO',
          'images': ['http://x/a.jpg', 'https://x/b.jpg'],
          'offers': [
            {'merchant': 'Target', 'price': 35.0},
            {'merchant': 'Walmart', 'price': 30.0},
            {'merchant': 'eBay', 'price': 0},
          ],
        }
      ]
    });
    expect(info!.name, 'LEGO Classic Bricks');
    expect(info.brand, 'LEGO');
    expect(info.imageUrl, 'https://x/b.jpg');
    expect(info.price, 35.0);
    expect(info.store, 'Target');
    expect(UpcLookup.parseUpcItemDb({'code': 'OK', 'items': []}), isNull);
  });

  test('parses an Open Facts response', () {
    final info = UpcLookup.parseOpenFacts({
      'status': 1,
      'product': {'product_name': 'Cocoa', 'brands': 'Swiss Miss, Conagra'}
    }, 'off');
    expect(info!.name, 'Cocoa');
    expect(info.brand, 'Swiss Miss');
    expect(UpcLookup.parseOpenFacts({'status': 0}, 'off'), isNull);
  });

  test('guesses carriers from tracking numbers', () {
    expect(trackingLink('1Z999AA10123456784').carrier, 'UPS');
    expect(trackingLink('9400111899223197428490').carrier, 'USPS');
    expect(trackingLink('123456789012').carrier, 'FedEx');
    expect(trackingLink('TBA123456789000').carrier, 'Amazon');
    expect(trackingLink('ABC').carrier, 'Web search');
  });

  test('a shared gift splits its price evenly between kids', () {
    final s = YearStats([
      Gift(id: 't', name: 'Trampoline', year: 2026,
          recipientIds: ['emma', 'jack', 'lily'], giverId: 'santa',
          price: 300, status: GiftStatus.received),
      Gift(id: 'b', name: 'Bike', year: 2026, recipientId: 'emma',
          giverId: 'parents', price: 100, status: GiftStatus.received),
    ]);
    expect(s.spend, 400);
    expect(s.bought, 2);
    expect(s.forGiver('santa').count, 1);
    expect(s.forGiver('santa').spend, 300);
    expect(s.forRecipient('emma').count, 2);
    expect(s.forRecipient('emma').shared, 1);
    expect(s.forRecipient('emma').spend, 200);
    expect(s.forRecipient('jack').spend, 100);
    expect(s.forRecipient('lily').spendByGiver['santa'], 100);
    expect(s.countSpread(['emma', 'jack', 'lily']), 1);
  });

  test('old single-recipient records still load', () {
    final g = Gift.fromMap('x', {'name': 'Doll', 'recipientId': 'emma'});
    expect(g.recipientIds, ['emma']);
    final back = Gift.fromMap('x', g.toMap());
    expect(back.recipientIds, ['emma']);
  });
}
