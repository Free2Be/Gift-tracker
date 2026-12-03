import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../services/link_import.dart';
import '../services/upc_lookup.dart';
import '../state/app_state.dart';
import 'gift_detail_screen.dart';
import 'gift_edit_screen.dart';

/// Shared/pasted link → product info → pre-filled new gift.
Future<void> importLinkFlow(BuildContext context, String text,
    {String? subject}) async {
  final state = context.read<AppState>();
  final importer = context.read<LinkImporter>();
  final url = LinkImporter.findUrl(text);

  // Already tracking this exact product page?
  if (url != null) {
    final clean = LinkImporter.cleanUrl(Uri.parse(url)).toString();
    final existing =
        state.gifts.where((g) => g.link == clean || g.link == url).firstOrNull;
    if (existing != null) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('That one is already in your list.')));
      await Navigator.push(context,
          MaterialPageRoute(builder: (_) => GiftDetailScreen(giftId: existing.id)));
      return;
    }
  }

  final info = await showDialog<ProductInfo?>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _FetchDialog(future: importer.import(text, subject: subject)),
  );
  if (!context.mounted) return;
  if (info == null) {
    ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Couldn't find a link in what was shared.")));
    return;
  }
  if (info.source != 'store page') {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text("The store didn't share details – check the name and add "
            'the price.')));
  }
  await Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => GiftEditScreen(
        isNew: true,
        imageChoices: info.images,
        gift: Gift(
          id: AppState.newId(),
          name: info.name,
          year: state.year,
          link: info.url,
          imageUrl: info.imageUrl,
          price: info.price,
          store: info.store,
          brand: info.brand,
          upc: info.upc,
          status: GiftStatus.idea,
        ),
      ),
    ),
  );
}

/// Reads a link from the clipboard and imports it.
Future<void> importFromClipboard(BuildContext context) async {
  final data = await Clipboard.getData(Clipboard.kTextPlain);
  if (!context.mounted) return;
  final text = data?.text ?? '';
  if (LinkImporter.findUrl(text) == null) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Copy a product link first (or use Share → Gift Tracker '
            'from the store app).')));
    return;
  }
  await importLinkFlow(context, text);
}

class _FetchDialog extends StatefulWidget {
  const _FetchDialog({required this.future});
  final Future<ProductInfo?> future;
  @override
  State<_FetchDialog> createState() => _FetchDialogState();
}

class _FetchDialogState extends State<_FetchDialog> {
  @override
  void initState() {
    super.initState();
    widget.future.then((v) {
      if (mounted) Navigator.pop(context, v);
    }, onError: (_) {
      if (mounted) Navigator.pop(context);
    });
  }

  @override
  Widget build(BuildContext context) => const AlertDialog(
        content: Row(children: [
          CircularProgressIndicator(),
          SizedBox(width: 20),
          Expanded(child: Text('Getting product info…')),
        ]),
      );
}
