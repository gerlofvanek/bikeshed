import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/app_lock.dart';
import '../theme.dart';
import '../widgets/pin_pad.dart';

class AppLockPinSetupScreen extends StatefulWidget {
  const AppLockPinSetupScreen({super.key});

  @override
  State<AppLockPinSetupScreen> createState() => _AppLockPinSetupScreenState();
}

class _AppLockPinSetupScreenState extends State<AppLockPinSetupScreen> {
  String _entered = '';

  String? _first;

  bool _busy = false;
  String? _error;

  bool get _confirming => _first != null;

  void _next() {
    if (!_confirming) {
      setState(() {
        _first = _entered;
        _entered = '';
        _error = null;
      });
      return;
    }
    if (_entered != _first) {
      setState(() {
        _error = 'Those did not match. Start again.';
        _first = null;
        _entered = '';
      });
      return;
    }
    _save();
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    final stored = await context.read<AppLock>().save(PinLockConfig(_entered));
    if (!mounted) return;
    if (!stored) {
      setState(() {
        _busy = false;
        _first = null;
        _entered = '';
        _error = 'This device\'s keystore refused to store the PIN, so the '
            'lock has been left off.';
      });
      return;
    }
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Set a PIN')),
      body: PinPanel(
        title: _confirming ? 'Type it again' : 'Choose a PIN',
        message: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _confirming
                  ? 'Once more, to be sure of it.'
                  : '${PinLockConfig.length} digits. It guards this app only '
                      '— the node keeps its own passwords.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textMuted, fontSize: 14),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.danger, fontSize: 13),
              ),
            ],
          ],
        ),
        dots: PinDots(filled: _entered.length, of: PinLockConfig.length),
        pad: PinPad(
          enabled: !_busy,
          canBackspace: _entered.isNotEmpty,
          onDigit: (digit) => setState(() {
            if (_entered.length < PinLockConfig.length) _entered += digit;
          }),
          onBackspace: () => setState(
              () => _entered = _entered.substring(0, _entered.length - 1)),
          onSubmit: _entered.length == PinLockConfig.length ? _next : null,
          submitLabel: _confirming ? 'Save this PIN' : 'Continue',
        ),
      ),
    );
  }
}
