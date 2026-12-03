import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gift_tracker/services/link_import.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const walmartPage = '''
<html><head><title>LEGO Classic Box - Walmart.com</title>
<script type="application/ld+json">
{"@context":"https://schema.org","@type":"Product","name":"LEGO Classic Medium Creative Brick Box 10696",
 "image":["https://i5.walmartimages.com/lego.jpg"],"brand":{"@type":"Brand","name":"LEGO"},
 "gtin13":"0673419230986","offers":{"@type":"Offer","price":"34.97","priceCurrency":"USD"}}
</script></head><body></body></html>''';

const targetPage = '''
<html><head>
<meta property="og:title" content="Barbie Dreamhouse &amp; Pool : Target" />
<meta content="https://target.scene7.com/barbie.jpg" property="og:image">
<meta property="product:price:amount" content="\$179.99">
</head></html>''';

const amazonBlocked = '''
<html><head><title>Amazon.com</title></head><body>
<p>To discuss automated access to Amazon data please contact...</p></body></html>''';

LinkImporter importerFor(Map<String, http.Response> pages) => LinkImporter(
      client: MockClient((req) async =>
          pages[req.url.toString()] ?? http.Response('not found', 404)),
    );

void main() {
  test('finds a link inside shared text', () {
    expect(
        LinkImporter.findUrl('Check this out: Cool Bike https://a.co/d/abc123.'),
        'https://a.co/d/abc123');
    expect(LinkImporter.findUrl('no link here'), isNull);
  });

  test('reads JSON-LD product data after following a short link', () async {
    final importer = importerFor({
      'https://wmt.co/xyz': http.Response('', 301,
          headers: {'location': 'https://www.walmart.com/ip/LEGO-Classic/16838427?athbdg=L1600&utm_source=share'}),
      'https://www.walmart.com/ip/LEGO-Classic/16838427?athbdg=L1600&utm_source=share':
          http.Response(walmartPage, 200),
    });
    final info = (await importer.import('https://wmt.co/xyz'))!;
    expect(info.name, 'LEGO Classic Medium Creative Brick Box 10696');
    expect(info.price, 34.97);
    expect(info.brand, 'LEGO');
    expect(info.imageUrl, 'https://i5.walmartimages.com/lego.jpg');
    expect(info.upc, '0673419230986');
    expect(info.store, 'Walmart');
    expect(info.source, 'store page');
    expect(info.url, 'https://www.walmart.com/ip/LEGO-Classic/16838427?athbdg=L1600');
  });

  test('reads Open Graph tags and cleans the title', () async {
    final importer = importerFor({
      'https://www.target.com/p/barbie-dreamhouse/-/A-12345':
          http.Response(targetPage, 200),
    });
    final info =
        (await importer.import('https://www.target.com/p/barbie-dreamhouse/-/A-12345'))!;
    expect(info.name, 'Barbie Dreamhouse & Pool');
    expect(info.price, 179.99);
    expect(info.imageUrl, 'https://target.scene7.com/barbie.jpg');
    expect(info.store, 'Target');
  });

  test('blocked Amazon page falls back to the shared title', () async {
    const url =
        'https://www.amazon.com/Melissa-Doug-Wooden-Puzzle/dp/B00JM5GW1I?ref_=abc&th=1';
    final importer = importerFor({url: http.Response(amazonBlocked, 503)});
    final info = (await importer.import(
        'Check out this product on Amazon: "Melissa & Doug Wooden Puzzle, 24 pieces" $url'))!;
    expect(info.name, 'Melissa & Doug Wooden Puzzle, 24 pieces');
    expect(info.store, 'Amazon');
    expect(info.price, isNull);
    expect(info.url, 'https://www.amazon.com/Melissa-Doug-Wooden-Puzzle/dp/B00JM5GW1I');
  });

  test('Amazon bot-check page with 200 is not used as the name', () async {
    const url = 'https://www.amazon.com/Hot-Wheels-Track-Builder-Set/dp/B07X1';
    final importer = importerFor({url: http.Response(amazonBlocked, 200)});
    final info = (await importer.import(url))!;
    expect(info.name, 'Hot Wheels Track Builder Set');
    expect(info.store, 'Amazon');
  });

  test('offline: still gets a name from the link', () async {
    final importer = LinkImporter(
        client: MockClient((_) async => throw const SocketException('offline')));
    final info = (await importer.import(
        'https://www.walmart.com/ip/Razor-A5-Lux-Kick-Scooter-Blue/12345'))!;
    expect(info.name, 'Razor A5 Lux Kick Scooter Blue');
    expect(info.store, 'Walmart');
  });

  test('store names from domains', () {
    expect(LinkImporter.storeName(Uri.parse('https://a.co/d/x')), 'Amazon');
    expect(LinkImporter.storeName(Uri.parse('https://www.bestbuy.com/site/x')), 'Best Buy');
    expect(LinkImporter.storeName(Uri.parse('https://shop.example.com/x')), 'Example');
  });

  test('collects every picture on the page, best first', () {
    final page = LinkImporter.parsePage('''
<script type="application/ld+json">{"@type":"Product","name":"Sled",
 "image":["https://x.com/1.jpg",{"url":"https://x.com/2.jpg"}]}</script>
<meta property="og:image" content="https://x.com/1.jpg">
<meta property="og:image" content="//cdn.x.com/3.jpg">
<span data-old-hires="https://m.media-amazon.com/images/I/81abc.jpg"></span>
''')!;
    expect(page.images, [
      'https://x.com/1.jpg',
      'https://x.com/2.jpg',
      'https://cdn.x.com/3.jpg',
      'https://m.media-amazon.com/images/I/81abc.jpg',
    ]);
  });

  test('blocked page: picture and name from the link-preview service', () async {
    const url = 'https://www.amazon.com/dp/B0CHX1W1XY';
    final importer = LinkImporter(client: MockClient((req) async {
      if (req.url.host == 'api.microlink.io') {
        expect(req.url.queryParameters['url'], url);
        return http.Response(
            '{"status":"success","data":{"title":"Amazon.com: Yeti Rambler Tumbler : Home",'
            '"image":{"url":"https://m.media-amazon.com/images/I/yeti.jpg"}}}',
            200);
      }
      return http.Response(amazonBlocked, 503);
    }));
    final info = (await importer.import(url))!;
    expect(info.name, 'Yeti Rambler Tumbler');
    expect(info.imageUrl, 'https://m.media-amazon.com/images/I/yeti.jpg');
    expect(info.source, 'store page');
  });

  test('blocked everywhere: Amazon picture from the product number', () async {
    final importer = LinkImporter(client: MockClient((req) async {
      if (req.url.host == 'images-na.ssl-images-amazon.com') {
        expect(req.url.path, '/images/P/B00JM5GW1I.01._SCLZZZZZZZ_.jpg');
        return http.Response.bytes(List.filled(5000, 1), 200,
            headers: {'content-type': 'image/jpeg'});
      }
      return http.Response('nope', 503);
    }));
    final info = (await importer.import(
        'https://www.amazon.com/Melissa-Doug-Puzzle/dp/B00JM5GW1I?th=1'))!;
    expect(info.imageUrl,
        'https://images-na.ssl-images-amazon.com/images/P/B00JM5GW1I.01._SCLZZZZZZZ_.jpg');
    expect(info.name, 'Melissa Doug Puzzle');
  });

  test('missing Amazon picture placeholder is ignored', () async {
    final importer = LinkImporter(client: MockClient((req) async =>
        req.url.host == 'images-na.ssl-images-amazon.com'
            ? http.Response.bytes(List.filled(43, 0), 200,
                headers: {'content-type': 'image/gif'})
            : http.Response('nope', 503)));
    final info = (await importer.import('https://www.amazon.com/dp/B00JM5GW1I'))!;
    expect(info.imageUrl, isNull);
  });

  test('finds Amazon product numbers', () {
    expect(LinkImporter.amazonAsin(Uri.parse('https://www.amazon.com/x/dp/B00JM5GW1I/ref=sr')),
        'B00JM5GW1I');
    expect(LinkImporter.amazonAsin(Uri.parse('https://www.amazon.com/gp/product/0545010225')),
        '0545010225');
    expect(LinkImporter.amazonAsin(Uri.parse('https://www.walmart.com/ip/x/dp/B00JM5GW1I')),
        isNull);
  });
}
