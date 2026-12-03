import '../models/models.dart';

class RecipientTotals {
  RecipientTotals(this.personId);
  final String? personId;
  int count = 0;
  double spend = 0;
  int ideas = 0;
  int stocking = 0;
  int wrapped = 0;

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
      final r = recipients.putIfAbsent(g.recipientId, () => RecipientTotals(g.recipientId));
      if (!g.status.isPurchased) {
        ideas++;
        plannedSpend += g.price ?? 0;
        r.ideas++;
        continue;
      }
      final price = g.price ?? 0;
      bought++;
      spend += price;
      if (g.status.isInHand) inHand++;
      if (g.status.index >= GiftStatus.wrapped.index) wrapped++;
      if (g.price == null) missingPrice++;

      r.count++;
      r.spend += price;
      if (g.stocking) r.stocking++;
      if (g.status.index >= GiftStatus.wrapped.index) r.wrapped++;
      r.spendByGiver[g.giverId] = (r.spendByGiver[g.giverId] ?? 0) + price;
      r.countByGiver[g.giverId] = (r.countByGiver[g.giverId] ?? 0) + 1;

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
