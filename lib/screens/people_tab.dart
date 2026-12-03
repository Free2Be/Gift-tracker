import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';
import 'gift_edit_screen.dart';
import 'gifts_tab.dart';

class PeopleTab extends StatelessWidget {
  const PeopleTab({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final stats = state.stats;
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.only(bottom: 140),
      children: [
        _Header('Getting gifts', onAdd: () => editPerson(context, null)),
        if (state.people.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Text('Add the kids (and anyone else) you are buying for.'),
          ),
        for (final p in state.people)
          Builder(builder: (context) {
            final t = stats.forRecipient(p.id);
            final budget = p.budgetFor(state.year);
            return ListTile(
              leading: CircleAvatar(
                backgroundColor: Color(p.color),
                child: Text(p.name.characters.first.toUpperCase(),
                    style: const TextStyle(color: Colors.white)),
              ),
              title: Text(p.name),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${t.count} gifts · ${money(t.spend)}'
                      '${budget == null ? '' : ' of ${money(budget)}'}'
                      '${t.shared > 0 ? ' · ${t.shared} shared' : ''}'
                      '${t.ideas > 0 ? ' · ${t.ideas} ideas' : ''}'),
                  if (budget != null && budget > 0) ...[
                    const SizedBox(height: 4),
                    LinearProgressIndicator(
                      value: (t.spend / budget).clamp(0, 1),
                      color: t.spend > budget ? theme.colorScheme.error : Color(p.color),
                    ),
                  ],
                ],
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => PersonScreen(personId: p.id))),
            );
          }),
        const Divider(height: 32),
        _Header('Giving gifts', onAdd: () => editGiver(context, null)),
        if (state.givers.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Text('Add who gifts are from: Santa, Mom & Dad, Grandma…'),
          ),
        for (final g in state.givers)
          Builder(builder: (context) {
            final t = stats.forGiver(g.id);
            final paper = state.paper(g.paperId);
            return ListTile(
              leading: CircleAvatar(
                backgroundColor: Color(g.color),
                child: const Icon(Icons.redeem, color: Colors.white),
              ),
              title: Text(g.name),
              subtitle: Text('${t.count} gifts · ${money(t.spend)}\n'
                  'Paper: ${paper?.name ?? 'not set'}'),
              isThreeLine: true,
              trailing: WrapSwatch(paper, size: 36),
              onTap: () => editGiver(context, g),
            );
          }),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.title, {required this.onAdd});
  final String title;
  final VoidCallback onAdd;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
        child: Row(children: [
          Expanded(child: Text(title, style: Theme.of(context).textTheme.titleLarge)),
          TextButton.icon(
              onPressed: onAdd, icon: const Icon(Icons.add), label: const Text('Add')),
        ]),
      );
}

/// One recipient: this year's gifts, budget, and past years.
class PersonScreen extends StatelessWidget {
  const PersonScreen({super.key, required this.personId});
  final String personId;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final p = state.person(personId);
    if (p == null) return Scaffold(appBar: AppBar());
    final t = state.stats.forRecipient(p.id);
    final budget = p.budgetFor(state.year);
    final history = state.historyFor(p.id);
    final byYear = <int, List<Gift>>{};
    for (final g in history) {
      byYear.putIfAbsent(g.year, () => []).add(g);
    }
    final thisYear = byYear.remove(state.year) ?? [];
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(p.name),
        actions: [
          IconButton(
              icon: const Icon(Icons.edit), onPressed: () => editPerson(context, p)),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => GiftEditScreen.addNew(context, recipientId: p.id),
        icon: const Icon(Icons.add),
        label: const Text('Add gift'),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 100),
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${state.year}: ${t.count} gifts · ${money(t.spend)}'
                  '${t.shared > 0 ? ' (${t.shared} shared)' : ''}',
                  style: theme.textTheme.titleMedium),
              if (budget != null) ...[
                const SizedBox(height: 6),
                LinearProgressIndicator(
                    value: budget > 0 ? (t.spend / budget).clamp(0, 1) : 0,
                    minHeight: 8,
                    borderRadius: BorderRadius.circular(4),
                    color: t.spend > budget ? theme.colorScheme.error : Color(p.color)),
                const SizedBox(height: 4),
                Text(t.spend > budget
                    ? '${money(t.spend - budget)} over the ${money(budget)} budget'
                    : '${money(budget - t.spend)} left of ${money(budget)}'),
              ],
              const SizedBox(height: 8),
              Wrap(spacing: 8, children: [
                for (final e in t.countByGiver.entries)
                  Chip(
                    avatar: ColorDot(state.giver(e.key)?.color ?? 0xFF9E9E9E),
                    label: Text('${state.giver(e.key)?.name ?? 'No giver'}: '
                        '${e.value} · ${money(t.spendByGiver[e.key])}'),
                  ),
              ]),
              if (p.notes != null) ...[
                const SizedBox(height: 8),
                Text(p.notes!, style: theme.textTheme.bodyMedium),
              ],
            ]),
          ),
          if (thisYear.isEmpty)
            const Padding(
                padding: EdgeInsets.all(16), child: Text('No gifts for this year yet.')),
          for (final g in thisYear) GiftTile(gift: g),
          for (final e in byYear.entries) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
              child: Text('Christmas ${e.key}', style: theme.textTheme.titleMedium),
            ),
            for (final g in e.value) GiftTile(gift: g),
          ],
        ],
      ),
    );
  }
}

Future<void> editPerson(BuildContext context, Person? existing) => Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => _PersonEditScreen(existing: existing)));

class _PersonEditScreen extends StatefulWidget {
  const _PersonEditScreen({this.existing});
  final Person? existing;
  @override
  State<_PersonEditScreen> createState() => _PersonEditScreenState();
}

class _PersonEditScreenState extends State<_PersonEditScreen> {
  late final AppState state = context.read<AppState>();
  late final Person p = widget.existing == null
      ? Person(
          id: AppState.newId(),
          name: '',
          color: palette[state.people.length % palette.length])
      : Person.fromMap(widget.existing!.id, widget.existing!.toMap());
  late final _name = TextEditingController(text: p.name);
  late final _budget = TextEditingController(
      text: p.budgetFor(state.year)?.toStringAsFixed(0) ?? '');
  late final _notes = TextEditingController(text: p.notes ?? '');

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) return;
    p.name = _name.text.trim();
    p.notes = _notes.text.trim().isEmpty ? null : _notes.text.trim();
    final b = double.tryParse(_budget.text.replaceAll(RegExp(r'[^0-9.]'), ''));
    if (b == null) {
      p.budgets.remove('${state.year}');
    } else {
      p.budgets['${state.year}'] = b;
    }
    await state.savePerson(p);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: Text(widget.existing == null ? 'Add person' : 'Edit ${p.name}'),
          actions: [
            if (widget.existing != null)
              IconButton(
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  if (await confirm(context, 'Delete ${p.name}?',
                      'Their gifts stay in the list as "not assigned".')) {
                    await state.deletePerson(p);
                    if (context.mounted) {
                      Navigator.of(context).popUntil((r) => r.isFirst);
                    }
                  }
                },
              ),
            TextButton(onPressed: _save, child: const Text('SAVE')),
          ],
        ),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          TextField(
            controller: _name,
            autofocus: widget.existing == null,
            decoration: const InputDecoration(labelText: 'Name'),
            textCapitalization: TextCapitalization.words,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _budget,
            decoration: InputDecoration(
                labelText: 'Budget for ${state.year}', prefixText: '\$ '),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _notes,
            decoration: const InputDecoration(
                labelText: 'Notes', hintText: 'Sizes, likes, already has…'),
            maxLines: 3,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Compare with the other kids'),
            subtitle: const Text('Turn off for teachers, grandparents, etc.'),
            value: p.compare,
            onChanged: (v) => setState(() => p.compare = v),
          ),
          const SizedBox(height: 16),
          const Text('Color'),
          const SizedBox(height: 8),
          ColorPicker(value: p.color, onChanged: (c) => setState(() => p.color = c)),
        ]),
      );
}

Future<void> editGiver(BuildContext context, Giver? existing) => Navigator.push(
    context, MaterialPageRoute(builder: (_) => _GiverEditScreen(existing: existing)));

class _GiverEditScreen extends StatefulWidget {
  const _GiverEditScreen({this.existing});
  final Giver? existing;
  @override
  State<_GiverEditScreen> createState() => _GiverEditScreenState();
}

class _GiverEditScreenState extends State<_GiverEditScreen> {
  late final AppState state = context.read<AppState>();
  late final Giver g = widget.existing == null
      ? Giver(
          id: AppState.newId(),
          name: '',
          color: palette[(state.givers.length + 6) % palette.length])
      : Giver.fromMap(widget.existing!.id, widget.existing!.toMap());
  late final _name = TextEditingController(text: g.name);
  late final _notes = TextEditingController(text: g.notes ?? '');

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) return;
    g.name = _name.text.trim();
    g.notes = _notes.text.trim().isEmpty ? null : _notes.text.trim();
    await state.saveGiver(g);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final papers = context.watch<AppState>().papers;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existing == null ? 'Add giver' : 'Edit ${g.name}'),
        actions: [
          if (widget.existing != null)
            IconButton(
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                if (await confirm(context, 'Delete ${g.name}?',
                    'Their gifts stay in the list with no giver.')) {
                  await state.deleteGiver(g);
                  if (context.mounted) Navigator.pop(context);
                }
              },
            ),
          TextButton(onPressed: _save, child: const Text('SAVE')),
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        TextField(
          controller: _name,
          autofocus: widget.existing == null,
          decoration: const InputDecoration(
              labelText: 'Name', hintText: 'Santa, Mom & Dad, Grandma…'),
          textCapitalization: TextCapitalization.words,
        ),
        const SizedBox(height: 16),
        Text('Their wrapping paper', style: Theme.of(context).textTheme.titleMedium),
        const Text('Every gift from them gets this paper, so nobody notices '
            'Santa uses the same paper as Mom.'),
        const SizedBox(height: 8),
        RadioGroup<String?>(
          groupValue: g.paperId,
          onChanged: (v) => setState(() => g.paperId = v),
          child: Column(children: [
            const RadioListTile<String?>(value: null, title: Text('None yet')),
            for (final w in papers)
              RadioListTile<String?>(
                value: w.id,
                title: Text(w.name),
                secondary: WrapSwatch(w, size: 36),
              ),
          ]),
        ),
        if (papers.isEmpty)
          const Text('Add papers under the Wrapping tab first.'),
        const SizedBox(height: 12),
        TextField(
          controller: _notes,
          decoration: const InputDecoration(labelText: 'Notes'),
          maxLines: 2,
        ),
        const SizedBox(height: 16),
        const Text('Color'),
        const SizedBox(height: 8),
        ColorPicker(value: g.color, onChanged: (c) => setState(() => g.color = c)),
      ]),
    );
  }
}
