import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/local_repository.dart';
import '../services/app_services.dart';
import '../services/household_service.dart';
import '../state/app_state.dart';
import 'christmas_morning_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _busy = false;
  bool? _bioAvailable;

  @override
  void initState() {
    super.initState();
    context
        .read<AppServices>()
        .lock
        .biometricsAvailable()
        .then((v) => mounted ? setState(() => _bioAvailable = v) : null);
  }

  Future<void> _run(Future<void> Function() job) async {
    setState(() => _busy = true);
    try {
      await job();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e is HouseholdException ? e.message : 'Something went wrong: $e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _create() async {
    final state = context.read<AppState>();
    final household = context.read<AppServices>().household;
    final ctrl = TextEditingController(text: 'Our family');
    var copy = true;
    final local = state.repo is LocalRepository ? state.repo as LocalRepository : null;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: const Text('Create shared household'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
                controller: ctrl,
                decoration: const InputDecoration(labelText: 'Household name')),
            if (local != null)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: copy,
                onChanged: (v) => setLocal(() => copy = v ?? true),
                title: const Text('Copy what is on this phone into it'),
              ),
          ]),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel')),
            FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Create')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    await _run(() async {
      final repo = await household.create(
          ctrl.text.trim().isEmpty ? 'Our family' : ctrl.text.trim(),
          copyFrom: copy ? local : null);
      if (!copy || local == null) {
        await state.setRepository(repo);
        await state.seedDefaults();
      } else {
        await state.setRepository(repo);
      }
    });
  }

  Future<void> _join() async {
    final state = context.read<AppState>();
    final household = context.read<AppServices>().household;
    final ctrl = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Join household'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Enter the 6-letter code shown on the other phone '
              '(Settings → Sharing).'),
          TextField(
            controller: ctrl,
            autofocus: true,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(labelText: 'Code'),
          ),
          const SizedBox(height: 8),
          const Text('Anything already saved only on this phone stays here '
              'but is hidden while you are in the household.',
              style: TextStyle(fontSize: 12)),
        ]),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, ctrl.text),
              child: const Text('Join')),
        ],
      ),
    );
    if (code == null || code.trim().isEmpty) return;
    await _run(() async => state.setRepository(await household.join(code)));
  }

  Future<void> _leave() async {
    final services = context.read<AppServices>();
    final state = context.read<AppState>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Stop sharing on this phone?'),
        content: const Text('The household data stays for everyone else. '
            'You can join again with the code.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Leave')),
        ],
      ),
    );
    if (ok != true) return;
    await _run(() async {
      await services.household.leave();
      await state.setRepository(await services.openLocal());
    });
  }

  Future<String?> _askPin(String title) async {
    final ctrl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          obscureText: true,
          keyboardType: TextInputType.number,
          maxLength: 8,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: const InputDecoration(hintText: '4–8 digits'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, ctrl.text),
              child: const Text('OK')),
        ],
      ),
    );
  }

  Future<void> _setPin() async {
    final lock = context.read<AppServices>().lock;
    final pin = await _askPin('Choose a PIN');
    if (pin == null || pin.length < 4) return;
    final again = await _askPin('Enter it again');
    if (again != pin) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text("PINs didn't match. Try again.")));
      }
      return;
    }
    await lock.setPin(pin);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final services = context.read<AppServices>();
    final household = services.household;
    final lock = services.lock;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: AbsorbPointer(
        absorbing: _busy,
        child: ListView(children: [
          if (_busy) const LinearProgressIndicator(),
          _section(context, 'Christmas'),
          ListTile(
            leading: const Icon(Icons.calendar_month),
            title: const Text('Showing Christmas'),
            trailing: DropdownButton<int>(
              value: state.year,
              items: [
                for (final y in {...state.years, state.year + 1}.toList()
                  ..sort((a, b) => b.compareTo(a)))
                  DropdownMenuItem(value: y, child: Text('$y')),
              ],
              onChanged: (y) => y == null ? null : state.setYear(y),
            ),
            subtitle: const Text('People, givers and papers carry over every year. '
                'Past years stay in the archive.'),
          ),
          ListTile(
            leading: const Icon(Icons.celebration_outlined),
            title: const Text('Christmas morning mode'),
            subtitle: const Text('Check off gifts as they are opened, '
                'track thank-you notes'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const ChristmasMorningScreen())),
          ),
          _section(context, 'Sharing'),
          if (!household.available)
            const ListTile(
              leading: Icon(Icons.cloud_off),
              title: Text('Sharing is not set up in this build'),
              subtitle: Text('Everything is saved on this phone. See the README '
                  'to connect Firebase so two phones can share.'),
            )
          else if (household.inHousehold) ...[
            ListTile(
              leading: const Icon(Icons.group),
              title: Text(household.householdName ?? 'Household'),
              subtitle: const Text('Shared – changes sync to every phone'),
            ),
            ListTile(
              leading: const Icon(Icons.key),
              title: const Text('Join code'),
              subtitle: Text(household.joinCode ?? '',
                  style: theme.textTheme.headlineMedium
                      ?.copyWith(letterSpacing: 6, fontWeight: FontWeight.bold)),
              trailing: IconButton(
                icon: const Icon(Icons.copy),
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: household.joinCode ?? ''));
                  ScaffoldMessenger.of(context)
                      .showSnackBar(const SnackBar(content: Text('Code copied')));
                },
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Text('On the other phone: Settings → Sharing → Join, '
                  'then type this code.'),
            ),
            ListTile(
              leading: const Icon(Icons.logout),
              title: const Text('Leave household on this phone'),
              onTap: _leave,
            ),
          ] else ...[
            const ListTile(
              leading: Icon(Icons.phone_android),
              title: Text('Saved on this phone only'),
            ),
            ListTile(
              leading: const Icon(Icons.group_add),
              title: const Text('Create a shared household'),
              subtitle: const Text('Then share the code with your partner'),
              onTap: _create,
            ),
            ListTile(
              leading: const Icon(Icons.login),
              title: const Text('Join with a code'),
              onTap: _join,
            ),
          ],
          _section(context, 'Keep it secret'),
          SwitchListTile(
            secondary: const Icon(Icons.lock_outline),
            title: const Text('PIN lock'),
            subtitle: const Text('Ask for a PIN when the app opens'),
            value: lock.enabled,
            onChanged: (v) async {
              if (v) {
                await _setPin();
              } else {
                await lock.disable();
                setState(() {});
              }
            },
          ),
          if (lock.enabled)
            ListTile(
              leading: const SizedBox(),
              title: const Text('Change PIN'),
              onTap: _setPin,
            ),
          if (lock.enabled && _bioAvailable == true)
            SwitchListTile(
              secondary: const Icon(Icons.fingerprint),
              title: const Text('Unlock with fingerprint'),
              value: lock.useBiometrics,
              onChanged: (v) async {
                await lock.setUseBiometrics(v);
                setState(() {});
              },
            ),
          _section(context, 'About'),
          ListTile(
            leading: const Icon(Icons.storage),
            title: Text(state.repo.description),
            subtitle: const Text('Product info from UPCitemdb and Open Food Facts'),
          ),
          const SizedBox(height: 32),
        ]),
      ),
    );
  }

  Widget _section(BuildContext context, String title) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
        child: Text(title,
            style: Theme.of(context)
                .textTheme
                .titleSmall
                ?.copyWith(color: Theme.of(context).colorScheme.primary)),
      );
}
