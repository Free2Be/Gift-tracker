/// Data models for the gift tracker.
///
/// Every model converts to and from a plain `Map<String, dynamic>` so the same
/// shape can be stored in the local JSON file or in Cloud Firestore.
library;

enum GiftStatus {
  idea('Idea'),
  ordered('Ordered'),
  shipped('Shipped'),
  received('Received'),
  wrapped('Wrapped'),
  underTree('Under the tree'),
  opened('Opened');

  const GiftStatus(this.label);
  final String label;

  /// True once money has been spent (anything past "idea").
  bool get isPurchased => this != GiftStatus.idea;

  /// True once the gift is physically in the house.
  bool get isInHand => index >= GiftStatus.received.index;

  GiftStatus? get next =>
      index + 1 < GiftStatus.values.length ? GiftStatus.values[index + 1] : null;

  static GiftStatus fromName(String? name) => GiftStatus.values.firstWhere(
        (s) => s.name == name,
        orElse: () => GiftStatus.idea,
      );
}

String? _str(Object? v) => v is String && v.isNotEmpty ? v : null;
double? _num(Object? v) => v is num ? v.toDouble() : null;
int _int(Object? v, int fallback) => v is num ? v.toInt() : fallback;
bool _bool(Object? v) => v == true;
List<String> _strList(Object? v) =>
    v is List ? v.whereType<String>().toList() : <String>[];

/// Someone who receives gifts (a kid, a cousin, a teacher...).
class Person {
  Person({
    required this.id,
    required this.name,
    this.color = 0xFF2E7D32,
    Map<String, double>? budgets,
    this.notes,
    this.compare = true,
  }) : budgets = budgets ?? {};

  final String id;
  String name;
  int color;

  /// Budget per year, keyed by the year as a string (e.g. "2026").
  Map<String, double> budgets;
  String? notes;

  /// Included in the side-by-side kids comparison (off for e.g. teachers).
  bool compare;

  double? budgetFor(int year) => budgets['$year'];

  Map<String, dynamic> toMap() => {
        'name': name,
        'color': color,
        'budgets': budgets,
        'notes': notes,
        'compare': compare,
      };

  factory Person.fromMap(String id, Map<String, dynamic> m) => Person(
        id: id,
        name: _str(m['name']) ?? 'Unnamed',
        color: _int(m['color'], 0xFF2E7D32),
        budgets: (m['budgets'] is Map)
            ? {
                for (final e in (m['budgets'] as Map).entries)
                  if (e.value is num) '${e.key}': (e.value as num).toDouble()
              }
            : {},
        notes: _str(m['notes']),
        compare: m['compare'] != false,
      );
}

/// Who the gift is "from": Santa, Mom & Dad, Grandma...
class Giver {
  Giver({
    required this.id,
    required this.name,
    this.color = 0xFFC62828,
    this.paperId,
    this.notes,
  });

  final String id;
  String name;
  int color;

  /// The wrapping paper this giver always uses.
  String? paperId;
  String? notes;

  Map<String, dynamic> toMap() => {
        'name': name,
        'color': color,
        'paperId': paperId,
        'notes': notes,
      };

  factory Giver.fromMap(String id, Map<String, dynamic> m) => Giver(
        id: id,
        name: _str(m['name']) ?? 'Unnamed',
        color: _int(m['color'], 0xFFC62828),
        paperId: _str(m['paperId']),
        notes: _str(m['notes']),
      );
}

/// A wrapping paper / ribbon / tag combination.
class Paper {
  Paper({
    required this.id,
    required this.name,
    this.color = 0xFF1565C0,
    this.ribbon,
    this.tag,
    this.notes,
    this.photoId,
    this.runningLow = false,
  });

  final String id;
  String name;

  /// Fallback swatch color when there is no photo.
  int color;
  String? ribbon;

  /// Tag style, e.g. "No handwriting – printed tag".
  String? tag;
  String? notes;
  String? photoId;
  bool runningLow;

  Map<String, dynamic> toMap() => {
        'name': name,
        'color': color,
        'ribbon': ribbon,
        'tag': tag,
        'notes': notes,
        'photoId': photoId,
        'runningLow': runningLow,
      };

  factory Paper.fromMap(String id, Map<String, dynamic> m) => Paper(
        id: id,
        name: _str(m['name']) ?? 'Unnamed paper',
        color: _int(m['color'], 0xFF1565C0),
        ribbon: _str(m['ribbon']),
        tag: _str(m['tag']),
        notes: _str(m['notes']),
        photoId: _str(m['photoId']),
        runningLow: _bool(m['runningLow']),
      );
}

class Gift {
  Gift({
    required this.id,
    required this.name,
    required this.year,
    List<String>? recipientIds,

    /// Shorthand for a gift with one recipient.
    String? recipientId,
    this.giverId,
    this.price,
    this.store,
    this.status = GiftStatus.idea,
    List<String>? photoIds,
    this.imageUrl,
    this.upc,
    this.brand,
    this.link,
    this.notes,
    this.location,
    this.paperId,
    this.stocking = false,
    this.trackingNumber,
    this.returnBy,
    this.thanked = false,
    DateTime? createdAt,
    DateTime? updatedAt,
  })  : recipientIds =
            recipientIds ?? [?recipientId],
        photoIds = photoIds ?? [],
        createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now();

  final String id;
  String name;

  /// The Christmas this gift belongs to.
  int year;

  /// Who it's for. More than one means a shared gift ("for both kids"); its
  /// price is split evenly between them in the per-kid totals.
  List<String> recipientIds;
  String? giverId;
  double? price;
  String? store;
  GiftStatus status;

  /// Photos taken in the app (stored through the repository).
  List<String> photoIds;

  /// Product image URL from the UPC lookup.
  String? imageUrl;
  String? upc;
  String? brand;

  /// Product page (from a shared or pasted link).
  String? link;
  String? notes;

  /// Where it's hidden ("garage, top shelf").
  String? location;

  /// Overrides the giver's paper for this one gift.
  String? paperId;
  bool stocking;
  String? trackingNumber;
  DateTime? returnBy;
  bool thanked;
  DateTime createdAt;
  DateTime updatedAt;

  Map<String, dynamic> toMap() => {
        'name': name,
        'year': year,
        'recipientIds': recipientIds,
        // Kept for older versions of the app that read a single recipient.
        'recipientId': recipientIds.isEmpty ? null : recipientIds.first,
        'giverId': giverId,
        'price': price,
        'store': store,
        'status': status.name,
        'photoIds': photoIds,
        'imageUrl': imageUrl,
        'upc': upc,
        'brand': brand,
        'link': link,
        'notes': notes,
        'location': location,
        'paperId': paperId,
        'stocking': stocking,
        'trackingNumber': trackingNumber,
        'returnBy': returnBy?.millisecondsSinceEpoch,
        'thanked': thanked,
        'createdAt': createdAt.millisecondsSinceEpoch,
        'updatedAt': updatedAt.millisecondsSinceEpoch,
      };

  factory Gift.fromMap(String id, Map<String, dynamic> m) {
    DateTime? date(Object? v) =>
        v is num ? DateTime.fromMillisecondsSinceEpoch(v.toInt()) : null;
    return Gift(
      id: id,
      name: _str(m['name']) ?? 'Unnamed gift',
      year: _int(m['year'], DateTime.now().year),
      recipientIds: m['recipientIds'] is List
          ? _strList(m['recipientIds'])
          : [if (_str(m['recipientId']) != null) _str(m['recipientId'])!],
      giverId: _str(m['giverId']),
      price: _num(m['price']),
      store: _str(m['store']),
      status: GiftStatus.fromName(m['status'] as String?),
      photoIds: _strList(m['photoIds']),
      imageUrl: _str(m['imageUrl']),
      upc: _str(m['upc']),
      brand: _str(m['brand']),
      link: _str(m['link']),
      notes: _str(m['notes']),
      location: _str(m['location']),
      paperId: _str(m['paperId']),
      stocking: _bool(m['stocking']),
      trackingNumber: _str(m['trackingNumber']),
      returnBy: date(m['returnBy']),
      thanked: _bool(m['thanked']),
      createdAt: date(m['createdAt']),
      updatedAt: date(m['updatedAt']),
    );
  }

  bool get isShared => recipientIds.length > 1;
  bool isFor(String personId) => recipientIds.contains(personId);

  Gift copy() => Gift.fromMap(id, toMap());
}

/// The "Christmas year" a date belongs to. January and February still count
/// as last Christmas (returns, thank-you notes).
int christmasYearFor(DateTime d) => d.month <= 2 ? d.year - 1 : d.year;
