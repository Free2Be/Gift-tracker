import 'dart:convert';

import 'package:http/http.dart' as http;

import 'upc_lookup.dart';

/// Turns a shared or pasted store link (Amazon, Walmart, Target...) into
/// product info.
///
/// Reads the page's structured product data (JSON-LD and Open Graph tags, the
/// same data used for link previews). Stores sometimes block automated
/// requests, so it falls back to the product name in the link itself or in
/// the text that was shared along with it.
class LinkImporter {
  LinkImporter({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  static const _timeout = Duration(seconds: 10);
  static const _userAgent =
      'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36';

  /// First http(s) link in [text], or null.
  static String? findUrl(String text) =>
      RegExp(r'''https?://[^\s<>"']+''').firstMatch(text)?.group(0)
          ?.replaceFirst(RegExp(r'[).,!?]+$'), '');

  /// Imports from shared text (which may hold a title plus a link) or a bare
  /// link. Returns null only when there is no link and no usable text.
  Future<ProductInfo?> import(String sharedText, {String? subject}) async {
    final url = findUrl(sharedText);
    final hint = titleHint(sharedText, url) ?? titleHint(subject ?? '', null);
    if (url == null) {
      return hint == null ? null : ProductInfo(name: hint, source: 'shared text');
    }

    var finalUrl = Uri.tryParse(url);
    PageInfo? page;
    try {
      final res = await _fetch(Uri.parse(url));
      finalUrl = res.url;
      if (res.status == 200) page = parsePage(res.body);
    } catch (_) {
      // Offline or blocked: fall back to the link and shared text.
    }

    // Blocked or bare page: ask a link-preview service, which loads the page
    // in a real browser.
    if (page == null || page.name == null || page.images.isEmpty) {
      final preview = await _microlink(finalUrl ?? Uri.parse(url));
      if (preview != null) {
        page ??= PageInfo();
        page.name ??= preview.name;
        page.price ??= preview.price;
        for (final img in preview.images) {
          if (!page.images.contains(img)) page.images.add(img);
        }
      }
    }

    // Amazon: its product picture can be built from the product number.
    if (finalUrl != null && (page?.images.isEmpty ?? true)) {
      final img = await _amazonImage(finalUrl);
      if (img != null) (page ??= PageInfo()).images.add(img);
    }

    final store = finalUrl == null ? null : storeName(finalUrl);
    final name = page?.name ??
        hint ??
        (finalUrl == null ? null : nameFromUrl(finalUrl)) ??
        (store == null ? 'Gift from link' : 'Gift from $store');
    final images = page?.images ?? const <String>[];
    return ProductInfo(
      name: name,
      brand: page?.brand,
      imageUrl: images.isEmpty ? null : images.first,
      images: images,
      price: page?.price,
      store: store,
      upc: page?.gtin,
      url: cleanUrl(finalUrl ?? Uri.parse(url)).toString(),
      source: page?.name != null ? 'store page' : 'link',
    );
  }

  Future<PageInfo?> _microlink(Uri page) async {
    try {
      final res = await _client
          .get(Uri.https('api.microlink.io', '/', {'url': page.toString()}))
          .timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) return null;
      return parseMicrolink(jsonDecode(res.body));
    } catch (_) {
      return null;
    }
  }

  Future<String?> _amazonImage(Uri page) async {
    final asin = amazonAsin(page);
    if (asin == null) return null;
    final img =
        'https://images-na.ssl-images-amazon.com/images/P/$asin.01._SCLZZZZZZZ_.jpg';
    try {
      final res = await _client
          .get(Uri.parse(img), headers: {'User-Agent': _userAgent}).timeout(_timeout);
      // A missing picture comes back as a tiny placeholder GIF.
      final type = res.headers['content-type'] ?? '';
      if (res.statusCode == 200 &&
          type.startsWith('image/') &&
          res.bodyBytes.length > 1000) {
        return img;
      }
    } catch (_) {}
    return null;
  }

  /// Amazon's 10-character product number (ASIN) from a product link.
  static String? amazonAsin(Uri u) {
    if (storeName(u) != 'Amazon') return null;
    return RegExp(r'/(?:dp|gp/product|gp/aw/d|d)/([A-Z0-9]{10})(?:[/?]|$)')
        .firstMatch('${u.path}/')
        ?.group(1);
  }

  static PageInfo? parseMicrolink(Object? json) {
    if (json is! Map || json['status'] != 'success') return null;
    final data = json['data'];
    if (data is! Map) return null;
    final info = PageInfo()..name = _cleanTitle(_text(data['title']));
    final img = data['image'];
    final url = img is Map ? img['url'] : null;
    if (url is String && url.startsWith('http')) info.images.add(url);
    return info.isEmpty ? null : info;
  }

  /// GETs [uri], following redirects by hand so the final address is known
  /// even if the last page refuses us.
  Future<({int status, String body, Uri url})> _fetch(Uri uri) async {
    var current = uri;
    for (var hop = 0; hop < 6; hop++) {
      final req = http.Request('GET', current)
        ..followRedirects = false
        ..headers.addAll({
          'User-Agent': _userAgent,
          'Accept': 'text/html,application/xhtml+xml',
          'Accept-Language': 'en-US,en;q=0.9',
        });
      final res = await http.Response.fromStream(
          await _client.send(req).timeout(_timeout));
      final location = res.headers['location'];
      if (res.statusCode >= 300 && res.statusCode < 400 && location != null) {
        current = current.resolve(location);
        continue;
      }
      return (status: res.statusCode, body: res.body, url: current);
    }
    return (status: 0, body: '', url: current);
  }

  // ---- Parsing (static so it can be unit-tested) ------------------------

  /// Pulls product details out of a store page's HTML.
  static PageInfo? parsePage(String html) {
    final info = PageInfo();
    void addImage(String? url) {
      if (url == null) return;
      url = decodeEntities(url.trim());
      if (url.startsWith('//')) url = 'https:$url';
      if (!url.startsWith('http') || info.images.contains(url)) return;
      if (info.images.length < 12) info.images.add(url);
    }

    for (final product in _jsonLdProducts(html)) {
      info.name ??= _text(product['name']);
      _images(product['image']).forEach(addImage);
      info.brand ??= _brand(product['brand']);
      info.price ??= _offerPrice(product['offers']);
      info.gtin ??= _text(product['gtin12'] ?? product['gtin13'] ?? product['gtin'] ??
          product['gtin14'] ?? product['gtin8']);
    }

    final meta = _metaTags(html);
    String? first(String k) => meta[k]?.first;
    info.name ??= first('og:title') ?? first('twitter:title');
    for (final k in [
      'og:image',
      'og:image:secure_url',
      'og:image:url',
      'twitter:image',
      'twitter:image:src',
      'image',
    ]) {
      meta[k]?.forEach(addImage);
    }
    addImage(RegExp('<link[^>]+rel=["\']image_src["\'][^>]+href=["\']([^"\']+)',
            caseSensitive: false)
        .firstMatch(html)
        ?.group(1));
    // Amazon product pages (when not blocked) keep full-size pictures here.
    for (final m in RegExp(
            r'(?:data-old-hires|"hiRes"|"large")\s*[=:]\s*"(https://m\.media-amazon\.com/images/I/[^"]+\.jpg)"')
        .allMatches(html)) {
      addImage(m.group(1));
    }
    info.price ??= _price(first('product:price:amount') ??
        first('og:price:amount') ??
        first('price') ??
        first('twitter:data1'));
    info.brand ??= first('product:brand') ?? first('og:brand') ?? first('brand');
    if (info.name == null) {
      final title = RegExp(r'<title[^>]*>([\s\S]*?)</title>', caseSensitive: false)
          .firstMatch(html)
          ?.group(1);
      if (title != null) info.name = decodeEntities(title).trim();
    }

    info.name = _cleanTitle(info.name);
    return info.isEmpty ? null : info;
  }

  static final _blockedTitles = RegExp(
      r'robot check|captcha|access denied|are you a human|verify|blocked|'
      r'page not found|sorry|^amazon\.com$|^walmart\.com$|^target$|just a moment',
      caseSensitive: false);

  /// Removes " : Amazon.com: Toys & Games" style suffixes; drops
  /// bot-check and error page titles.
  static String? _cleanTitle(String? t) {
    if (t == null) return null;
    t = t.replaceAll(RegExp(r'\s+'), ' ').trim();
    // Amazon: "Amazon.com: Product name : Toys & Games"
    final amazon = RegExp(r'^Amazon\.com\s*:\s*', caseSensitive: false);
    if (amazon.hasMatch(t)) {
      t = t.replaceFirst(amazon, '').replaceFirst(RegExp(r'\s+:\s+[^:]+$'), '');
    }
    t = t.replaceFirst(
        RegExp(r'\s*[:|\-–]\s*(Amazon\.com|Walmart\.com|Target|Best Buy|eBay|Etsy)\b.*$',
            caseSensitive: false),
        '');
    t = t.trim();
    if (t.length < 3 || _blockedTitles.hasMatch(t)) return null;
    return t;
  }

  static Iterable<Map<String, dynamic>> _jsonLdProducts(String html) sync* {
    final scripts = RegExp(
            r'''<script[^>]+type\s*=\s*["']application/ld\+json["'][^>]*>([\s\S]*?)</script>''',
            caseSensitive: false)
        .allMatches(html);
    for (final m in scripts) {
      Object? json;
      try {
        json = jsonDecode(m.group(1)!.trim());
      } catch (_) {
        continue;
      }
      yield* _findProducts(json);
    }
  }

  static Iterable<Map<String, dynamic>> _findProducts(Object? node) sync* {
    if (node is List) {
      for (final n in node) {
        yield* _findProducts(n);
      }
    } else if (node is Map) {
      final type = node['@type'];
      final isProduct = type == 'Product' ||
          (type is List && type.contains('Product')) ||
          type == 'ProductGroup';
      if (isProduct) yield Map<String, dynamic>.from(node);
      for (final key in ['@graph', 'mainEntity', 'itemListElement', 'item']) {
        if (node[key] != null) yield* _findProducts(node[key]);
      }
    }
  }

  static Map<String, List<String>> _metaTags(String html) {
    final out = <String, List<String>>{};
    final attr = RegExp(r'''([\w:-]+)\s*=\s*(?:"([^"]*)"|'([^']*)')''');
    for (final tag in RegExp(r'<meta\b[^>]*>', caseSensitive: false).allMatches(html)) {
      final attrs = <String, String>{
        for (final a in attr.allMatches(tag.group(0)!))
          a.group(1)!.toLowerCase(): a.group(2) ?? a.group(3) ?? '',
      };
      final key = attrs['property'] ?? attrs['name'] ?? attrs['itemprop'];
      final content = attrs['content'];
      if (key != null && content != null && content.trim().isNotEmpty) {
        out.putIfAbsent(key.toLowerCase(), () => []).add(decodeEntities(content).trim());
      }
    }
    return out;
  }

  static String? _text(Object? v) {
    if (v is String && v.trim().isNotEmpty) return decodeEntities(v).trim();
    if (v is num) return v.toString();
    return null;
  }

  static List<String> _images(Object? v) {
    if (v is String) return [v];
    if (v is List) return [for (final x in v) ..._images(x)];
    if (v is Map) return _images(v['url'] ?? v['contentUrl']);
    return const [];
  }

  static String? _brand(Object? v) {
    if (v is Map) return _text(v['name']);
    return _text(v);
  }

  static double? _offerPrice(Object? offers) {
    if (offers is List) {
      for (final o in offers) {
        final p = _offerPrice(o);
        if (p != null) return p;
      }
      return null;
    }
    if (offers is Map) {
      return _price(offers['price'] ?? offers['lowPrice'] ?? offers['highPrice']) ??
          _offerPrice(offers['offers']) ??
          _offerPrice(offers['priceSpecification']);
    }
    return null;
  }

  static double? _price(Object? v) {
    if (v is num) return v > 0 ? v.toDouble() : null;
    if (v is String) {
      final m = RegExp(r'\d[\d,]*(?:\.\d+)?').firstMatch(v);
      final p = double.tryParse(m?.group(0)?.replaceAll(',', '') ?? '');
      return p != null && p > 0 ? p : null;
    }
    return null;
  }

  static String decodeEntities(String s) => s
      .replaceAllMapped(RegExp(r'&#x([0-9a-fA-F]+);'),
          (m) => String.fromCharCode(int.parse(m.group(1)!, radix: 16)))
      .replaceAllMapped(
          RegExp(r'&#(\d+);'), (m) => String.fromCharCode(int.parse(m.group(1)!)))
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&');

  // ---- Fallbacks from the link and shared text --------------------------

  /// The product title that apps like Amazon put in the shared text
  /// ("Check out this product: LEGO Classic... https://a.co/d/xyz").
  static String? titleHint(String text, String? url) {
    var t = url == null ? text : text.replaceAll(url, ' ');
    t = t.replaceAll(RegExp(r'https?://\S+'), ' ');
    t = t.replaceFirst(
        RegExp(
            r'^\s*(check out|look at|i found|found|shop|see)\b[^:]*:\s*',
            caseSensitive: false),
        '');
    t = t.replaceAll(RegExp(r'\s+'), ' ').trim();
    t = t.replaceAll(RegExp(r'''^["'“”]+|["'“”]+$'''), '').trim();
    return _cleanTitle(t);
  }

  static const _stores = {
    'amazon': 'Amazon',
    'a.co': 'Amazon',
    'amzn': 'Amazon',
    'walmart': 'Walmart',
    'target': 'Target',
    'bestbuy': 'Best Buy',
    'ebay': 'eBay',
    'etsy': 'Etsy',
    'costco': 'Costco',
    'kohls': "Kohl's",
    'homedepot': 'Home Depot',
    'lowes': "Lowe's",
    'macys': "Macy's",
    'samsclub': "Sam's Club",
    'gamestop': 'GameStop',
    'lego': 'LEGO',
    'temu': 'Temu',
    'shein': 'SHEIN',
    'barnesandnoble': 'Barnes & Noble',
    'dickssportinggoods': "Dick's Sporting Goods",
    'nike': 'Nike',
    'apple': 'Apple',
  };

  static String? storeName(Uri u) {
    final host = u.host.toLowerCase().replaceFirst(RegExp(r'^(www|m|smile)\.'), '');
    if (host.isEmpty) return null;
    for (final e in _stores.entries) {
      if (host == e.key || host.startsWith('${e.key}.') || host.contains('.${e.key}.')) {
        return e.value;
      }
    }
    final parts = host.split('.');
    final name = parts.length >= 2 ? parts[parts.length - 2] : parts.first;
    return name.isEmpty ? null : name[0].toUpperCase() + name.substring(1);
  }

  /// Product name from a URL slug, e.g.
  /// amazon.com/LEGO-Classic-Creative-Bricks/dp/B00NHQFA1I → "LEGO Classic Creative Bricks".
  static String? nameFromUrl(Uri u) {
    String? best;
    for (final seg in u.pathSegments) {
      final s = Uri.decodeComponent(seg);
      if (!s.contains(RegExp(r'[-_]'))) continue;
      if (!s.contains(RegExp(r'[a-zA-Z]{3}'))) continue;
      if (RegExp(r'^[A-Z]-?\d+$').hasMatch(s)) continue; // Target "A-1234"
      if (best == null || s.length > best.length) best = s;
    }
    if (best == null || best.length < 8) return null;
    final words = best
        .replaceAll(RegExp(r'\.html?$'), '')
        .split(RegExp(r'[-_]+'))
        .where((w) => w.isNotEmpty)
        .map((w) => w == w.toLowerCase() ? w[0].toUpperCase() + w.substring(1) : w)
        .join(' ');
    return words.length < 8 ? null : words;
  }

  /// Drops tracking parameters so the saved link stays short.
  static Uri cleanUrl(Uri u) {
    final keep = <String, String>{};
    for (final e in u.queryParameters.entries) {
      final k = e.key.toLowerCase();
      if (k.startsWith('utm_') || k.startsWith('ref') || k == 'tag' ||
          k.startsWith('pd_rd') || k.startsWith('pf_rd') || k == 'psc' ||
          k == 'th' || k == 'content-id' || k == 'social_share' ||
          k == 'starsleft' || k == 'linkcode' || k == 'linkid' ||
          k == 'sr' || k == 'qid' || k == 'keywords' || k == 'crid' ||
          k == 'sprefix' || k == 'dib' || k == 'dib_tag' || k == 'sid' ||
          k == 'clickid' || k == 'afid') {
        continue;
      }
      keep[e.key] = e.value;
    }
    return Uri(
      scheme: u.scheme,
      host: u.host,
      port: u.hasPort ? u.port : null,
      path: u.path,
      queryParameters: keep.isEmpty ? null : keep,
    );
  }
}

class PageInfo {
  String? name;
  final List<String> images = [];
  String? brand;
  double? price;
  String? gtin;
  String? get image => images.isEmpty ? null : images.first;
  bool get isEmpty => name == null && images.isEmpty && price == null;
}
