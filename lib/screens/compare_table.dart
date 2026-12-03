import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../state/app_state.dart';
import '../state/stats.dart';
import '../widgets/common.dart';
import 'people_tab.dart';

/// Side-by-side comparison of the kids: one column per kid, one row per
/// measure. In rows where "more" matters, the top value is bold and the lowest
/// is highlighted so it's easy to spot who's behind.
class CompareKidsTable extends StatelessWidget {
  const CompareKidsTable({super.key, required this.kids, required this.stats});
  final List<Person> kids;
  final YearStats stats;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final theme = Theme.of(context);
    final t = [for (final k in kids) stats.forRecipient(k.id)];
    final budgets = [for (final k in kids) k.budgetFor(state.year)];

    // Givers that have given at least one of these kids something.
    final giverIds = <String?>{for (final r in t) ...r.countByGiver.keys};
    final givers = [
      for (final g in state.givers)
        if (giverIds.contains(g.id)) g,
    ];

    TableRow row(String label, List<num?> values, String Function(num) fmt,
        {bool rank = true, int? labelColor}) {
      final nums = values.whereType<num>().toList();
      final hi = nums.isEmpty ? null : nums.reduce((a, b) => a > b ? a : b);
      final lo = nums.isEmpty ? null : nums.reduce((a, b) => a < b ? a : b);
      final ranked = rank && hi != null && hi != lo;
      return TableRow(children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          child: Row(children: [
            if (labelColor != null) ...[ColorDot(labelColor, size: 10), const SizedBox(width: 4)],
            Flexible(child: Text(label, style: theme.textTheme.bodyMedium)),
          ]),
        ),
        for (final v in values)
          Container(
            alignment: Alignment.center,
            margin: const EdgeInsets.all(2),
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
            decoration: BoxDecoration(
              color: ranked && v == lo
                  ? theme.colorScheme.errorContainer.withValues(alpha: 0.6)
                  : null,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              v == null ? '—' : fmt(v),
              style: TextStyle(
                fontWeight: ranked && v == hi ? FontWeight.bold : null,
              ),
            ),
          ),
      ]);
    }

    String n(num v) => '${v.round()}';
    String m(num v) => money(v);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: BoxConstraints(
                minWidth: MediaQuery.sizeOf(context).width - 48),
            child: Table(
              defaultColumnWidth: const IntrinsicColumnWidth(),
              columnWidths: const {0: IntrinsicColumnWidth(flex: 1.5)},
              defaultVerticalAlignment: TableCellVerticalAlignment.middle,
              border: TableBorder(
                  horizontalInside: BorderSide(color: theme.dividerColor, width: 0.5)),
              children: [
                TableRow(children: [
                  const SizedBox(),
                  for (final k in kids)
                    InkWell(
                      onTap: () => Navigator.push(context,
                          MaterialPageRoute(builder: (_) => PersonScreen(personId: k.id))),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
                        child: Column(children: [
                          CircleAvatar(
                            radius: 16,
                            backgroundColor: Color(k.color),
                            child: Text(k.name.characters.first.toUpperCase(),
                                style: const TextStyle(color: Colors.white)),
                          ),
                          const SizedBox(height: 4),
                          Text(k.name,
                              style: theme.textTheme.titleSmall,
                              overflow: TextOverflow.ellipsis),
                        ]),
                      ),
                    ),
                ]),
                row('Gifts', [for (final r in t) r.count], n),
                row('Spent', [for (final r in t) r.spend], m),
                if (budgets.any((b) => b != null)) ...[
                  row('Budget', budgets, m, rank: false),
                  row('Left', [
                    for (var i = 0; i < kids.length; i++)
                      budgets[i] == null ? null : budgets[i]! - t[i].spend
                  ], m, rank: false),
                ],
                row('Avg / gift',
                    [for (final r in t) r.count == 0 ? null : r.spend / r.count], m,
                    rank: false),
                row('Shared', [for (final r in t) r.shared], n, rank: false),
                row('Stocking', [for (final r in t) r.stocking], n),
                row('Wrapped', [for (final r in t) r.wrapped], n, rank: false),
                row('Ideas', [for (final r in t) r.ideas], n, rank: false),
                for (final g in givers)
                  row('From ${g.name}', [for (final r in t) r.countByGiver[g.id] ?? 0], n,
                      labelColor: g.color),
                for (final g in givers)
                  row('${g.name} \$', [for (final r in t) r.spendByGiver[g.id] ?? 0], m,
                      labelColor: g.color),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
