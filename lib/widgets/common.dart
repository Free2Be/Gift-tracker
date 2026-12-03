import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../state/app_state.dart';

final _money = NumberFormat.simpleCurrency(locale: 'en_US');
String money(num? v) => v == null ? '—' : _money.format(v);

final dateFmt = DateFormat.yMMMd();

/// Colors offered for people, givers and papers.
const palette = <int>[
  0xFFC62828, 0xFFAD1457, 0xFF6A1B9A, 0xFF283593, 0xFF1565C0, 0xFF00838F,
  0xFF2E7D32, 0xFF9E9D24, 0xFFF9A825, 0xFFEF6C00, 0xFF6D4C41, 0xFF546E7A,
];

class ColorDot extends StatelessWidget {
  const ColorDot(this.color, {super.key, this.size = 14});
  final int color;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: Color(color), shape: BoxShape.circle),
      );
}

class ColorPicker extends StatelessWidget {
  const ColorPicker({super.key, required this.value, required this.onChanged});
  final int value;
  final ValueChanged<int> onChanged;
  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final c in palette)
            InkWell(
              customBorder: const CircleBorder(),
              onTap: () => onChanged(c),
              child: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: Color(c),
                  shape: BoxShape.circle,
                  border: Border.all(
                      width: 3,
                      color: c == value
                          ? Theme.of(context).colorScheme.onSurface
                          : Colors.transparent),
                ),
              ),
            ),
        ],
      );
}

/// A small label showing who a gift is from.
class GiverChip extends StatelessWidget {
  const GiverChip(this.giver, {super.key});
  final Giver? giver;
  @override
  Widget build(BuildContext context) {
    final g = giver;
    final color = Color(g?.color ?? 0xFF9E9E9E);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.6)),
      ),
      child: Text(g == null ? 'No giver' : 'From ${g.name}',
          style: TextStyle(fontSize: 12, color: color, fontWeight: FontWeight.w600)),
    );
  }
}

Color statusColor(GiftStatus s) => switch (s) {
      GiftStatus.idea => const Color(0xFF9E9E9E),
      GiftStatus.ordered => const Color(0xFF1565C0),
      GiftStatus.shipped => const Color(0xFF6A1B9A),
      GiftStatus.received => const Color(0xFFEF6C00),
      GiftStatus.wrapped => const Color(0xFF2E7D32),
      GiftStatus.underTree => const Color(0xFF00695C),
      GiftStatus.opened => const Color(0xFFC62828),
    };

IconData statusIcon(GiftStatus s) => switch (s) {
      GiftStatus.idea => Icons.lightbulb_outline,
      GiftStatus.ordered => Icons.shopping_cart_outlined,
      GiftStatus.shipped => Icons.local_shipping_outlined,
      GiftStatus.received => Icons.inventory_2_outlined,
      GiftStatus.wrapped => Icons.card_giftcard,
      GiftStatus.underTree => Icons.park_outlined,
      GiftStatus.opened => Icons.celebration_outlined,
    };

class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key});
  final GiftStatus status;
  @override
  Widget build(BuildContext context) {
    final c = statusColor(status);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(statusIcon(status), size: 14, color: c),
      const SizedBox(width: 3),
      Text(status.label,
          style: TextStyle(fontSize: 12, color: c, fontWeight: FontWeight.w600)),
    ]);
  }
}

/// Shows a photo stored through the repository.
class StoredPhoto extends StatefulWidget {
  const StoredPhoto(this.photoId,
      {super.key, this.fit = BoxFit.cover, this.width, this.height});
  final String photoId;
  final BoxFit fit;
  final double? width;
  final double? height;
  @override
  State<StoredPhoto> createState() => _StoredPhotoState();
}

class _StoredPhotoState extends State<StoredPhoto> {
  late Future<Uint8List?> _bytes;
  @override
  void initState() {
    super.initState();
    _bytes = context.read<AppState>().photo(widget.photoId);
  }

  @override
  void didUpdateWidget(StoredPhoto old) {
    super.didUpdateWidget(old);
    if (old.photoId != widget.photoId) {
      _bytes = context.read<AppState>().photo(widget.photoId);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _bytes,
        builder: (context, snap) {
          final b = snap.data;
          if (b == null) {
            return SizedBox(
              width: widget.width,
              height: widget.height,
              child: snap.connectionState == ConnectionState.done
                  ? const Icon(Icons.broken_image_outlined)
                  : const Center(
                      child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2))),
            );
          }
          return Image.memory(b,
              fit: widget.fit, width: widget.width, height: widget.height);
        },
      );
}

/// Square thumbnail for a gift: first photo, else product image, else icon.
class GiftThumb extends StatelessWidget {
  const GiftThumb(this.gift, {super.key, this.size = 52});
  final Gift gift;
  final double size;
  @override
  Widget build(BuildContext context) {
    Widget child;
    if (gift.photoIds.isNotEmpty) {
      child = StoredPhoto(gift.photoIds.first, width: size, height: size);
    } else if (gift.imageUrl != null) {
      child = Image.network(gift.imageUrl!,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => _icon(context));
    } else {
      child = _icon(context);
    }
    return ClipRRect(borderRadius: BorderRadius.circular(8), child: child);
  }

  Widget _icon(BuildContext context) => Container(
        width: size,
        height: size,
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: Icon(gift.stocking ? Icons.checkroom : Icons.redeem,
            color: Theme.of(context).colorScheme.onSurfaceVariant),
      );
}

/// A swatch of wrapping paper: its photo, or its color.
class WrapSwatch extends StatelessWidget {
  const WrapSwatch(this.wrap, {super.key, this.size = 40});
  final Paper? wrap;
  final double size;
  @override
  Widget build(BuildContext context) {
    final w = wrap;
    return ClipRRect(
      borderRadius: BorderRadius.circular(size / 5),
      child: w?.photoId != null
          ? StoredPhoto(w!.photoId!, width: size, height: size)
          : Container(
              width: size,
              height: size,
              color: w == null ? Colors.grey.shade300 : Color(w.color),
              child: w == null
                  ? Icon(Icons.help_outline, size: size * 0.6, color: Colors.grey)
                  : null,
            ),
    );
  }
}

/// The big "Wrap in: ..." banner.
class WrapBanner extends StatelessWidget {
  const WrapBanner({super.key, required this.wrap, this.giver});
  final Paper? wrap;
  final Giver? giver;
  @override
  Widget build(BuildContext context) {
    final w = wrap;
    final theme = Theme.of(context);
    final color = w == null ? Colors.grey : Color(w.color);
    return Card(
      color: color.withValues(alpha: 0.12),
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: color, width: 2)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(children: [
          WrapSwatch(w, size: 72),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('WRAP IN', style: theme.textTheme.labelMedium),
                Text(w?.name ?? 'No paper set',
                    style: theme.textTheme.headlineSmall
                        ?.copyWith(fontWeight: FontWeight.bold)),
                if (w == null && giver != null)
                  Text('Pick a paper for ${giver!.name} under Wrapping.',
                      style: theme.textTheme.bodySmall),
                if (w == null && giver == null)
                  Text('Set who this is from to see the paper.',
                      style: theme.textTheme.bodySmall),
                if (w?.ribbon != null) Text('Ribbon: ${w!.ribbon}'),
                if (w?.tag != null) Text('Tag: ${w!.tag}'),
                if (w?.runningLow == true)
                  Text('Running low on this paper!',
                      style: TextStyle(
                          color: theme.colorScheme.error,
                          fontWeight: FontWeight.bold)),
              ],
            ),
          ),
        ]),
      ),
    );
  }
}

/// Asks camera or gallery, returns a compressed JPEG.
Future<Uint8List?> pickPhoto(BuildContext context) async {
  final source = await showModalBottomSheet<ImageSource>(
    context: context,
    builder: (context) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(
          leading: const Icon(Icons.photo_camera),
          title: const Text('Take a photo'),
          onTap: () => Navigator.pop(context, ImageSource.camera),
        ),
        ListTile(
          leading: const Icon(Icons.photo_library),
          title: const Text('Choose from gallery'),
          onTap: () => Navigator.pop(context, ImageSource.gallery),
        ),
      ]),
    ),
  );
  if (source == null) return null;
  final file = await ImagePicker()
      .pickImage(source: source, maxWidth: 1200, maxHeight: 1200, imageQuality: 70);
  return file?.readAsBytes();
}

Future<bool> confirm(BuildContext context, String title, String body,
    {String action = 'Delete'}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel')),
        FilledButton(
            onPressed: () => Navigator.pop(context, true), child: Text(action)),
      ],
    ),
  );
  return ok ?? false;
}

class EmptyState extends StatelessWidget {
  const EmptyState(
      {super.key, required this.icon, required this.title, this.body, this.action});
  final IconData icon;
  final String title;
  final String? body;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 64, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 12),
            Text(title,
                style: Theme.of(context).textTheme.titleLarge,
                textAlign: TextAlign.center),
            if (body != null) ...[
              const SizedBox(height: 8),
              Text(body!, textAlign: TextAlign.center),
            ],
            if (action != null) ...[const SizedBox(height: 16), action!],
          ]),
        ),
      );
}
