/// Builds a tracking web link from a tracking number by guessing the carrier.
({String carrier, Uri url}) trackingLink(String number) {
  final n = number.replaceAll(RegExp(r'\s'), '').toUpperCase();
  if (RegExp(r'^1Z[0-9A-Z]{16}$').hasMatch(n)) {
    return (carrier: 'UPS', url: Uri.https('www.ups.com', '/track', {'tracknum': n}));
  }
  if (n.startsWith('TBA')) {
    return (
      carrier: 'Amazon',
      url: Uri.https('www.amazon.com', '/gp/your-account/order-history')
    );
  }
  if (RegExp(r'^(9[0-9]{19,21}|[A-Z]{2}[0-9]{9}US)$').hasMatch(n)) {
    return (
      carrier: 'USPS',
      url: Uri.https('tools.usps.com', '/go/TrackConfirmAction', {'tLabels': n})
    );
  }
  if (RegExp(r'^([0-9]{12}|[0-9]{15})$').hasMatch(n)) {
    return (
      carrier: 'FedEx',
      url: Uri.https('www.fedex.com', '/fedextrack/', {'trknbr': n})
    );
  }
  return (
    carrier: 'Web search',
    url: Uri.https('www.google.com', '/search', {'q': 'track package $n'})
  );
}
