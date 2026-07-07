import 'package:flutter/material.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:provider/provider.dart';
import 'providers/app_state.dart';
import 'screens/app_lock_screen.dart';
import 'screens/home_screen.dart';
import 'screens/setup_screen.dart';
import 'screens/unlock_screen.dart';
import 'services/app_lock.dart';
import 'services/notification_log.dart';
import 'services/notifications.dart';
import 'services/payment_links.dart';
import 'theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // The plugin wants this before any foreground service call.
  FlutterForegroundTask.initCommunicationPort();
  AppNotifications.listenForTaps();
  PaymentLinks.listen();
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AppState()..initialize()),
        ChangeNotifierProvider(create: (_) => AppLock()..load()),
        ChangeNotifierProvider(create: (_) => NotificationLog()..load()),
      ],
      child: const BasicSwapApp(),
    ),
  );
}

void _rebuildAll(Element element) {
  element.markNeedsBuild();
  element.visitChildren(_rebuildAll);
}

class BasicSwapApp extends StatelessWidget {
  const BasicSwapApp({super.key});

  @override
  Widget build(BuildContext context) {
    final accent = context.select<AppState, AppAccent>((s) => s.accent);
    if (accent != AppColors.selected) {
      AppColors.selected = accent;
      // AppColors is not inherited, so nothing below would rebuild for it.
      (context as Element).visitChildren(_rebuildAll);
    }
    return MaterialApp(
      title: 'BikeShed',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      builder: (context, child) {
        // scale(1) is the device's own factor.
        final device = MediaQuery.textScalerOf(context).scale(1);
        final scale =
            context.watch<AppState>().textScale * AppState.baseTextScale;
        return MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(device * scale)),
          child: AppGate(child: child ?? const SizedBox.shrink()),
        );
      },
      home: const AppRouter(),
    );
  }
}

/// Around the navigator: a lock beneath pushed routes would not cover them.
class AppGate extends StatefulWidget {
  const AppGate({super.key, required this.child});

  final Widget child;

  @override
  State<AppGate> createState() => _AppGateState();
}

class _AppGateState extends State<AppGate> with WidgetsBindingObserver {
  /// Android paints before `resumed`, so the shield goes up on the way out;
  /// it also hides the app in the recents snapshot.
  bool _shielded = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final lock = context.read<AppLock>();
    final app = context.read<AppState>();
    switch (state) {
      case AppLifecycleState.paused:
        lock.noteBackgrounded();
        app.setForeground(false);
        _shield(lock);
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
        _shield(lock);
      case AppLifecycleState.resumed:
        lock.noteResumed();
        app.setForeground(true);
        context.read<NotificationLog>().load();
        if (_shielded) setState(() => _shielded = false);
      case AppLifecycleState.detached:
        break;
    }
  }

  void _shield(AppLock lock) {
    if (!lock.enabled || _shielded) return;
    setState(() => _shielded = true);
  }

  @override
  Widget build(BuildContext context) {
    final lock = context.watch<AppLock>();
    if (lock.loading) {
      return const Scaffold(body: SizedBox.shrink());
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        ExcludeSemantics(
          excluding: _shielded,
          child: Visibility(
            visible: !lock.locked,
            maintainState: true,
            maintainAnimation: true,
            maintainSize: true,
            child: widget.child,
          ),
        ),
        if (lock.locked) const _LockLayer(),
        if (_shielded) const _Shield(),
      ],
    );
  }
}

/// Its own navigator, so the forgotten-combination dialog has somewhere to go.
class _LockLayer extends StatelessWidget {
  const _LockLayer();

  @override
  Widget build(BuildContext context) {
    // Its pop notifications would make the first back press after unlock
    // close the app, and a hero controller can serve only one navigator.
    return NotificationListener<NavigationNotification>(
      onNotification: (_) => true,
      child: HeroControllerScope.none(
        child: Navigator(
          onGenerateRoute: (_) =>
              MaterialPageRoute(builder: (_) => const AppLockScreen()),
        ),
      ),
    );
  }
}

class _Shield extends StatelessWidget {
  const _Shield();

  @override
  Widget build(BuildContext context) {
    return AbsorbPointer(
      child: ColoredBox(
        color: AppColors.bg,
        child: Center(
          child: Icon(Icons.swap_horiz, color: AppColors.accent, size: 48),
        ),
      ),
    );
  }
}

class AppRouter extends StatefulWidget {
  const AppRouter({super.key});

  @override
  State<AppRouter> createState() => _AppRouterState();
}

class _AppRouterState extends State<AppRouter> {
  bool _wasLocked = false;

  /// The unlock screen replaces this route, so the stack is cleared to show it.
  void _onLocked(bool locked) {
    if (locked == _wasLocked) return;
    _wasLocked = locked;
    if (!locked) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Navigator.of(context).popUntil((route) => route.isFirst);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AppState>(
      builder: (context, state, _) {
        _onLocked(state.walletLocked);
        if (state.initializing) {
          return Scaffold(
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(color: AppColors.accent),
                  if (state.torStatus case final status?) ...[
                    const SizedBox(height: 16),
                    Text(status,
                        style: const TextStyle(
                            color: AppColors.textMuted, fontSize: 14)),
                  ],
                ],
              ),
            ),
          );
        }
        if (!state.isConfigured) return const SetupScreen();
        if (state.walletLocked) return const UnlockScreen();
        return const HomeScreen();
      },
    );
  }
}
