import 'dart:convert';

import 'package:http/http.dart' as http;

class ProductInfo {
  ProductInfo({
    required this.name,
    this.brand,
    this.imageUrl,
    this.price,
    this.store,
    this.source,
    this.upc,
    this.url,
    this.images = const [],
  });

  final String name;
  final String? brand;
  final String? imageUrl;

  /// A typical price, if the source knows one.
  final double? price;
  final String? store;
  final String? source;

  /// Barcode, when a store page lists one.
  final String? upc;

  /// Product page link.
  final String? url;

  /// Every picture found, best first ([imageUrl] is the first).
  final List<String> images;
}

/// Looks up a barcode in free product databases:
///  1. UPCitemdb (general merchandise; free tier allows ~100 lookups a day)
///  2. Open Products Facts / Open Food Facts (fallbacks)
class UpcLookup {
  UpcLookup({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  static const _timeout = Duration(seconds: 8);

  Future<ProductInfo?> lookup(String code) async {
    code = code.trim();
    if (code.isEmpty) return null;
    for (final source in [_upcItemDb, _openFacts]) {
      try {
        final info = await source(code);
        if (info != null) return info;
      } catch (_) {
        // Try the next source.
      }
    }
    return null;
  }

  Future<ProductInfo?> _upcItemDb(String code) async {
    final res = await _client
        .get(Uri.https('api.upcitemdb.com', '/prod/trial/lookup', {'upc': code}))
        .timeout(_timeout);
    if (res.statusCode != 200) return null;
    return parseUpcItemDb(jsonDecode(res.body));
  }

  Future<ProductInfo?> _openFacts(String code) async {
    for (final host in ['world.openproductsfacts.org', 'world.openfoodfacts.org']) {
      final res = await _client
          .get(Uri.https(host, '/api/v2/product/$code.json'))
          .timeout(_timeout);
      if (res.statusCode != 200) continue;
      final info = parseOpenFacts(jsonDecode(res.body), host);
      if (info != null) return info;
    }
    return null;
  }

  static ProductInfo? parseUpcItemDb(Object? json) {
    if (json is! Map) return null;
    final items = json['items'];
    if (items is! List || items.isEmpty) return null;
    final item = items.first as Map;
    final title = (item['title'] as String?)?.trim();
    if (title == null || title.isEmpty) return null;

    final images = (item['images'] as List?)?.whereType<String>().toList() ?? [];
    final offers = (item['offers'] as List?)?.whereType<Map>().toList() ?? [];
    final prices = offers
        .map((o) => o['price'])
        .whereType<num>()
        .where((p) => p > 0)
        .map((p) => p.toDouble())
        .toList()
      ..sort();
    double? price = prices.isEmpty ? null : prices[prices.length ~/ 2];
    if (price == null) {
      final low = item['lowest_recorded_price'];
      if (low is num && low > 0) price = low.toDouble();
    }
    String? store;
    if (offers.isNotEmpty) store = offers.first['merchant'] as String?;

    final brand = (item['brand'] as String?)?.trim();
    final https = images.where((u) => u.startsWith('https://')).toList();
    return ProductInfo(
      images: https.isNotEmpty ? https : images,
      name: title,
      brand: brand == null || brand.isEmpty ? null : brand,
      imageUrl: images.firstWhere((u) => u.startsWith('https://'),
          orElse: () => images.isEmpty ? '' : images.first),
      price: price,
      store: store,
      source: 'UPCitemdb',
    );
  }

  static ProductInfo? parseOpenFacts(Object? json, String source) {
    if (json is! Map || json['status'] != 1) return null;
    final p = json['product'];
    if (p is! Map) return null;
    final name = ((p['product_name'] ?? p['generic_name']) as String?)?.trim();
    if (name == null || name.isEmpty) return null;
    final brands = (p['brands'] as String?)?.split(',').first.trim();
    return ProductInfo(
      name: name,
      brand: brands == null || brands.isEmpty ? null : brands,
      imageUrl: p['image_front_url'] as String? ?? p['image_url'] as String?,
      source: source,
    );
  }
}
