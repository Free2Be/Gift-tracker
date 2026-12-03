import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import 'gift_edit_screen.dart';
import 'gifts_tab.dart';
import 'people_tab.dart';
import 'scan_screen.dart';
import 'settings_screen.dart';
import 'totals_tab.dart';
import 'wrapping_tab.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    const tabs = [GiftsTab(), PeopleTab(), WrappingTab(), TotalsTab()];
    return Scaffold(
      appBar: AppBar(
        title: Text('Christmas ${state.year}'),
        actions: [
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => const SettingsScreen())),
          ),
        ],
      ),
      body: !state.loaded
          ? const Center(child: CircularProgressIndicator())
          : IndexedStack(index: _tab, children: tabs),
      floatingActionButton: _tab > 1
          ? null
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                FloatingActionButton.small(
                  heroTag: 'add',
                  tooltip: 'Add without scanning',
                  onPressed: () => GiftEditScreen.addNew(context),
                  child: const Icon(Icons.edit),
                ),
                const SizedBox(height: 12),
                FloatingActionButton.extended(
                  heroTag: 'scan',
                  onPressed: () => scanFlow(context),
                  icon: const Icon(Icons.qr_code_scanner),
                  label: const Text('Scan'),
                ),
              ],
            ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.redeem), label: 'Gifts'),
          NavigationDestination(icon: Icon(Icons.people_outline), label: 'People'),
          NavigationDestination(icon: Icon(Icons.card_giftcard), label: 'Wrapping'),
          NavigationDestination(icon: Icon(Icons.bar_chart), label: 'Totals'),
        ],
      ),
    );
  }
}
