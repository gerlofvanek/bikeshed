import 'package:built_in_tor/built_in_tor.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../providers/app_state.dart';
import '../services/api_service.dart';
import '../services/notification_log.dart';
import '../services/socks_proxy.dart';
import '../theme.dart';
import '../widgets/form_parts.dart';
import '../widgets/qr_scanner_screen.dart';

enum _ProxyChoice {
  builtInTor('Built-in Tor', SocksProxy.builtInTor),
  localTor('Local Tor', SocksProxy('127.0.0.1', 9050)),
  i2p('I2P', SocksProxy('127.0.0.1', 4447)),
  custom('Custom', null),
  off('Off', null);

  const _ProxyChoice(this.label, this.preset);

  final String label;
  final SocksProxy? preset;

  static _ProxyChoice of(SocksProxy? proxy) {
    if (proxy == null) return off;
    return values.firstWhere(
        (choice) => choice.preset?.toString() == proxy.toString(),
        orElse: () => custom);
  }
}

class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key});

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  final _urlController = TextEditingController();
  final _proxyController = TextEditingController();
  _ProxyChoice _proxyChoice = _ProxyChoice.off;
  final _passwordController = TextEditingController();
  bool _isConnecting = false;
  String? _error;
  bool _obscurePassword = true;
  bool _autoLogin = false;
  bool _hasSavedPassword = false;
  String? _savedUrl;
  int? _scannedWsPort;
  String? _scannedClientKey;

  /// Never prefilled, and only sent to the node it was saved for.
  bool get _willUseSavedPassword =>
      _hasSavedPassword &&
      _passwordController.text.trim().isEmpty &&
      _savedUrl != null &&
      _normalizeUrl(_urlController.text) == _normalizeUrl(_savedUrl!);

  static String _normalizeUrl(String raw) {
    var url = raw.trim();
    if (!url.startsWith('http')) url = 'http://$url';
    if (url.endsWith('/')) url = url.substring(0, url.length - 1);
    return url;
  }

  @override
  void initState() {
    super.initState();
    final state = context.read<AppState>();
    _savedUrl = state.savedUrl;
    _urlController.text = _savedUrl ?? '';
    _proxyChoice = _ProxyChoice.of(state.proxy);
    if (_proxyChoice == _ProxyChoice.custom) {
      _proxyController.text = state.proxy.toString();
    }
    _autoLogin = state.autoLogin;
    _hasSavedPassword = state.hasSavedPassword;
    final launchFailure = state.takeLaunchFailure();
    if (launchFailure != null && _savedUrl != null) {
      _error = _unreachable(_savedUrl!, state.proxy, launchFailure);
    }
  }

  static String _unreachable(String url, SocksProxy? proxy, String? reason) =>
      (proxy == null
          ? 'Could not connect to $url.\nCheck the URL and that BasicSwap is running.'
          : proxy == SocksProxy.builtInTor
              ? 'Could not connect to $url through the built-in Tor.\n'
                  'Check the URL and that this phone is online.'
              : 'Could not connect to $url through the proxy at $proxy.\n'
                  'Check that the proxy is running, and the URL.') +
      (reason == null || reason.isEmpty ? '' : '\n\n$reason');

  Future<void> _forgetSavedPassword({bool keepAutoLogin = false}) async {
    await context.read<AppState>().forgetSavedPassword();
    if (!mounted) return;
    setState(() {
      _hasSavedPassword = false;
      if (!keepAutoLogin) _autoLogin = false;
    });
  }

  @override
  void dispose() {
    _urlController.dispose();
    _proxyController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    final url = _urlController.text.trim();
    if (url.isEmpty) return;
    final custom = _proxyChoice == _ProxyChoice.custom;
    final proxy = custom
        ? SocksProxy.parse(_proxyController.text)
        : _proxyChoice.preset;
    if (custom && proxy == null) {
      setState(() => _error =
          'The custom proxy must be host:port, such as 127.0.0.1:1080.');
      return;
    }

    setState(() {
      _isConnecting = true;
      _error = null;
    });

    final state = context.read<AppState>();
    final log = context.read<NotificationLog>();
    final typed = _passwordController.text.trim();
    final usedSaved = _willUseSavedPassword;
    final wsPort = _scannedWsPort;
    if (wsPort != null && wsPort != state.watch.wsPort) {
      await state.updateWatch(state.watch.copyWith(wsPort: wsPort));
    }
    final result = await state.configure(
      url,
      proxy: proxy,
      password: typed.isEmpty ? null : typed,
      useSavedPassword: usedSaved,
      autoLogin: _autoLogin,
      clientKey: _scannedClientKey,
    );
    await log.load();

    if (!mounted) return;
    setState(() => _isConnecting = false);

    switch (result) {
      case ConnResult.ok:
      case ConnResult.locked:
        TextInput.finishAutofillContext();
        await state.watchByDefault();
      case ConnResult.unauthorized:
        if (usedSaved) await _forgetSavedPassword(keepAutoLogin: true);
        if (!mounted) return;
        setState(() => _error = usedSaved
            ? 'The saved password was rejected.\nEnter the password for $url.'
            : typed.isEmpty
                ? 'This node requires a password.'
                : 'Authentication failed.\nCheck the password for $url.');
      case ConnResult.unreachable:
        setState(() =>
            _error = _unreachable(url, proxy, state.unreachableReason));
      case ConnResult.notBasicSwap:
        setState(() => _error =
            'Something answered at $url, but it is not a BasicSwap node.\n'
            'The password was not sent.');
    }
  }

  /// `basicswap://<host>:<port>[?ws=<port>][&auth=<key>]`, from the node's Tor page.
  Future<void> _scanPairingCode() async {
    final raw = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => const QrScannerScreen(title: 'Scan the pairing code'),
      ),
    );
    if (raw == null || !mounted) return;
    final uri = Uri.tryParse(raw.trim());
    final clientKey = uri?.queryParameters['auth'];
    if (uri == null ||
        uri.scheme != 'basicswap' ||
        uri.host.isEmpty ||
        !uri.hasPort ||
        (clientKey != null && !BuiltInTor.isClientKey(clientKey))) {
      setState(() => _error = 'That is not a BasicSwap pairing code.');
      return;
    }
    setState(() {
      _error = null;
      _urlController.text = 'http://${uri.host}:${uri.port}';
      _scannedWsPort = int.tryParse(uri.queryParameters['ws'] ?? '');
      _scannedClientKey = clientKey;
      if (clientKey != null ||
          (uri.host.endsWith('.onion') && _proxyChoice == _ProxyChoice.off)) {
        _proxyChoice = _ProxyChoice.builtInTor;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: AutofillGroup(child: _buildForm()),
      ),
    );
  }

  Widget _buildForm() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 40),
          const FormHero(
            icon: Icons.swap_horiz,
            title: 'BikeShed',
            subtitle: 'Connect to your BasicSwap node',
          ),
          const SizedBox(height: 40),
          const FieldLabel('Server URL'),
          TextField(
            controller: _urlController,
            keyboardType: TextInputType.url,
            // Username first: a manager looks for one beside a password.
            autofillHints: const [AutofillHints.username, AutofillHints.url],
            style: const TextStyle(color: Colors.white),
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              hintText: 'http://192.168.1.x:12700',
              prefixIcon: Icon(Icons.link, color: AppColors.textMuted),
            ),
          ),
          const SizedBox(height: 16),
          const FieldLabel('SOCKS5 proxy'),
          DropdownButtonFormField<_ProxyChoice>(
            key: ValueKey(_proxyChoice),
            initialValue: _proxyChoice,
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.vpn_lock, color: AppColors.textMuted),
            ),
            dropdownColor: AppColors.surface,
            isExpanded: true,
            style: const TextStyle(color: Colors.white, fontSize: 15),
            items: [
              for (final choice in _ProxyChoice.values)
                DropdownMenuItem(
                  value: choice,
                  child: Text(choice.preset == null ||
                          choice == _ProxyChoice.builtInTor
                      ? choice.label
                      : '${choice.label} - ${choice.preset!.port}'),
                ),
            ],
            onChanged: (choice) {
              if (choice != null) setState(() => _proxyChoice = choice);
            },
          ),
          if (_proxyChoice == _ProxyChoice.custom) ...[
            const SizedBox(height: 8),
            TextField(
              controller: _proxyController,
              keyboardType: TextInputType.url,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(hintText: 'host:port'),
            ),
          ],
          const SizedBox(height: 16),
          const FieldLabel('Password (optional)'),
          TextField(
            controller: _passwordController,
            obscureText: _obscurePassword,
            autofillHints: const [AutofillHints.password],
            style: const TextStyle(color: Colors.white),
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: _willUseSavedPassword
                  ? 'Using the saved password'
                  : 'Leave blank if no password set',
              helperText:
                  _willUseSavedPassword ? 'Type to use a different one.' : null,
              helperStyle: const TextStyle(
                  color: AppColors.textFaint, fontSize: 13),
              prefixIcon: const Icon(Icons.lock_outline, color: AppColors.textMuted),
              suffixIcon: IconButton(
                icon: Icon(
                  _obscurePassword ? Icons.visibility_off : Icons.visibility,
                  color: AppColors.textMuted,
                ),
                onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
              ),
            ),
          ),
          if (_hasSavedPassword)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed:
                    _isConnecting ? null : () => _forgetSavedPassword(),
                icon: const Icon(Icons.delete_outline,
                    size: 16, color: AppColors.danger),
                label: const Text('Forget the saved password',
                    style: TextStyle(color: AppColors.danger, fontSize: 13)),
              ),
            ),
          CheckboxListTile(
            value: _autoLogin,
            onChanged: (v) => setState(() => _autoLogin = v ?? false),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text('Stay signed in',
                style: TextStyle(color: AppColors.text, fontSize: 15)),
          ),
          if (_error != null) ...[
            const SizedBox(height: 16),
            ErrorBox(_error!),
          ],
          const SizedBox(height: 24),
          BusyButton('Connect',
              busy: _isConnecting, onPressed: _isConnecting ? null : _connect),
          if (context.select<AppState, String?>((s) => s.torStatus)
              case final status?) ...[
            const SizedBox(height: 8),
            Text(
              status,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textMuted, fontSize: 14),
            ),
          ],
          if (qrScanSupported) ...[
            const SizedBox(height: 12),
            WideOutlinedButton(
              icon: Icons.qr_code_scanner,
              label: 'Scan pairing code',
              onPressed: _isConnecting ? null : _scanPairingCode,
            ),
          ],
        ],
      ),
    );
  }
}
