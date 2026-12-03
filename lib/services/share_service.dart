import 'dart:async';

import 'package:flutter/services.dart';

typedef SharedText = ({String text, String? subject});

/// Receives text and links shared to the app from other apps (Android
/// "Share → Gift Tracker"). See MainActivity.kt for the native side.
class ShareService {
  ShareService() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onShare') {
        final s = _parse(call.arguments);
        if (s != null) _controller.add(s);
      }
    });
  }

  static const _channel = MethodChannel('gift_tracker/share');
  final _controller = StreamController<SharedText>.broadcast();

  /// Shares that arrive while the app is already running.
  Stream<SharedText> get shares => _controller.stream;

  /// The share that launched the app, if any (returned only once).
  Future<SharedText?> initialShare() async {
    try {
      return _parse(await _channel.invokeMethod<Object?>('getInitialShare'));
    } on MissingPluginException {
      return null; // tests / platforms without the native side
    } on PlatformException {
      return null;
    }
  }

  static SharedText? _parse(Object? args) {
    if (args is! Map) return null;
    final text = args['text'];
    if (text is! String || text.trim().isEmpty) return null;
    final subject = args['subject'];
    return (text: text, subject: subject is String ? subject : null);
  }
}
