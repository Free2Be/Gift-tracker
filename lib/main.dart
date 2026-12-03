import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/local_repository.dart';
import 'data/repository.dart';
import 'screens/home_screen.dart';
import 'screens/lock_screen.dart';
import 'services/app_services.dart';
import 'services/household_service.dart';
import 'services/link_import.dart';
import 'services/lock_service.dart';
import 'services/share_service.dart';
import 'services/upc_lookup.dart';
import 'state/app_state.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final household = await HouseholdService.init(prefs);
  Future<LocalRepository> openLocal() async =>
      LocalRepository.open(await AppServices.dataDir());

  Repository? repo = household.repository();
  var seed = false;
  if (repo == null) {
    final local = await openLocal();
    seed = local.isNew;
    repo = local;
  }
  final state = AppState(repo);
  if (seed) await state.seedDefaults();

  runApp(GiftTrackerApp(
    state: state,
    services: AppServices(
      prefs: prefs,
      household: household,
      lock: LockService(prefs),
      share: ShareService(),
      openLocal: openLocal,
    ),
  ));
}

class GiftTrackerApp extends StatelessWidget {
  const GiftTrackerApp(
      {super.key,
      required this.state,
      required this.services,
      this.lookup,
      this.links});
  final AppState state;
  final AppServices services;
  final UpcLookup? lookup;
  final LinkImporter? links;

  @override
  Widget build(BuildContext context) {
    ThemeData theme(Brightness b) => ThemeData(
          colorScheme:
              ColorScheme.fromSeed(seedColor: const Color(0xFFB71C1C), brightness: b),
          inputDecorationTheme:
              const InputDecorationTheme(border: OutlineInputBorder()),
        );
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: state),
        Provider.value(value: services),
        Provider(create: (_) => lookup ?? UpcLookup()),
        Provider(create: (_) => links ?? LinkImporter()),
      ],
      child: MaterialApp(
        title: 'Gift Tracker',
        debugShowCheckedModeBanner: false,
        theme: theme(Brightness.light),
        darkTheme: theme(Brightness.dark),
        builder: (context, child) => LockGate(child: child!),
        home: const HomeScreen(),
      ),
    );
  }
}
