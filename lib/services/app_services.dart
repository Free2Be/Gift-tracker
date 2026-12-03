import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/local_repository.dart';
import 'household_service.dart';
import 'lock_service.dart';
import 'share_service.dart';

/// Long-lived services handed to the screens.
class AppServices {
  AppServices({
    required this.prefs,
    required this.household,
    required this.lock,
    required this.share,
    required this.openLocal,
  });

  final SharedPreferences prefs;
  final HouseholdService household;
  final LockService lock;
  final ShareService share;
  final Future<LocalRepository> Function() openLocal;

  static Future<Directory> dataDir() async =>
      Directory('${(await getApplicationDocumentsDirectory()).path}/gift_tracker');
}
