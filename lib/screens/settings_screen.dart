import 'package:built_in_tor/built_in_tor.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../models/fiat.dart';
import '../models/node_event.dart';
import '../providers/app_state.dart';
import '../services/app_lock.dart';
import '../services/notification_log.dart';
import '../services/socks_proxy.dart';
import '../services/watch_service.dart';
import '../services/watch_settings.dart';
import '../theme.dart';
import '../widgets/label_value_row.dart';
import '../widgets/prompts.dart';
import 'app_lock_pin_setup_screen.dart';
import 'app_lock_setup_screen.dart';
import 'wallet_detail_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen>
    with WidgetsBindingObserver {
  Map<String, dynamic>? _node;
  String? _nodeError;
  bool _busy = false;

  bool _batteryExempt = true;

  String? _version;
  static const _versionChannel = MethodChannel('blue.bikeshed/version');
  static const _donateXmr = 'monero:89YyNHM1Qp27YpVutt9HWPDm1A5Gj9i9LXtkE48K'
      'yoZGQzjat9JyPn1CjJbxNUZckhdiy9DX2H95q3buVtkdFq8MVswrr8W';

  LockMethod? _pendingMethod;

  LockMethod get _method =>
      _pendingMethod ??
      context.read<AppLock>().config?.method ??
      LockMethod.picture;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadNode();
    _checkBatteryExemption();
    _loadVersion();
  }

  Future<void> _loadVersion() async {
    final version = await _versionChannel.invokeMethod<String>('get');
    if (mounted) setState(() => _version = version);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkBatteryExemption();
  }

  Future<void> _checkBatteryExemption() async {
    final exempt = await WatchService.batteryExempt;
    if (mounted) setState(() => _batteryExempt = exempt);
  }

  Future<void> _loadNode() async {
    try {
      final node = await context.read<AppState>().fetchNodeStatus();
      if (mounted) setState(() => _node = node);
    } catch (e) {
      if (mounted) setState(() => _nodeError = e.toString());
    }
  }

  Future<bool> _confirm(String title, String body, String action) => confirm(
      context,
      title: title,
      message: body,
      action: action,
      actionColor: AppColors.danger);

  Future<void> _lock() async {
    if (!await _confirm('Lock wallets',
        'Lock the node\'s wallets? You will need the passphrase to unlock them '
            'again.',
        'Lock')) {
      return;
    }
    if (!mounted) return;
    setState(() => _busy = true);
    final error = await context.read<AppState>().lockWallets();
    if (!mounted) return;
    setState(() => _busy = false);
    if (error != null) {
      toast(context, error, color: AppColors.danger);
    } else {
      _returnToRoot();
    }
  }

  void _returnToRoot() =>
      Navigator.of(context).popUntil((route) => route.isFirst);

  Future<void> _setAutoLogin(bool enabled) async {
    if (!enabled &&
        !await _confirm(
            'Turn off staying signed in',
            'The saved password is removed from this device. The current '
                'session stays connected.',
            'Turn off')) {
      return;
    }
    if (!mounted) return;
    await context.read<AppState>().setAutoLogin(enabled);
  }

  Future<void> _logout() => _forget(
      'Log out',
      'End this session and forget the password? The server address is '
          'kept so signing back in is one tap.',
      'Log out',
      (state) => state.logout());

  Future<void> _wipe() => _forget(
      'Wipe data',
      'Forget the server address, the saved password and everything cached '
          'about this node?',
      'Wipe',
      (state) => state.wipeData());

  Future<void> _forget(String title, String body, String action,
      Future<void> Function(AppState) forget) async {
    if (!await _confirm(title, body, action)) return;
    if (!mounted) return;
    final log = context.read<NotificationLog>();
    await forget(context.read<AppState>());
    await log.load();
    if (!mounted) return;
    _returnToRoot();
  }

  Future<void> _setAppLock(bool enabled) async {
    if (!enabled) {
      if (!await _confirm(
          'Turn off the app lock',
          'The combination is deleted from this device, along with any '
              'picture it was set against. The node\'s own passwords are '
              'unaffected.',
          'Turn off')) {
        return;
      }
      if (!mounted) return;
      await context.read<AppLock>().disable();
      return;
    }
    await _editAppLock();
  }

  Future<void> _editAppLock() async {
    final set = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => _method == LockMethod.pin
            ? const AppLockPinSetupScreen()
            : const AppLockSetupScreen(),
      ),
    );
    if (!mounted) return;
    if (set == true) {
      setState(() => _pendingMethod = null);
      toast(context, 'App lock set.', color: AppColors.success);
    } else if (context.read<AppLock>().enabled) {
      setState(() => _pendingMethod = null);
    }
  }

  Future<void> _setLockMethod(LockMethod method) async {
    if (method == _method) return;
    setState(() => _pendingMethod = method);
    if (context.read<AppLock>().enabled) await _editAppLock();
  }

  Future<void> _setWatching(bool enabled) async {
    setState(() => _busy = true);
    final error = await context.read<AppState>().setWatchEnabled(enabled);
    if (!mounted) return;
    setState(() => _busy = false);
    if (error != null) toast(context, error, color: AppColors.danger);
  }

  Future<void> _updateWatch(WatchSettings settings) async {
    final error = await context.read<AppState>().updateWatch(settings);
    if (!mounted || error == null) return;
    toast(context, error, color: AppColors.danger);
  }

  Future<void> _askWsPort(WatchSettings watch) async {
    final controller =
        TextEditingController(text: watch.wsPort.toString());
    final port = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('WebSocket port',
            style: TextStyle(color: AppColors.text)),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          style: const TextStyle(color: AppColors.text),
          decoration: const InputDecoration(
            helperText: 'The node\'s wsport, not its web port.',
            helperStyle: TextStyle(color: AppColors.textFaint),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel')),
          TextButton(
            onPressed: () =>
                Navigator.pop(ctx, int.tryParse(controller.text.trim())),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (port == null || port < 1 || port > 65535) return;
    await _updateWatch(watch.copyWith(wsPort: port));
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final lock = context.watch<AppLock>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Log out',
            onPressed: _logout,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _section('Server', [
            _row('Address', state.serverUrl ?? 'Not connected'),
            if (state.proxy != null) _row('Proxy', state.proxy.toString()),
            if (_nodeError != null)
              _row('Version', 'Unavailable')
            else if (_node == null)
              _row('Version', 'Loading…')
            else ...[
              _row('Version',
                  (_node!['current_version'] ?? 'unknown').toString()),
              if (_node!['update_available'] == true)
                _row('Update', 'v${_node!['latest_version']} available'),
            ],
            _row('Wallets', state.walletLocked ? 'Locked' : 'Unlocked'),
            _switch(
                'Stay signed in',
                state.autoLogin
                    ? 'Password saved in this device\'s keystore; reconnects '
                        'on launch.'
                    : 'Password is not stored.',
                state.autoLogin,
                _busy ? null : _setAutoLogin),
          ]),
          const SizedBox(height: 16),
          _watchSection(state),
          const SizedBox(height: 16),
          _appLockSection(lock),
          const SizedBox(height: 16),
          _section('Display', [
            _valueRow('Text size', '${(state.textScale * 100).round()}%'),
            Slider(
              value: state.textScale,
              min: AppState.minTextScale,
              max: AppState.maxTextScale,
              divisions:
                  (((AppState.maxTextScale - AppState.minTextScale) / 0.05))
                      .round(),
              activeColor: AppColors.accent,
              onChanged: (v) => context.read<AppState>().setTextScale(v),
            ),
            const Text(
              'Applies on top of the size set in Android\'s own display '
              'settings.',
              style: TextStyle(color: AppColors.textFaint, fontSize: 13),
            ),
            const SizedBox(height: 12),
            const Text('Accent colour',
                style: TextStyle(color: AppColors.text, fontSize: 15)),
            const SizedBox(height: 8),
            _accentPicker(state.accent),
            const SizedBox(height: 12),
            const Text('Fiat values',
                style: TextStyle(color: AppColors.text, fontSize: 15)),
            const SizedBox(height: 6),
            SegmentedButton<FiatCurrency?>(
              showSelectedIcon: false,
              segments: [
                const ButtonSegment(value: null, label: Text('Off')),
                for (final currency in FiatCurrency.selectable)
                  ButtonSegment(
                      value: currency, label: Text(currency.ticker)),
              ],
              selected: {state.fiatCurrency},
              onSelectionChanged: (choice) =>
                  context.read<AppState>().setFiatCurrency(choice.first),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 6),
              child: Text(
                'Prices come from the node, which reads them from the oracles '
                'enabled in its settings and caches them.',
                style: TextStyle(color: AppColors.textFaint, fontSize: 12),
              ),
            ),
            _switch(
                'Smart Buy market chart',
                'Shows the pair\'s recent market rate above the price limit.',
                state.smartBuyChart,
                state.setSmartBuyChart),
            _switch(
                'Debug UI',
                'Shows the controls that are not part of ordinary trading, '
                    'such as abandoning a bid.',
                state.debugUi,
                state.setDebugUi),
          ]),
          const SizedBox(height: 24),
          _action(
            icon: Icons.lock_outline,
            label: 'Lock wallets',
            detail: 'Requires the passphrase to use them again.',
            onTap: _busy || state.walletLocked ? null : _lock,
          ),
          if (lock.enabled && state.debugUi)
            _action(
              icon: Icons.phonelink_lock_outlined,
              label: 'Lock the app now',
              detail: 'Shuts this app until it is unlocked again.',
              onTap: lock.lockNow,
            ),
          if (state.debugUi && state.proxy == SocksProxy.builtInTor)
            _action(
              icon: Icons.article_outlined,
              label: 'Tor log',
              detail: 'What the built-in Tor printed since it last started.',
              onTap: _showTorLog,
            ),
          if (!_batteryExempt && state.debugUi)
            _action(
              icon: Icons.battery_saver,
              label: 'Ignore battery optimisation',
              detail: 'Stops Android throttling the watcher while the screen '
                  'is off.',
              onTap: WatchService.requestBatteryExemption,
            ),
          _action(
            icon: Icons.description_outlined,
            label: 'Open source licenses',
            detail: 'Attribution for Flutter and the packages this app '
                'bundles.',
            onTap: () => showLicensePage(
              context: context,
              applicationName: 'BikeShed',
              applicationVersion: _version,
            ),
          ),
          _action(
            icon: Icons.delete_forever,
            label: 'Wipe data',
            detail: 'Forgets the server, the password and everything cached.',
            color: AppColors.danger,
            onTap: _wipe,
          ),
          _action(
            icon: Icons.volunteer_activism,
            label: 'Donate XMR',
            onTap: () => openPaymentRequest(context, _donateXmr),
          ),
          if (_version != null)
            Padding(
              padding: const EdgeInsets.only(top: 24, bottom: 8),
              child: Text(
                'BikeShed $_version',
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.textFaint, fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }

  Widget _appLockSection(AppLock lock) {
    return _section('App lock', [
      _switch(
          'Lock this app',
          'A picture to drag your number onto, or a PIN. Guards this app '
              'only — the node keeps its own passwords.',
          lock.enabled,
          _busy ? null : _setAppLock),
      DropdownButtonFormField<LockMethod>(
        // Keyed: initialValue is read once per state.
        key: ValueKey(_method),
        initialValue: _method,
        decoration: const InputDecoration(labelText: 'Unlock with'),
        dropdownColor: AppColors.surface,
        isExpanded: true,
        style: const TextStyle(color: Colors.white, fontSize: 15),
        items: const [
          DropdownMenuItem(value: LockMethod.picture, child: Text('Picture')),
          DropdownMenuItem(value: LockMethod.pin, child: Text('PIN')),
        ],
        onChanged: _busy
            ? null
            : (choice) {
                if (choice != null) _setLockMethod(choice);
              },
      ),
      Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(
          _method == LockMethod.pin
              ? '${PinLockConfig.length} digits on a keypad. Works with a '
                  'screen reader and with one hand.'
              : 'Numbers scattered over a picture: drag yours onto the spot '
                  'you chose. Nothing to type, and nothing an onlooker can '
                  'carry away.',
          style: const TextStyle(color: AppColors.textFaint, fontSize: 12),
        ),
      ),
      if (lock.enabled) ...[
        const SizedBox(height: 4),
        _editTile(
            _method == LockMethod.pin ? 'Change the PIN' : 'Change the picture',
            _method == LockMethod.pin
                ? 'Set a different one.'
                : 'The picture, the number or the spot.',
            _editAppLock),
        const SizedBox(height: 4),
        const Text('Lock after',
            style: TextStyle(color: AppColors.textFaint, fontSize: 13)),
        const SizedBox(height: 4),
        SegmentedButton<int>(
          showSelectedIcon: false,
          segments: [
            for (final seconds in AppLock.graceOptions)
              ButtonSegment(value: seconds, label: Text(_graceLabel(seconds))),
          ],
          selected: {lock.graceSeconds},
          onSelectionChanged: (choice) =>
              context.read<AppLock>().setGraceSeconds(choice.first),
        ),
        const Padding(
          padding: EdgeInsets.only(top: 6),
          child: Text(
            'How long the app may sit in the background before it locks again.',
            style: TextStyle(color: AppColors.textFaint, fontSize: 12),
          ),
        ),
      ],
    ]);
  }

  String _graceLabel(int seconds) {
    if (seconds == 0) return 'At once';
    if (seconds < 60) return '${seconds}s';
    return '${seconds ~/ 60}m';
  }

  Widget _watchSection(AppState state) {
    final watch = state.watch;
    final polling = watch.transport == WatchTransport.poll;
    final needsPassword =
        polling && state.nodeRequiresAuth && !state.hasSavedPassword;

    return _section('Notifications', [
      _switch(
          'Watch this node',
          state.watchRunning
              ? 'Running. Android shows an ongoing notification while it is.'
              : 'Alerts for bids and swaps while the app is closed. Android '
                  'requires an ongoing notification to keep it running.',
          state.watchRunning,
          _busy ? null : _setWatching),
      if (needsPassword)
        const Padding(
          padding: EdgeInsets.only(bottom: 8),
          child: Text(
            'Polling signs in on its own, so it needs "Stay signed in" turned '
            'on above. The WebSocket needs no password.',
            style: TextStyle(color: AppColors.warning, fontSize: 13),
          ),
        ),
      const SizedBox(height: 4),
      const Text('How it listens',
          style: TextStyle(color: AppColors.textFaint, fontSize: 13)),
      SegmentedButton<WatchTransport>(
        showSelectedIcon: false,
        segments: const [
          ButtonSegment(
              value: WatchTransport.poll, label: Text('Polling')),
          ButtonSegment(
              value: WatchTransport.websocket, label: Text('WebSocket')),
        ],
        selected: {watch.transport},
        onSelectionChanged: (choice) =>
            _updateWatch(watch.copyWith(
                transport: choice.first, transportChosen: true)),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Text(
          polling
              ? 'Asks the node for its recent events over the address you '
                  'already signed in to. Nothing to change on the node.'
              : 'The node pushes events the moment they happen, but only if '
                  'wshost and wsport are set. That port has no password, so '
                  'expose it only across a network you trust.',
          style: const TextStyle(color: AppColors.textFaint, fontSize: 12),
        ),
      ),
      if (polling) ...[
        _valueRow('Check every', '${watch.pollSeconds}s'),
        Slider(
          value: watch.pollSeconds.toDouble(),
          min: WatchSettings.minPollSeconds.toDouble(),
          max: WatchSettings.maxPollSeconds.toDouble(),
          divisions:
              (WatchSettings.maxPollSeconds - WatchSettings.minPollSeconds) ~/
                  15,
          activeColor: AppColors.accent,
          onChanged: (v) =>
              _updateWatch(watch.copyWith(pollSeconds: v.round())),
        ),
      ],
      _editTile(
          'WebSocket port',
          '${watch.wsPort} · ${switch (state.liveUpdates) {
            true => 'connected, open screens update live',
            false => 'not reachable, pull to refresh',
            null => 'checking',
          }}',
          () => _askWsPort(watch)),
      const SizedBox(height: 8),
      const Text('Tell me about',
          style: TextStyle(color: AppColors.textFaint, fontSize: 13)),
      for (final category in WatchCategory.values)
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          value: watch.categories.contains(category),
          activeColor: AppColors.accent,
          onChanged: (on) {
            final categories = Set<WatchCategory>.from(watch.categories);
            if (on == true) {
              categories.add(category);
            } else {
              categories.remove(category);
            }
            _updateWatch(watch.copyWith(categories: categories));
          },
          title: Text(category.label,
              style: const TextStyle(color: AppColors.text, fontSize: 14)),
          subtitle: Text(category.detail,
              style: const TextStyle(
                  color: AppColors.textFaint, fontSize: 12)),
        ),
    ]);
  }

  Widget _accentPicker(AppAccent current) {
    return Wrap(
      spacing: 12,
      children: [
        for (final accent in AppAccent.values)
          Semantics(
            label: accent.label,
            selected: accent == current,
            button: true,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: accent == current
                  ? null
                  : () => context.read<AppState>().setAccent(accent),
              child: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: accent.color,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: accent == current
                        ? AppColors.text
                        : Colors.transparent,
                    width: 2,
                  ),
                ),
                child: accent == current
                    ? const Icon(Icons.check,
                        size: 20, color: AppColors.onAccent)
                    : null,
              ),
            ),
          ),
      ],
    );
  }

  Widget _section(String title, List<Widget> children) => Material(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding: const EdgeInsets.symmetric(horizontal: 14),
            childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            iconColor: AppColors.textMuted,
            collapsedIconColor: AppColors.textMuted,
            title: Text(title,
                style: const TextStyle(
                    color: AppColors.text,
                    fontSize: 14,
                    fontWeight: FontWeight.bold)),
            children: children,
          ),
        ),
      );

  Future<void> _showTorLog() async {
    final log = await BuiltInTor.log();
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (context) => Scaffold(
        appBar: AppBar(
          title: const Text('Tor log'),
          actions: [
            IconButton(
              icon: const Icon(Icons.copy),
              tooltip: 'Copy',
              onPressed: () => Clipboard.setData(ClipboardData(text: log)),
            ),
          ],
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: SelectableText(
            log.isEmpty ? 'Nothing logged.' : log,
            style: const TextStyle(
                color: AppColors.text, fontSize: 12, fontFamily: 'monospace'),
          ),
        ),
      ),
    ));
  }

  Widget _switch(String title, String subtitle, bool value,
          ValueChanged<bool>? onChanged) =>
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: value,
        activeThumbColor: AppColors.accent,
        onChanged: onChanged,
        title: Text(title,
            style: const TextStyle(color: AppColors.text, fontSize: 15)),
        subtitle: Text(subtitle,
            style: const TextStyle(color: AppColors.textFaint, fontSize: 13)),
      );

  Widget _editTile(String title, String subtitle, VoidCallback onTap) =>
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(title,
            style: const TextStyle(color: AppColors.text, fontSize: 15)),
        subtitle: Text(subtitle,
            style: const TextStyle(color: AppColors.textFaint, fontSize: 13)),
        trailing: const Icon(Icons.edit, color: AppColors.textMuted),
        onTap: onTap,
      );

  Widget _valueRow(String label, String value) => Row(
        children: [
          Text(label,
              style: const TextStyle(color: AppColors.text, fontSize: 15)),
          const Spacer(),
          Text(value,
              style: const TextStyle(color: AppColors.textMuted, fontSize: 14)),
        ],
      );

  Widget _row(String label, String value) =>
      LabelValueRow(label, value, labelWidth: 90, selectable: true);

  Widget _action({
    required IconData icon,
    required String label,
    String? detail,
    required VoidCallback? onTap,
    Color color = AppColors.textMuted,
  }) {
    final enabled = onTap != null;
    return Opacity(
      opacity: enabled ? 1 : 0.4,
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(icon, color: color),
        title: Text(label, style: TextStyle(color: color, fontSize: 15)),
        subtitle: detail == null
            ? null
            : Text(detail,
                style:
                    const TextStyle(color: AppColors.textFaint, fontSize: 12)),
        onTap: onTap,
      ),
    );
  }
}
