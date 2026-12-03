import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';

class ChristmasMorningScreen extends StatefulWidget {
  const ChristmasMorningScreen({super.key});
  @override
  State<ChristmasMorningScreen> createState() => _ChristmasMorningScreenState();
}

class _ChristmasMorningScreenState extends State<ChristmasMorningScreen> {
  bool _thankYous = false;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final gifts = state.gifts.where((g) => g.status.isPurchased).toList();
    final opened = gifts.where((g) => g.status == GiftStatus.opened).toList();
    final shown = _thankYous ? opened : gifts;

    // One group per kid, and one per set of kids sharing a gift.
    final groups = <String, List<Gift>>{};
    for (final g in shown) {
      final label = state.recipientLabel(g, none: 'Not assigned');
      groups.putIfAbsent(g.isShared ? 'Shared: $label' : label, () => []).add(g);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Christmas morning')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: SegmentedButton<bool>(
            segments: [
              ButtonSegment(
                  value: false,
                  label: Text('Opened ${opened.length}/${gifts.length}')),
              ButtonSegment(
                  value: true,
                  label: Text(
                      'Thank-yous ${opened.where((g) => g.thanked).length}/${opened.length}')),
            ],
            selected: {_thankYous},
            onSelectionChanged: (s) => setState(() => _thankYous = s.first),
            showSelectedIcon: false,
          ),
        ),
        Expanded(
          child: ListView(children: [
            for (final e in groups.entries) ...[
              Container(
                color: Theme.of(context).colorScheme.surfaceContainer,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Text(e.key,
                    style: Theme.of(context).textTheme.titleMedium),
              ),
              for (final g in e.value)
                CheckboxListTile(
                  value: _thankYous ? g.thanked : g.status == GiftStatus.opened,
                  onChanged: (v) {
                    if (_thankYous) {
                      state.saveGift(g.copy()..thanked = v ?? false);
                    } else {
                      state.setStatus(
                          g, v == true ? GiftStatus.opened : GiftStatus.underTree);
                    }
                  },
                  secondary: GiftThumb(g, size: 44),
                  title: Text(g.name),
                  subtitle: Text('From ${state.giver(g.giverId)?.name ?? '?'}'),
                ),
            ],
            if (groups.isEmpty)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Text('Nothing here yet.', textAlign: TextAlign.center),
              ),
          ]),
        ),
      ]),
    );
  }
}
