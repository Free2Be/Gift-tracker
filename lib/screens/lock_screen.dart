import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../services/app_services.dart';

/// Shows [child] only after the PIN / fingerprint check passes. Locks again
/// when the app has been in the background for [relockAfter].
class LockGate extends StatefulWidget {
  const LockGate({super.key, required this.child, this.relockAfter = const Duration(seconds: 30)});
  final Widget child;
  final Duration relockAfter;
  @override
  State<LockGate> createState() => _LockGateState();
}

class _LockGateState extends State<LockGate> with WidgetsBindingObserver {
  late final _lock = context.read<AppServices>().lock;
  late bool _locked = _lock.enabled;
  DateTime? _leftAt;

  @override
  void initState() {
    super.initState();
    _lock.locked.value = _locked;
    WidgetsBinding.instance.addObserver(this);
  }

  void _setLocked(bool v) {
    setState(() => _locked = v);
    _lock.locked.value = v;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.paused || s == AppLifecycleState.hidden) {
      _leftAt ??= DateTime.now();
    } else if (s == AppLifecycleState.resumed) {
      final left = _leftAt;
      _leftAt = null;
      if (left != null &&
          DateTime.now().difference(left) >= widget.relockAfter &&
          _lock.enabled) {
        _setLocked(true);
      }
    }
  }

  @override
  // The app stays underneath (keeping its pages) and the lock screen covers
  // all of it, including any open detail pages.
  Widget build(BuildContext context) => Stack(children: [
        Offstage(offstage: _locked, child: widget.child),
        if (_locked)
          Positioned.fill(child: LockScreen(onUnlocked: () => _setLocked(false))),
      ]);
}

class LockScreen extends StatefulWidget {
  const LockScreen({super.key, required this.onUnlocked});
  final VoidCallback onUnlocked;
  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  String _pin = '';
  bool _wrong = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _tryBiometric());
  }

  Future<void> _tryBiometric() async {
    final lock = context.read<AppServices>().lock;
    if (!lock.useBiometrics) return;
    if (await lock.authenticateBiometric()) widget.onUnlocked();
  }

  void _press(String d) {
    final lock = context.read<AppServices>().lock;
    setState(() {
      _wrong = false;
      _pin += d;
    });
    if (lock.checkPin(_pin)) {
      widget.onUnlocked();
    } else if (_pin.length >= 8) {
      setState(() {
        _pin = '';
        _wrong = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lock = context.read<AppServices>().lock;
    Widget key(String label, {VoidCallback? onTap, Widget? child}) => Padding(
          padding: const EdgeInsets.all(8),
          child: SizedBox(
            width: 76,
            height: 76,
            child: child == null && label.isEmpty
                ? null
                : FilledButton.tonal(
                    style: FilledButton.styleFrom(shape: const CircleBorder()),
                    onPressed: onTap ?? () => _press(label),
                    child: child ?? Text(label, style: theme.textTheme.headlineSmall),
                  ),
          ),
        );

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.lock_outline, size: 48, color: theme.colorScheme.primary),
            const SizedBox(height: 12),
            Text('Enter PIN', style: theme.textTheme.titleLarge),
            const SizedBox(height: 12),
            Text(_pin.isEmpty ? ' ' : '•' * _pin.length,
                style: theme.textTheme.headlineMedium?.copyWith(letterSpacing: 8)),
            Text(_wrong ? 'Wrong PIN' : ' ',
                style: TextStyle(color: theme.colorScheme.error)),
            const SizedBox(height: 12),
            for (final row in [
              ['1', '2', '3'],
              ['4', '5', '6'],
              ['7', '8', '9'],
            ])
              Row(mainAxisSize: MainAxisSize.min, children: [for (final d in row) key(d)]),
            Row(mainAxisSize: MainAxisSize.min, children: [
              lock.useBiometrics
                  ? key('bio', onTap: _tryBiometric, child: const Icon(Icons.fingerprint))
                  : key(''),
              key('0'),
              key('del',
                  onTap: () => setState(() =>
                      _pin = _pin.isEmpty ? '' : _pin.substring(0, _pin.length - 1)),
                  child: const Icon(Icons.backspace_outlined)),
            ]),
          ]),
        ),
      ),
    );
  }
}
