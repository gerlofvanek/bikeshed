import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/app_state.dart';
import '../services/app_lock.dart';
import '../services/notification_log.dart';
import '../theme.dart';
import '../widgets/lock_backgrounds.dart';
import '../widgets/lock_canvas.dart';
import '../widgets/pin_pad.dart';
import '../widgets/prompts.dart';

class AppLockScreen extends StatefulWidget {
  const AppLockScreen({super.key});

  @override
  State<AppLockScreen> createState() => _AppLockScreenState();
}

class _AppLockScreenState extends State<AppLockScreen>
    with PortraitOnly<AppLockScreen> {
  final _random = Random.secure();
  final _pan = ValueNotifier(Offset.zero);

  int _challengeSeed = LockGrid.newSeed();
  String _entered = '';
  bool _busy = false;
  bool _wrong = false;
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _pan.value = _randomPan;
    if (context.read<AppLock>().isLockedOut) _startCountdown();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _pan.dispose();
    super.dispose();
  }

  /// A random start, so the solving drag differs every time.
  Offset get _randomPan => Offset(_random.nextDouble(), _random.nextDouble());

  void _startCountdown() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (!context.read<AppLock>().isLockedOut) {
        _ticker?.cancel();
        _ticker = null;
      }
      setState(() {});
    });
  }

  Future<void> _check(
      Future<bool> Function(AppLock lock) verify, VoidCallback next) async {
    final lock = context.read<AppLock>();
    setState(() => _busy = true);
    final opened = await verify(lock);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _wrong = !opened;
      next();
    });
    if (lock.isLockedOut) _startCountdown();
  }

  Future<void> _submit(Size area) => _check(
        (lock) => lock.verify(
            LockAttempt(seed: _challengeSeed, pan: _pan.value), area),
        () {
          _pan.value = _randomPan;
          _challengeSeed = LockGrid.newSeed();
        },
      );

  Future<void> _submitPin() =>
      _check((lock) => lock.verifyPin(_entered), () => _entered = '');

  Future<void> _wipe() async {
    final confirmed = await confirm(context,
        title: 'Forget everything',
        message: 'The only way past a forgotten combination. This removes the '
            'lock, the server address, the saved password and everything '
            'cached about the node. Nothing on the node itself is touched.',
        action: 'Forget everything',
        actionColor: AppColors.danger);
    if (!confirmed || !mounted) return;
    final log = context.read<NotificationLog>();
    await context.read<AppState>().wipeData();
    await log.load();
    if (!mounted) return;
    await context.read<AppLock>().disable();
  }

  @override
  Widget build(BuildContext context) {
    final lock = context.watch<AppLock>();
    final config = lock.config;
    final lockedOut = lock.isLockedOut;

    if (config is PinLockConfig) return _pinScaffold(lock);
    final picture = config is PictureLockConfig ? config : null;

    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final area = constraints.biggest;
          final layout = LockLayout(area, _challengeSeed);
          return Stack(
            fit: StackFit.expand,
            children: [
              LockCanvas(
                layout: layout,
                numbers: LockGrid.scatter(_challengeSeed, layout.count),
                pan: _pan,
                patternSeed: picture?.patternSeed ?? LockPattern.seeds.first,
                imagePath: picture?.imagePath,
                draggable: !lockedOut && !_busy && picture != null,
                onDragEnd: () => _submit(area),
              ),
              LockPanel(
                children: picture == null
                    ? _stuck()
                    : _prompt(lock.lockedOutUntil),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _pinScaffold(AppLock lock) {
    final lockedOut = lock.isLockedOut;
    return Scaffold(
      body: PinPanel(
        title: 'Locked',
        message: Text(
          lockedOut
              ? 'Too many wrong tries. ${_waitFor(lock.lockedOutUntil)} left.'
              : _wrong
                  ? 'That PIN was wrong.'
                  : 'Enter your ${PinLockConfig.length}-digit PIN.',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: lockedOut || _wrong ? AppColors.danger : AppColors.textMuted,
            fontSize: 14,
          ),
        ),
        dots: PinDots(filled: _entered.length, of: PinLockConfig.length),
        pad: PinPad(
          enabled: !lockedOut && !_busy,
          canBackspace: _entered.isNotEmpty,
          onDigit: (digit) => setState(() {
            if (_entered.length < PinLockConfig.length) {
              _entered += digit;
              _wrong = false;
            }
          }),
          onBackspace: () => setState(
              () => _entered = _entered.substring(0, _entered.length - 1)),
          onSubmit:
              _entered.length == PinLockConfig.length ? _submitPin : null,
          submitLabel: 'Unlock',
        ),
        footer: _forgotten,
      ),
    );
  }

  List<Widget> _prompt(DateTime? lockedOutUntil) {
    final lockedOut =
        lockedOutUntil != null && lockedOutUntil.isAfter(DateTime.now());
    return [
      Row(
        children: [
          Icon(Icons.lock_outline, color: AppColors.accent, size: 20),
          const SizedBox(width: 8),
          LockPanel.title('Locked'),
        ],
      ),
      // No instructions: they would teach an onlooker how it works.
      if (lockedOut || _wrong) ...[
        const SizedBox(height: 4),
        Text(
          lockedOut
              ? 'Too many tries. ${_waitFor(lockedOutUntil)} left.'
              : 'Try again.',
          style: const TextStyle(color: AppColors.danger, fontSize: 13),
        ),
      ],
      _forgotten,
    ];
  }

  Widget get _forgotten => TextButton(
        onPressed: _busy ? null : _wipe,
        child: const Text('Forgotten it?',
            style: TextStyle(color: AppColors.textFaint)),
      );

  List<Widget> _stuck() {
    return [
      LockPanel.title('Lock unavailable'),
      const SizedBox(height: 4),
      const Text(
        'This device\'s keystore will not give the combination back, so no '
        'drag can be checked against it.',
        style: TextStyle(color: AppColors.textMuted, fontSize: 13),
      ),
      const SizedBox(height: 12),
      LockPanel.button('Try again', () => context.read<AppLock>().load()),
      TextButton(
        onPressed: _wipe,
        child: const Text('Forget everything',
            style: TextStyle(color: AppColors.danger)),
      ),
    ];
  }

  String _waitFor(DateTime? until) {
    final seconds = max(0, until?.difference(DateTime.now()).inSeconds ?? 0);
    if (seconds < 60) return '${seconds}s';
    return '${seconds ~/ 60}m ${seconds % 60}s';
  }
}
