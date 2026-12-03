import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import '../state/stats.dart';
import '../widgets/common.dart';
import 'compare_table.dart';

class TotalsTab extends StatelessWidget {
  const TotalsTab({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final s = state.stats;
    final theme = Theme.of(context);
    final totalBudget = state.people
        .map((p) => p.budgetFor(state.year))
        .whereType<double>()
        .fold<double>(0, (a, b) => a + b);
    final maxSpend = state.people
        .map((p) => s.forRecipient(p.id).spend)
        .fold<double>(1, (a, b) => b > a ? b : a);
    final kids = state.people.where((p) => p.compare).toList();
    final spread = s.countSpread(kids.map((p) => p.id));

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 140),
      children: [
        Row(children: [
          _Stat('Spent', money(s.spend),
              sub: totalBudget > 0 ? 'of ${money(totalBudget)} budget' : null),
          _Stat('Gifts', '${s.bought}',
              sub: '${s.ideas} ideas · ${money(s.plannedSpend)}'),
        ]),
        Row(children: [
          _Stat('In the house', '${s.inHand} / ${s.bought}'),
          _Stat('Wrapped', '${s.wrapped} / ${s.bought}'),
        ]),
        if (s.missingPrice > 0)
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text('${s.missingPrice} gifts have no price yet.',
                style: TextStyle(color: theme.colorScheme.error)),
          ),
        if (kids.length >= 2) ...[
          const SizedBox(height: 16),
          Text('Compare kids', style: theme.textTheme.titleLarge),
          if (spread >= 2)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('Heads up: gift counts differ by $spread between kids.',
                  style: TextStyle(
                      color: theme.colorScheme.error, fontWeight: FontWeight.bold)),
            ),
          const Padding(
            padding: EdgeInsets.only(top: 2, bottom: 4),
            child: Text('Bold = most, shaded = least. Tap a name for their gifts.',
                style: TextStyle(fontSize: 12)),
          ),
          CompareKidsTable(kids: kids, stats: s),
        ],
        const SizedBox(height: 16),
        Text('Per person', style: theme.textTheme.titleLarge),
        const SizedBox(height: 8),
        for (final p in state.people)
          _PersonBar(
            name: p.name,
            totals: s.forRecipient(p.id),
            budget: p.budgetFor(state.year),
            maxSpend: maxSpend,
          ),
        if (state.people.isEmpty) const Text('Add people to see their totals.'),
        const SizedBox(height: 8),
        Wrap(spacing: 12, runSpacing: 4, children: [
          for (final g in state.givers)
            Row(mainAxisSize: MainAxisSize.min, children: [
              ColorDot(g.color, size: 10),
              const SizedBox(width: 4),
              Text(g.name, style: theme.textTheme.bodySmall),
            ]),
        ]),
        const SizedBox(height: 24),
        Text('Per giver', style: theme.textTheme.titleLarge),
        const SizedBox(height: 8),
        Card(
          child: Column(children: [
            for (final g in state.givers)
              ListTile(
                leading: ColorDot(g.color, size: 18),
                title: Text(g.name),
                subtitle: Text('${s.forGiver(g.id).count} gifts'),
                trailing:
                    Text(money(s.forGiver(g.id).spend), style: theme.textTheme.titleMedium),
              ),
            if (s.givers.containsKey(null))
              ListTile(
                leading: const ColorDot(0xFF9E9E9E, size: 18),
                title: const Text('No giver set'),
                subtitle: Text('${s.forGiver(null).count} gifts'),
                trailing: Text(money(s.forGiver(null).spend),
                    style: theme.textTheme.titleMedium),
              ),
          ]),
        ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value, {this.sub});
  final String label;
  final String value;
  final String? sub;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: theme.textTheme.labelLarge),
            Text(value,
                style: theme.textTheme.headlineSmall
                    ?.copyWith(fontWeight: FontWeight.bold)),
            if (sub != null) Text(sub!, style: theme.textTheme.bodySmall),
          ]),
        ),
      ),
    );
  }
}

/// One horizontal bar per person, split into giver colors, with the budget
/// marked as a line.
class _PersonBar extends StatelessWidget {
  const _PersonBar(
      {required this.name,
      required this.totals,
      required this.budget,
      required this.maxSpend});
  final String name;
  final RecipientTotals totals;
  final double? budget;
  final double maxSpend;

  @override
  Widget build(BuildContext context) {
    final state = context.read<AppState>();
    final theme = Theme.of(context);
    final scale = [maxSpend, budget ?? 0].reduce((a, b) => a > b ? a : b);
    final over = budget != null && totals.spend > budget!;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(name, style: theme.textTheme.titleSmall)),
          Text('${totals.count} gifts · ${money(totals.spend)}'
              '${budget != null ? ' / ${money(budget)}' : ''}',
              style: TextStyle(
                  color: over ? theme.colorScheme.error : null,
                  fontWeight: over ? FontWeight.bold : null)),
        ]),
        const SizedBox(height: 4),
        LayoutBuilder(builder: (context, c) {
          final w = c.maxWidth;
          return SizedBox(
            height: 18,
            child: Stack(children: [
              Container(
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              SizedBox(
                width: scale > 0 ? w * totals.spend / scale : 0,
                child: Row(children: [
                  for (final e in totals.spendByGiver.entries)
                    if (e.value > 0)
                      Expanded(
                        flex: (e.value * 100).round().clamp(1, 1 << 30),
                        child: Container(
                            color: Color(state.giver(e.key)?.color ?? 0xFF9E9E9E)),
                      ),
                ]),
              ),
              if (budget != null && budget! > 0)
                Positioned(
                  left: (w * budget! / scale).clamp(0, w - 2),
                  top: 0,
                  bottom: 0,
                  child: Container(width: 2, color: theme.colorScheme.onSurface),
                ),
            ]),
          );
        }),
        if (totals.countByGiver.length > 1)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              totals.countByGiver.entries
                  .map((e) => '${state.giver(e.key)?.name ?? 'No giver'}: ${e.value}')
                  .join(' · '),
              style: theme.textTheme.bodySmall,
            ),
          ),
      ]),
    );
  }
}
