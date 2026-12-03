import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/models.dart';
import '../services/tracking.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';
import 'gift_edit_screen.dart';

class GiftDetailScreen extends StatelessWidget {
  const GiftDetailScreen({super.key, required this.giftId});
  final String giftId;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final g = state.allGifts.where((x) => x.id == giftId).firstOrNull;
    if (g == null) {
      return Scaffold(
          appBar: AppBar(), body: const Center(child: Text('Gift was deleted.')));
    }
    final recipients = state.recipientsOf(g);
    final giver = state.giver(g.giverId);
    final theme = Theme.of(context);
    final next = g.status.next;

    Widget row(IconData icon, String label, String? value, {VoidCallback? onTap}) =>
        value == null
            ? const SizedBox.shrink()
            : ListTile(
                dense: true,
                leading: Icon(icon),
                title: Text(label),
                subtitle: Text(value, style: theme.textTheme.bodyLarge),
                trailing: onTap == null ? null : const Icon(Icons.open_in_new),
                onTap: onTap,
              );

    final images = <Widget>[
      if (g.imageUrl != null)
        Image.network(g.imageUrl!,
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => const Icon(Icons.broken_image, size: 48)),
      for (final id in g.photoIds) StoredPhoto(id, fit: BoxFit.contain),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(g.name),
        actions: [
          IconButton(
            tooltip: 'Edit',
            icon: const Icon(Icons.edit),
            onPressed: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => GiftEditScreen(gift: g))),
          ),
          IconButton(
            tooltip: 'Delete',
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              if (await confirm(context, 'Delete gift?', 'Remove "${g.name}"?')) {
                await state.deleteGift(g);
                if (context.mounted) Navigator.pop(context);
              }
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          if (images.isNotEmpty)
            SizedBox(
              height: 240,
              child: PageView(
                children: [
                  for (final img in images)
                    Padding(padding: const EdgeInsets.all(8), child: img),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(g.name, style: theme.textTheme.headlineSmall),
                if (g.brand != null) Text(g.brand!, style: theme.textTheme.bodyMedium),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 6, children: [
                  if (recipients.isEmpty)
                    const Chip(label: Text('For nobody yet'))
                  else if (g.isShared)
                    Chip(
                      avatar: const Icon(Icons.group_outlined, size: 18),
                      label: Text('Shared: ${state.recipientLabel(g)}'
                          '${g.price == null ? '' : ' · ${money(g.price! / g.recipientIds.length)} each'}'),
                    )
                  else
                    Chip(
                      avatar: ColorDot(recipients.first.color),
                      label: Text('For ${recipients.first.name}'),
                    ),
                  GiverChip(giver),
                  if (g.stocking) const Chip(label: Text('Stocking stuffer')),
                ]),
                const SizedBox(height: 12),
                WrapBanner(wrap: state.wrapFor(g), giver: giver),
                const SizedBox(height: 12),
                Text('Status', style: theme.textTheme.titleSmall),
                const SizedBox(height: 4),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(children: [
                    for (final s in GiftStatus.values)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          avatar: Icon(statusIcon(s), size: 16),
                          label: Text(s.label),
                          selected: g.status == s,
                          onSelected: (_) => state.setStatus(g, s),
                        ),
                      ),
                  ]),
                ),
                if (next != null) ...[
                  const SizedBox(height: 8),
                  FilledButton.icon(
                    onPressed: () => state.setStatus(g, next),
                    icon: Icon(statusIcon(next)),
                    label: Text('Mark as ${next.label.toLowerCase()}'),
                  ),
                ],
              ],
            ),
          ),
          const Divider(height: 24),
          row(Icons.attach_money, 'Price', g.price == null ? null : money(g.price)),
          row(Icons.store_outlined, 'Store', g.store),
          if (g.link != null)
            row(Icons.link, 'Product page', Uri.tryParse(g.link!)?.host ?? g.link,
                onTap: () => launchUrl(Uri.parse(g.link!),
                    mode: LaunchMode.externalApplication)),
          row(Icons.location_on_outlined, 'Hidden', g.location),
          if (g.trackingNumber != null)
            Builder(builder: (context) {
              final link = trackingLink(g.trackingNumber!);
              return row(Icons.local_shipping_outlined, 'Tracking (${link.carrier})',
                  g.trackingNumber,
                  onTap: () => launchUrl(link.url, mode: LaunchMode.externalApplication));
            }),
          row(Icons.event, 'Return by',
              g.returnBy == null ? null : dateFmt.format(g.returnBy!)),
          row(Icons.qr_code, 'Barcode', g.upc),
          row(Icons.notes, 'Notes', g.notes),
          row(Icons.calendar_today, 'Christmas', '${g.year}'),
          if (g.status == GiftStatus.opened)
            SwitchListTile(
              secondary: const Icon(Icons.mail_outline),
              title: const Text('Thank-you sent'),
              value: g.thanked,
              onChanged: (v) => state.saveGift(g.copy()..thanked = v),
            ),
        ],
      ),
    );
  }
}
