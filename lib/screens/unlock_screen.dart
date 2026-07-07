import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../providers/app_state.dart';
import '../services/notification_log.dart';
import '../theme.dart';
import '../widgets/form_parts.dart';

/// The wallet passphrase, separate from the API password.
class UnlockScreen extends StatefulWidget {
  const UnlockScreen({super.key});

  @override
  State<UnlockScreen> createState() => _UnlockScreenState();
}

class _UnlockScreenState extends State<UnlockScreen> {
  final _passwordController = TextEditingController();
  bool _isUnlocking = false;
  bool _obscurePassword = true;
  String? _error;

  @override
  void dispose() {
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _unlock() async {
    final password = _passwordController.text;
    if (password.isEmpty) {
      setState(() => _error = 'Enter your wallet passphrase.');
      return;
    }

    setState(() {
      _isUnlocking = true;
      _error = null;
    });

    final error = await context.read<AppState>().unlockWallet(password);

    if (!mounted) return;
    if (error == null) TextInput.finishAutofillContext();
    setState(() {
      _isUnlocking = false;
      _error = error;
    });
  }

  Future<void> _logout() async {
    final log = context.read<NotificationLog>();
    await context.read<AppState>().logout();
    await log.load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 60),
              const FormHero(
                icon: Icons.lock_outline,
                title: 'Wallet Locked',
                subtitle: 'Enter your passphrase to unlock the\nencrypted '
                    'wallets on this node',
              ),
              const SizedBox(height: 40),
              const FieldLabel('Wallet Passphrase'),
              AutofillGroup(
                child: TextField(
                  controller: _passwordController,
                  obscureText: _obscurePassword,
                  autofillHints: const [AutofillHints.password],
                  autofocus: true,
                  style: const TextStyle(color: Colors.white),
                  onSubmitted: (_) => _isUnlocking ? null : _unlock(),
                  decoration: InputDecoration(
                    hintText: 'Wallet encryption passphrase',
                    prefixIcon:
                        const Icon(Icons.key, color: AppColors.textMuted),
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscurePassword
                            ? Icons.visibility_off
                            : Icons.visibility,
                        color: AppColors.textMuted,
                      ),
                      onPressed: () =>
                          setState(() => _obscurePassword = !_obscurePassword),
                    ),
                  ),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 16),
                ErrorBox(_error!),
              ],
              const SizedBox(height: 24),
              BusyButton('Unlock',
                  busy: _isUnlocking,
                  onPressed: _isUnlocking ? null : _unlock),
              const SizedBox(height: 12),
              WideOutlinedButton(
                icon: Icons.logout,
                label: 'Log out',
                onPressed: _isUnlocking ? null : _logout,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
