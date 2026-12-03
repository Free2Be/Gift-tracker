import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../services/link_import.dart';
import '../services/upc_lookup.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';
import 'scan_screen.dart';

/// Remembers the last recipient/giver picked so quick-adding is fast.
class _Last {
  static List<String> recipientIds = [];
  static String? giverId;
}

class GiftEditScreen extends StatefulWidget {
  const GiftEditScreen(
      {super.key, required this.gift, this.isNew = false, this.imageChoices = const []});
  final Gift gift;
  final bool isNew;

  /// Pictures found by a barcode or link lookup, to choose from.
  final List<String> imageChoices;

  /// Opens a blank gift, optionally for a given recipient / status.
  static Future<void> addNew(BuildContext context,
      {String? recipientId, GiftStatus status = GiftStatus.idea}) {
    final state = context.read<AppState>();
    return Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => GiftEditScreen(
          isNew: true,
          gift: Gift(
              id: AppState.newId(),
              name: '',
              year: state.year,
              recipientIds: [?recipientId],
              status: status),
        ),
      ),
    );
  }

  @override
  State<GiftEditScreen> createState() => _GiftEditScreenState();
}

class _GiftEditScreenState extends State<GiftEditScreen> {
  final _form = GlobalKey<FormState>();
  late final Gift g = widget.gift.copy();
  late final _name = TextEditingController(text: g.name);
  late final _price = TextEditingController(text: g.price?.toStringAsFixed(2) ?? '');
  late final _store = TextEditingController(text: g.store ?? '');
  late final _brand = TextEditingController(text: g.brand ?? '');
  late final _upc = TextEditingController(text: g.upc ?? '');
  late final _location = TextEditingController(text: g.location ?? '');
  late final _tracking = TextEditingController(text: g.trackingNumber ?? '');
  late final _notes = TextEditingController(text: g.notes ?? '');
  late final _link = TextEditingController(text: g.link ?? '');
  final _addedPhotos = <String>[];
  final _removedPhotos = <String>[];
  bool _lookingUp = false;
  late List<String> _choices = [
    ...widget.imageChoices,
    if (g.imageUrl != null && !widget.imageChoices.contains(g.imageUrl)) g.imageUrl!,
  ];
  bool _fetchingLink = false;

  void _addChoices(List<String> urls) {
    _choices = [..._choices, ...urls.where((u) => !_choices.contains(u))];
  }

  Future<void> _fetchLink() async {
    final text = _link.text.trim();
    if (LinkImporter.findUrl(text) == null) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Paste a product link first.')));
      return;
    }
    setState(() => _fetchingLink = true);
    final info = await context.read<LinkImporter>().import(text);
    if (!mounted) return;
    setState(() {
      _fetchingLink = false;
      if (info == null) return;
      if (info.url != null) _link.text = info.url!;
      if (_name.text.trim().isEmpty) _name.text = info.name;
      if (_brand.text.trim().isEmpty && info.brand != null) _brand.text = info.brand!;
      if (_price.text.trim().isEmpty && info.price != null) {
        _price.text = info.price!.toStringAsFixed(2);
      }
      if (_store.text.trim().isEmpty && info.store != null) _store.text = info.store!;
      if (_upc.text.trim().isEmpty && info.upc != null) _upc.text = info.upc!;
      if (info.imageUrl != null) g.imageUrl ??= info.imageUrl;
      _addChoices(info.images);
    });
  }

  @override
  void initState() {
    super.initState();
    // Keeps the "split evenly" note under the recipients up to date.
    _price.addListener(() => setState(() {}));
    if (widget.isNew) {
      final state = context.read<AppState>();
      if (g.recipientIds.isEmpty) {
        g.recipientIds = [
          for (final id in _Last.recipientIds)
            if (state.person(id) != null) id
        ];
      }
      g.giverId ??= state.giver(_Last.giverId)?.id;
    }
  }

  @override
  void dispose() {
    for (final c in [_name, _price, _store, _brand, _upc, _location, _tracking, _notes, _link]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _t(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final state = context.read<AppState>();
    g
      ..name = _name.text.trim()
      ..price = double.tryParse(_price.text.replaceAll(RegExp(r'[^0-9.]'), ''))
      ..store = _t(_store)
      ..brand = _t(_brand)
      ..upc = _t(_upc)
      ..location = _t(_location)
      ..trackingNumber = _t(_tracking)
      ..link = _t(_link)
      ..notes = _t(_notes);
    _Last.recipientIds = List.of(g.recipientIds);
    _Last.giverId = g.giverId;
    for (final id in _removedPhotos) {
      await state.deletePhoto(id);
    }
    await state.saveGift(g);
    if (mounted) Navigator.pop(context, true);
  }

  Future<void> _cancel() async {
    final state = context.read<AppState>();
    for (final id in _addedPhotos) {
      await state.deletePhoto(id);
    }
    if (mounted) Navigator.pop(context);
  }

  Future<void> _addPhoto() async {
    final bytes = await pickPhoto(context);
    if (bytes == null || !mounted) return;
    final id = await context.read<AppState>().addPhoto(bytes);
    setState(() {
      g.photoIds.add(id);
      _addedPhotos.add(id);
    });
  }

  Future<void> _scanUpc() async {
    final code = await ScanScreen.scan(context);
    if (code == null) return;
    _upc.text = code;
    await _lookup();
  }

  Future<void> _lookup() async {
    final code = _upc.text.trim();
    if (code.isEmpty) return;
    setState(() => _lookingUp = true);
    final info = await context.read<UpcLookup>().lookup(code);
    if (!mounted) return;
    setState(() {
      _lookingUp = false;
      if (info == null) return;
      if (_name.text.trim().isEmpty) _name.text = info.name;
      if (_brand.text.trim().isEmpty && info.brand != null) _brand.text = info.brand!;
      if (_price.text.trim().isEmpty && info.price != null) {
        _price.text = info.price!.toStringAsFixed(2);
      }
      if (_store.text.trim().isEmpty && info.store != null) _store.text = info.store!;
      if (info.imageUrl?.isNotEmpty ?? false) g.imageUrl = info.imageUrl;
      _addChoices(info.images);
    });
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(info == null
            ? 'No product found for $code'
            : 'Found: ${info.name}')));
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final giverPaper = state.paper(state.giver(g.giverId)?.paperId);
    const gap = SizedBox(height: 12);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _cancel();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.isNew ? 'New gift' : 'Edit gift'),
          actions: [
            TextButton(onPressed: _save, child: const Text('SAVE')),
          ],
        ),
        body: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Photos
              SizedBox(
                height: 96,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    if (g.imageUrl != null)
                      _PhotoTile(
                        onRemove: () => setState(() => g.imageUrl = null),
                        child: Image.network(g.imageUrl!,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => const Icon(Icons.broken_image)),
                      ),
                    for (final id in g.photoIds)
                      _PhotoTile(
                        onRemove: () => setState(() {
                          g.photoIds.remove(id);
                          _removedPhotos.add(id);
                        }),
                        child: StoredPhoto(id),
                      ),
                    InkWell(
                      onTap: _addPhoto,
                      child: Container(
                        width: 96,
                        decoration: BoxDecoration(
                          border: Border.all(color: Theme.of(context).dividerColor),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [Icon(Icons.add_a_photo), Text('Add photo')],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (_choices.length > 1) ...[
                const SizedBox(height: 8),
                Text('Pick a picture', style: Theme.of(context).textTheme.labelLarge),
                const SizedBox(height: 4),
                SizedBox(
                  height: 64,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      for (final url in _choices)
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: InkWell(
                            onTap: () => setState(() => g.imageUrl = url),
                            child: Container(
                              width: 64,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  width: 3,
                                  color: g.imageUrl == url
                                      ? Theme.of(context).colorScheme.primary
                                      : Colors.transparent,
                                ),
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(5),
                                child: Image.network(url,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) =>
                                        const Icon(Icons.broken_image_outlined)),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              gap,
              TextFormField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'Gift *'),
                textCapitalization: TextCapitalization.sentences,
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'What is the gift?' : null,
              ),
              gap,
              _RecipientPicker(
                people: state.people,
                selected: g.recipientIds,
                priceText: _price.text,
                onChanged: (ids) => setState(() => g.recipientIds = ids),
              ),
              gap,
              DropdownButtonFormField<String?>(
                isExpanded: true,
                initialValue: g.giverId,
                decoration: const InputDecoration(labelText: 'From'),
                items: [
                  const DropdownMenuItem(value: null, child: Text('Not decided')),
                  for (final gv in state.givers)
                    DropdownMenuItem(
                        value: gv.id,
                        child: Row(children: [
                          ColorDot(gv.color),
                          const SizedBox(width: 8),
                          Flexible(child: Text(gv.name, overflow: TextOverflow.ellipsis))
                        ])),
                ],
                onChanged: (v) => setState(() => g.giverId = v),
              ),
              gap,
              DropdownButtonFormField<GiftStatus>(
                isExpanded: true,
                initialValue: g.status,
                decoration: const InputDecoration(labelText: 'Status'),
                items: [
                  for (final s in GiftStatus.values)
                    DropdownMenuItem(value: s, child: StatusChip(s)),
                ],
                onChanged: (v) => setState(() => g.status = v ?? g.status),
              ),
              gap,
              Row(children: [
                Expanded(
                  child: TextFormField(
                    controller: _price,
                    decoration:
                        const InputDecoration(labelText: 'Price', prefixText: '\$ '),
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _store,
                    decoration: const InputDecoration(labelText: 'Store'),
                    textCapitalization: TextCapitalization.words,
                  ),
                ),
              ]),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Stocking stuffer'),
                value: g.stocking,
                onChanged: (v) => setState(() => g.stocking = v),
              ),
              TextFormField(
                controller: _location,
                decoration: const InputDecoration(
                    labelText: 'Hidden where?',
                    hintText: 'Garage, top shelf',
                    prefixIcon: Icon(Icons.location_on_outlined)),
              ),
              gap,
              DropdownButtonFormField<String?>(
                isExpanded: true,
                initialValue: g.paperId,
                decoration: const InputDecoration(labelText: 'Wrapping paper'),
                items: [
                  DropdownMenuItem(
                      value: null,
                      child: Text(
                          giverPaper == null
                              ? "Use giver's paper"
                              : "Use giver's paper (${giverPaper.name})",
                          overflow: TextOverflow.ellipsis)),
                  for (final w in state.papers)
                    DropdownMenuItem(
                        value: w.id,
                        child: Row(children: [
                          WrapSwatch(w, size: 20),
                          const SizedBox(width: 8),
                          Flexible(child: Text(w.name, overflow: TextOverflow.ellipsis))
                        ])),
                ],
                onChanged: (v) => setState(() => g.paperId = v),
              ),
              const Divider(height: 32),
              Row(children: [
                Expanded(
                  child: TextFormField(
                    controller: _link,
                    decoration: const InputDecoration(
                        labelText: 'Product link',
                        hintText: 'Paste an Amazon, Walmart… link',
                        prefixIcon: Icon(Icons.link)),
                    keyboardType: TextInputType.url,
                  ),
                ),
                _fetchingLink
                    ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2)))
                    : IconButton(
                        tooltip: 'Get info from link',
                        onPressed: _fetchLink,
                        icon: const Icon(Icons.download)),
              ]),
              gap,
              Row(children: [
                Expanded(
                  child: TextFormField(
                    controller: _upc,
                    decoration: const InputDecoration(labelText: 'Barcode (UPC)'),
                    keyboardType: TextInputType.number,
                  ),
                ),
                IconButton(
                    tooltip: 'Scan',
                    onPressed: _scanUpc,
                    icon: const Icon(Icons.qr_code_scanner)),
                _lookingUp
                    ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2)))
                    : IconButton(
                        tooltip: 'Look up',
                        onPressed: _lookup,
                        icon: const Icon(Icons.travel_explore)),
              ]),
              gap,
              TextFormField(
                controller: _brand,
                decoration: const InputDecoration(labelText: 'Brand'),
              ),
              gap,
              TextFormField(
                controller: _tracking,
                decoration: const InputDecoration(
                    labelText: 'Tracking number',
                    prefixIcon: Icon(Icons.local_shipping_outlined)),
              ),
              gap,
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.event),
                title: const Text('Return by'),
                subtitle:
                    Text(g.returnBy == null ? 'Not set' : dateFmt.format(g.returnBy!)),
                trailing: g.returnBy == null
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () => setState(() => g.returnBy = null)),
                onTap: () async {
                  final now = DateTime.now();
                  final d = await showDatePicker(
                    context: context,
                    initialDate: g.returnBy ?? now.add(const Duration(days: 30)),
                    firstDate: DateTime(now.year - 1),
                    lastDate: DateTime(now.year + 2),
                  );
                  if (d != null) setState(() => g.returnBy = d);
                },
              ),
              DropdownButtonFormField<int>(
                isExpanded: true,
                initialValue: g.year,
                decoration: const InputDecoration(labelText: 'Christmas'),
                items: [
                  for (final y in {...state.years, g.year, state.year + 1}.toList()
                    ..sort((a, b) => b.compareTo(a)))
                    DropdownMenuItem(value: y, child: Text('$y')),
                ],
                onChanged: (v) => setState(() => g.year = v ?? g.year),
              ),
              gap,
              TextFormField(
                controller: _notes,
                decoration: const InputDecoration(labelText: 'Notes'),
                maxLines: 3,
                textCapitalization: TextCapitalization.sentences,
              ),
              const SizedBox(height: 24),
              FilledButton(onPressed: _save, child: const Text('Save')),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}

class _PhotoTile extends StatelessWidget {
  const _PhotoTile({required this.child, required this.onRemove});
  final Widget child;
  final VoidCallback onRemove;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: Stack(children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(width: 96, height: 96, child: child),
          ),
          Positioned(
            right: 0,
            top: 0,
            child: IconButton.filledTonal(
              visualDensity: VisualDensity.compact,
              iconSize: 16,
              onPressed: onRemove,
              icon: const Icon(Icons.close),
            ),
          ),
        ]),
      );
}

/// "For": tap one kid, several (a shared gift), or Everyone.
class _RecipientPicker extends StatelessWidget {
  const _RecipientPicker({
    required this.people,
    required this.selected,
    required this.priceText,
    required this.onChanged,
  });
  final List<Person> people;
  final List<String> selected;
  final String priceText;
  final ValueChanged<List<String>> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final kids = people.where((p) => p.compare).map((p) => p.id).toList();
    final everyone = kids.length >= 2 && kids.every(selected.contains);
    final price = double.tryParse(priceText.replaceAll(RegExp(r'[^0-9.]'), ''));
    return InputDecorator(
      decoration: const InputDecoration(labelText: 'For'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (people.isEmpty)
          const Text('Add people on the People tab first.')
        else
          Wrap(spacing: 6, runSpacing: 0, children: [
            for (final p in people)
              FilterChip(
                avatar: ColorDot(p.color),
                label: Text(p.name),
                selected: selected.contains(p.id),
                onSelected: (on) => onChanged([
                  for (final q in people)
                    if (q.id == p.id ? on : selected.contains(q.id)) q.id
                ]),
              ),
            if (kids.length >= 2)
              ActionChip(
                avatar: Icon(everyone ? Icons.clear : Icons.group_add_outlined, size: 18),
                label: Text(everyone ? 'Clear' : 'Everyone'),
                onPressed: () => onChanged(everyone ? [] : List.of(kids)),
              ),
          ]),
        if (selected.length > 1)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Shared gift – the cost is split evenly'
              '${price == null ? '' : ': ${money(price / selected.length)} each'}.',
              style: theme.textTheme.bodySmall,
            ),
          ),
      ]),
    );
  }
}
