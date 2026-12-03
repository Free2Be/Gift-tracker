import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../services/upc_lookup.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';
import 'gift_detail_screen.dart';
import 'gift_edit_screen.dart';

/// Full-screen camera that returns the first product barcode it sees.
class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});

  static Future<String?> scan(BuildContext context) => Navigator.push<String>(
      context, MaterialPageRoute(builder: (_) => const ScanScreen()));

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  final _controller = MobileScannerController(
    formats: const [
      BarcodeFormat.upcA,
      BarcodeFormat.upcE,
      BarcodeFormat.ean13,
      BarcodeFormat.ean8,
      BarcodeFormat.code128,
    ],
  );
  bool _done = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _typeIt() async {
    final ctrl = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Type the barcode number'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(hintText: 'e.g. 012345678905'),
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, ctrl.text),
              child: const Text('Look up')),
        ],
      ),
    );
    if (code != null && code.trim().isNotEmpty && mounted) {
      _done = true;
      Navigator.pop(context, code.trim());
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('Scan barcode'),
          actions: [
            IconButton(
              tooltip: 'Flashlight',
              icon: const Icon(Icons.flashlight_on_outlined),
              onPressed: () => _controller.toggleTorch(),
            ),
          ],
        ),
        body: Stack(children: [
          MobileScanner(
            controller: _controller,
            onDetect: (capture) {
              if (_done) return;
              final code = capture.barcodes
                  .map((b) => b.rawValue)
                  .whereType<String>()
                  .firstOrNull;
              if (code == null) return;
              _done = true;
              Navigator.pop(context, code);
            },
          ),
          Center(
            child: Container(
              width: 280,
              height: 160,
              decoration: BoxDecoration(
                border: Border.all(color: Colors.white, width: 3),
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 32,
            child: FilledButton.tonalIcon(
              onPressed: _typeIt,
              icon: const Icon(Icons.keyboard),
              label: const Text('Type the number instead'),
            ),
          ),
        ]),
      );
}

/// Scan → if the gift is already tracked, show it (and its paper);
/// otherwise look the product up and open a pre-filled new gift.
Future<void> scanFlow(BuildContext context) async {
  final code = await ScanScreen.scan(context);
  if (code == null || !context.mounted) return;
  final state = context.read<AppState>();

  final existing = state.giftsWithUpc(code);
  if (existing.isNotEmpty) {
    final addAnother = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (context) => _AlreadyTrackedSheet(gifts: existing),
    );
    if (addAnother != true || !context.mounted) return;
  }

  final lookup = context.read<UpcLookup>();
  ProductInfo? info;
  if (context.mounted) {
    info = await showDialog<ProductInfo?>(
      context: context,
      barrierDismissible: false,
      builder: (context) => _LookupDialog(future: lookup.lookup(code)),
    );
  }
  if (!context.mounted) return;
  if (info == null) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Product not found — fill in the name yourself.')));
  }
  final gift = Gift(
    id: AppState.newId(),
    name: info?.name ?? '',
    year: state.year,
    upc: code,
    brand: info?.brand,
    imageUrl: (info?.imageUrl?.isEmpty ?? true) ? null : info!.imageUrl,
    price: info?.price,
    store: info?.store,
    status: GiftStatus.received,
  );
  await Navigator.push(context,
      MaterialPageRoute(
          builder: (_) => GiftEditScreen(
              gift: gift, isNew: true, imageChoices: info?.images ?? const [])));
}

class _LookupDialog extends StatefulWidget {
  const _LookupDialog({required this.future});
  final Future<ProductInfo?> future;
  @override
  State<_LookupDialog> createState() => _LookupDialogState();
}

class _LookupDialogState extends State<_LookupDialog> {
  @override
  void initState() {
    super.initState();
    widget.future.then((v) {
      if (mounted) Navigator.pop(context, v);
    });
  }

  @override
  Widget build(BuildContext context) => const AlertDialog(
        content: Row(children: [
          CircularProgressIndicator(),
          SizedBox(width: 20),
          Expanded(child: Text('Looking up product…')),
        ]),
      );
}

class _AlreadyTrackedSheet extends StatelessWidget {
  const _AlreadyTrackedSheet({required this.gifts});
  final List<Gift> gifts;
  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Already in your list',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            for (final g in gifts) ...[
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: GiftThumb(g),
                title: Text(g.name),
                subtitle: Text(
                    'For ${state.recipientLabel(g, none: 'nobody yet')} · ${g.status.label}'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Navigator.pop(context);
                  Navigator.push(context,
                      MaterialPageRoute(builder: (_) => GiftDetailScreen(giftId: g.id)));
                },
              ),
              WrapBanner(wrap: state.wrapFor(g), giver: state.giver(g.giverId)),
              const SizedBox(height: 12),
            ],
            OutlinedButton.icon(
              onPressed: () => Navigator.pop(context, true),
              icon: const Icon(Icons.add),
              label: const Text("It's another one – add it"),
            ),
          ],
        ),
      ),
    );
  }
}
