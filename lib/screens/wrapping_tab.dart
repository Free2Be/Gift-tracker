import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';
import 'gift_detail_screen.dart';

class WrappingTab extends StatelessWidget {
  const WrappingTab({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final theme = Theme.of(context);

    // Gifts in the house that still need wrapping, grouped by paper.
    final toWrap = state.gifts.where((g) => g.status == GiftStatus.received).toList();
    final notHereYet = state.gifts
        .where((g) => g.status.isPurchased && !g.status.isInHand)
        .length;
    final byPaper = <String?, List<Gift>>{};
    for (final g in toWrap) {
      byPaper.putIfAbsent(state.wrapFor(g)?.id, () => []).add(g);
    }
    final keys = byPaper.keys.toList()
      ..sort((a, b) => (state.paper(a)?.name ?? '~').compareTo(state.paper(b)?.name ?? '~'));

    return ListView(
      padding: const EdgeInsets.only(bottom: 140),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
          child: Row(children: [
            Expanded(child: Text('Papers', style: theme.textTheme.titleLarge)),
            TextButton.icon(
              onPressed: () => editPaper(context, null),
              icon: const Icon(Icons.add),
              label: const Text('Add paper'),
            ),
          ]),
        ),
        SizedBox(
          height: 150,
          child: state.papers.isEmpty
              ? const Center(child: Text('Add the papers you use, with a photo.'))
              : ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    for (final w in state.papers)
                      _PaperCard(
                        paper: w,
                        givers: state.givers.where((g) => g.paperId == w.id).toList(),
                      ),
                  ],
                ),
        ),
        const Divider(height: 24),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text('To wrap (${toWrap.length})', style: theme.textTheme.titleLarge),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Text(toWrap.isEmpty
              ? 'Nothing waiting. Gifts show up here once they are marked "Received".'
              : 'Check off each gift as you wrap it.'
                  '${notHereYet > 0 ? ' $notHereYet more not delivered yet.' : ''}'),
        ),
        for (final key in keys) ...[
          Builder(builder: (context) {
            final w = state.paper(key);
            return ListTile(
              tileColor: theme.colorScheme.surfaceContainer,
              leading: WrapSwatch(w, size: 40),
              title: Text(w?.name ?? 'No paper set',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text([
                if (w?.ribbon != null) 'Ribbon: ${w!.ribbon}',
                if (w?.tag != null) 'Tag: ${w!.tag}',
                if (w?.runningLow == true) 'Running low!',
              ].join(' · ')),
              trailing: Text('${byPaper[key]!.length}'),
            );
          }),
          for (final g in byPaper[key]!)
            CheckboxListTile(
              value: false,
              onChanged: (_) => state.setStatus(g, GiftStatus.wrapped),
              title: Text(g.name),
              subtitle: Text('For ${state.person(g.recipientId)?.name ?? '?'} · '
                  'from ${state.giver(g.giverId)?.name ?? '?'}'
                  '${g.location != null ? ' · ${g.location}' : ''}'),
              secondary: GestureDetector(
                onTap: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => GiftDetailScreen(giftId: g.id))),
                child: GiftThumb(g, size: 44),
              ),
            ),
        ],
      ],
    );
  }
}

class _PaperCard extends StatelessWidget {
  const _PaperCard({required this.paper, required this.givers});
  final Paper paper;
  final List<Giver> givers;
  @override
  Widget build(BuildContext context) => SizedBox(
        width: 120,
        child: Card(
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => editPaper(context, paper),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(
                child: Stack(fit: StackFit.expand, children: [
                  paper.photoId != null
                      ? StoredPhoto(paper.photoId!)
                      : Container(color: Color(paper.color)),
                  if (paper.runningLow)
                    const Positioned(
                      right: 4,
                      top: 4,
                      child: Icon(Icons.warning_amber, color: Colors.amber),
                    ),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.all(6),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(paper.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  Text(givers.isEmpty ? 'Unused' : givers.map((g) => g.name).join(', '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12)),
                ]),
              ),
            ]),
          ),
        ),
      );
}

Future<void> editPaper(BuildContext context, Paper? existing) => Navigator.push(
    context, MaterialPageRoute(builder: (_) => _PaperEditScreen(existing: existing)));

class _PaperEditScreen extends StatefulWidget {
  const _PaperEditScreen({this.existing});
  final Paper? existing;
  @override
  State<_PaperEditScreen> createState() => _PaperEditScreenState();
}

class _PaperEditScreenState extends State<_PaperEditScreen> {
  late final AppState state = context.read<AppState>();
  late final Paper w = widget.existing == null
      ? Paper(id: AppState.newId(), name: '')
      : Paper.fromMap(widget.existing!.id, widget.existing!.toMap());
  late final _name = TextEditingController(text: w.name);
  late final _ribbon = TextEditingController(text: w.ribbon ?? '');
  late final _tag = TextEditingController(text: w.tag ?? '');
  late final _notes = TextEditingController(text: w.notes ?? '');
  late final String? _originalPhoto = w.photoId;

  String? _t(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) return;
    w
      ..name = _name.text.trim()
      ..ribbon = _t(_ribbon)
      ..tag = _t(_tag)
      ..notes = _t(_notes);
    if (_originalPhoto != null && _originalPhoto != w.photoId) {
      await state.deletePhoto(_originalPhoto);
    }
    await state.savePaper(w);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: Text(widget.existing == null ? 'Add paper' : 'Edit paper'),
          actions: [
            if (widget.existing != null)
              IconButton(
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  if (await confirm(context, 'Delete ${w.name}?',
                      'Givers using it will have no paper set.')) {
                    await state.deletePaper(widget.existing!);
                    if (context.mounted) Navigator.pop(context);
                  }
                },
              ),
            TextButton(onPressed: _save, child: const Text('SAVE')),
          ],
        ),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          Center(
            child: GestureDetector(
              onTap: () async {
                final bytes = await pickPhoto(context);
                if (bytes == null) return;
                final id = await state.addPhoto(bytes);
                setState(() => w.photoId = id);
              },
              child: Stack(children: [
                WrapSwatch(w, size: 140),
                const Positioned(
                  right: 6,
                  bottom: 6,
                  child: CircleAvatar(child: Icon(Icons.add_a_photo)),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 4),
          const Center(child: Text('Tap to take a photo of the paper')),
          const SizedBox(height: 16),
          TextField(
            controller: _name,
            decoration: const InputDecoration(
                labelText: 'Name', hintText: 'Snowman paper'),
            textCapitalization: TextCapitalization.sentences,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _ribbon,
            decoration: const InputDecoration(
                labelText: 'Ribbon / bow', hintText: 'Red curly ribbon'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _tag,
            decoration: const InputDecoration(
                labelText: 'Tag', hintText: 'Printed tag, no handwriting'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _notes,
            decoration: const InputDecoration(
                labelText: 'Notes', hintText: 'Stored in the attic, blue bin'),
            maxLines: 2,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Running low'),
            subtitle: const Text('Reminder to buy more'),
            value: w.runningLow,
            onChanged: (v) => setState(() => w.runningLow = v),
          ),
          const SizedBox(height: 8),
          const Text('Swatch color (when there is no photo)'),
          const SizedBox(height: 8),
          ColorPicker(value: w.color, onChanged: (c) => setState(() => w.color = c)),
        ]),
      );
}
