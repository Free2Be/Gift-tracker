import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';
import 'gift_detail_screen.dart';
import 'gift_edit_screen.dart';

class GiftsTab extends StatefulWidget {
  const GiftsTab({super.key});
  @override
  State<GiftsTab> createState() => _GiftsTabState();
}

class _GiftsTabState extends State<GiftsTab> {
  String _query = '';
  String? _giverId;
  GiftStatus? _status;
  bool _ideasOnly = false;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    var gifts = state.gifts.where((g) {
      if (_ideasOnly != (g.status == GiftStatus.idea)) return false;
      if (_giverId != null && g.giverId != _giverId) return false;
      if (_status != null && g.status != _status) return false;
      if (_query.isNotEmpty) {
        final q = _query.toLowerCase();
        final hay = [g.name, g.brand, g.store, g.location, g.notes, g.upc]
            .whereType<String>()
            .join(' ')
            .toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();

    // One group per kid (in list order), then one per set of kids sharing
    // gifts, then gifts nobody is assigned to yet.
    final groups = <String, List<Gift>>{for (final p in state.people) p.id: []};
    final titles = <String, String>{};
    for (final g in gifts) {
      final rs = state.recipientsOf(g);
      final String key;
      if (rs.isEmpty) {
        key = '';
      } else if (rs.length == 1) {
        key = rs.first.id;
      } else {
        key = rs.map((p) => p.id).join('+');
        titles[key] = 'Shared: ${state.recipientLabel(g)}';
      }
      groups.putIfAbsent(key, () => []).add(g);
    }
    final unassigned = groups.remove('');
    if (unassigned != null) groups[''] = unassigned;
    groups.removeWhere((_, v) => v.isEmpty);

    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        child: SearchBar(
          hintText: 'Search gifts',
          leading: const Icon(Icons.search),
          onChanged: (v) => setState(() => _query = v.trim()),
          elevation: const WidgetStatePropertyAll(0),
        ),
      ),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(children: [
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('Gifts')),
              ButtonSegment(value: true, label: Text('Wish list')),
            ],
            selected: {_ideasOnly},
            onSelectionChanged: (s) => setState(() {
              _ideasOnly = s.first;
              _status = null;
            }),
            showSelectedIcon: false,
          ),
          const SizedBox(width: 8),
          _FilterMenu<String?>(
            label: _giverId == null ? 'Any giver' : 'From ${state.giver(_giverId)?.name}',
            active: _giverId != null,
            options: {null: 'Any giver', for (final g in state.givers) g.id: g.name},
            onSelected: (v) => setState(() => _giverId = v),
          ),
          if (!_ideasOnly) ...[
            const SizedBox(width: 8),
            _FilterMenu<GiftStatus?>(
              label: _status?.label ?? 'Any status',
              active: _status != null,
              options: {
                null: 'Any status',
                for (final s in GiftStatus.values.skip(1)) s: s.label
              },
              onSelected: (v) => setState(() => _status = v),
            ),
          ],
        ]),
      ),
      Expanded(
        child: groups.isEmpty
            ? EmptyState(
                icon: _ideasOnly ? Icons.lightbulb_outline : Icons.redeem,
                title: state.gifts.isEmpty
                    ? 'No gifts yet for ${state.year}'
                    : 'Nothing matches',
                body: state.gifts.isEmpty
                    ? 'Scan a barcode or tap + to add your first gift.'
                    : null,
                action: _ideasOnly
                    ? FilledButton.icon(
                        onPressed: () => GiftEditScreen.addNew(context),
                        icon: const Icon(Icons.add),
                        label: const Text('Add an idea'))
                    : null,
              )
            : ListView(
                padding: const EdgeInsets.only(bottom: 140),
                children: [
                  for (final entry in groups.entries) ...[
                    _GroupHeader(
                      person: state.person(entry.key),
                      title: titles[entry.key],
                      gifts: entry.value,
                      year: state.year,
                    ),
                    for (final g in entry.value) GiftTile(gift: g),
                  ],
                ],
              ),
      ),
    ]);
  }
}

class _FilterMenu<T> extends StatelessWidget {
  const _FilterMenu(
      {required this.label,
      required this.active,
      required this.options,
      required this.onSelected});
  final String label;
  final bool active;
  final Map<T, String> options;
  final ValueChanged<T> onSelected;
  @override
  Widget build(BuildContext context) => PopupMenuButton<T>(
        onSelected: onSelected,
        itemBuilder: (_) => [
          for (final e in options.entries)
            PopupMenuItem(value: e.key, child: Text(e.value)),
        ],
        child: Chip(
          label: Text(label),
          avatar: const Icon(Icons.arrow_drop_down),
          backgroundColor:
              active ? Theme.of(context).colorScheme.secondaryContainer : null,
        ),
      );
}

class _GroupHeader extends StatelessWidget {
  const _GroupHeader(
      {required this.person, this.title, required this.gifts, required this.year});
  final Person? person;
  final String? title;
  final List<Gift> gifts;
  final int year;
  @override
  Widget build(BuildContext context) {
    final spend = gifts.fold<double>(0, (s, g) => s + (g.price ?? 0));
    final budget = person?.budgetFor(year);
    return Container(
      color: Theme.of(context).colorScheme.surfaceContainer,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: Row(children: [
        if (person != null) ...[ColorDot(person!.color), const SizedBox(width: 8)],
        if (title != null) ...[
          const Icon(Icons.group_outlined, size: 18),
          const SizedBox(width: 8)
        ],
        Expanded(
          child: Text(title ?? person?.name ?? 'Not assigned yet',
              style: Theme.of(context).textTheme.titleMedium),
        ),
        Text('${gifts.length} · ${money(spend)}'
            '${budget == null ? '' : ' of ${money(budget)}'}'),
      ]),
    );
  }
}

class GiftTile extends StatelessWidget {
  const GiftTile({super.key, required this.gift, this.showRecipient = false});
  final Gift gift;
  final bool showRecipient;
  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final g = gift;
    final paper = state.wrapFor(g);
    return ListTile(
      leading: GiftThumb(g),
      title: Text(g.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 2),
          Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
            GiverChip(state.giver(g.giverId)),
            StatusChip(g.status),
            if (showRecipient && state.recipientsOf(g).isNotEmpty && !g.isShared)
              Text('for ${state.recipientLabel(g)}'),
            if (g.isShared)
              Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.group_outlined, size: 14),
                const SizedBox(width: 2),
                Flexible(
                  child: Text('Shared: ${state.recipientLabel(g)}',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12)),
                ),
              ]),
            if (g.location != null)
              Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.location_on_outlined, size: 14),
                Flexible(
                  child: Text(g.location!,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12)),
                ),
              ]),
          ]),
        ],
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(money(g.price), style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 4),
          Tooltip(message: paper?.name ?? 'No paper', child: WrapSwatch(paper, size: 18)),
        ],
      ),
      onTap: () => Navigator.push(context,
          MaterialPageRoute(builder: (_) => GiftDetailScreen(giftId: g.id))),
    );
  }
}
