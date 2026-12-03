import '../models/models.dart';

class RecipientTotals {
  RecipientTotals(this.personId);
  final String? personId;
  int count = 0;
  double spend = 0;
  int ideas = 0;
  int stocking = 0;
  int wrapped = 0;

  /// How many of [count] are shared with other kids.
  int shared = 0;

  /// Spend per giver id (null key = no giver set).
  final Map<String?, double> spendByGiver = {};
  final Map<String?, int> countByGiver = {};
}

class GiverTotals {
  GiverTotals(this.giverId);
  final String? giverId;
  int count = 0;
  double spend = 0;
}

/// Totals for one year's gifts. "Bought" means anything past the idea stage;
/// ideas are counted separately and their prices shown as "planned".
class YearStats {
  YearStats(Iterable<Gift> gifts) {
    for (final g in gifts) {
      // A shared gift counts once for each kid, with its price split evenly.
      final ids = g.recipientIds.isEmpty ? <String?>[null] : g.recipientIds;
      final share = (g.price ?? 0) / ids.length;
      final recipientsHere = [
        for (final id in ids) recipients.putIfAbsent(id, () => RecipientTotals(id)),
      ];
      if (!g.status.isPurchased) {
        ideas++;
        plannedSpend += g.price ?? 0;
        for (final r in recipientsHere) {
          r.ideas++;
        }
        continue;
      }
      final price = g.price ?? 0;
      bought++;
      spend += price;
      if (g.status.isInHand) inHand++;
      if (g.status.index >= GiftStatus.wrapped.index) wrapped++;
      if (g.price == null) missingPrice++;

      for (final r in recipientsHere) {
        r.count++;
        r.spend += share;
        if (ids.length > 1) r.shared++;
        if (g.stocking) r.stocking++;
        if (g.status.index >= GiftStatus.wrapped.index) r.wrapped++;
        r.spendByGiver[g.giverId] = (r.spendByGiver[g.giverId] ?? 0) + share;
        r.countByGiver[g.giverId] = (r.countByGiver[g.giverId] ?? 0) + 1;
      }

      final gv = givers.putIfAbsent(g.giverId, () => GiverTotals(g.giverId));
      gv.count++;
      gv.spend += price;
    }
  }

  int bought = 0;
  double spend = 0;
  int ideas = 0;
  double plannedSpend = 0;
  int inHand = 0;
  int wrapped = 0;
  int missingPrice = 0;

  final Map<String?, RecipientTotals> recipients = {};
  final Map<String?, GiverTotals> givers = {};

  RecipientTotals forRecipient(String? id) => recipients[id] ?? RecipientTotals(id);
  GiverTotals forGiver(String? id) => givers[id] ?? GiverTotals(id);

  /// Biggest gap in gift count between recipients (for the fairness view).
  int countSpread(Iterable<String> personIds) {
    final counts = personIds.map((id) => forRecipient(id).count).toList();
    if (counts.length < 2) return 0;
    counts.sort();
    return counts.last - counts.first;
  }
}
