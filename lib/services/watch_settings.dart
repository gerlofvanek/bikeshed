import 'package:shared_preferences/shared_preferences.dart';
import '../models/node_event.dart';

enum WatchTransport {
  poll,

  websocket;

  static WatchTransport fromName(String? name) =>
      values.asNameMap()[name] ?? poll;
}

class WatchSettings {
  static const _enabledKey = 'watch_enabled';
  static const _transportKey = 'watch_transport';
  static const _transportChosenKey = 'watch_transport_chosen';
  static const _pollKey = 'watch_poll_seconds';
  static const _portKey = 'watch_ws_port';
  static const _categoriesKey = 'watch_categories';

  static const minPollSeconds = 15;

  /// The node caches only the last ten notifications.
  static const maxPollSeconds = 90;
  static const defaultPollSeconds = 60;

  /// The node's own default when `wsport` is unset.
  static const defaultWsPort = 11700;

  final bool enabled;
  final WatchTransport transport;

  /// Until set, the transport follows whether the app reached the socket.
  final bool transportChosen;
  final int pollSeconds;
  final int wsPort;
  final Set<WatchCategory> categories;

  const WatchSettings({
    required this.enabled,
    required this.transport,
    required this.transportChosen,
    required this.pollSeconds,
    required this.wsPort,
    required this.categories,
  });

  static WatchSettings get defaults => WatchSettings(
        enabled: false,
        transport: WatchTransport.poll,
        transportChosen: false,
        pollSeconds: defaultPollSeconds,
        wsPort: defaultWsPort,
        categories:
            WatchCategory.values.where((c) => c.onByDefault).toSet(),
      );

  WatchSettings copyWith({
    bool? enabled,
    WatchTransport? transport,
    bool? transportChosen,
    int? pollSeconds,
    int? wsPort,
    Set<WatchCategory>? categories,
  }) =>
      WatchSettings(
        enabled: enabled ?? this.enabled,
        transport: transport ?? this.transport,
        transportChosen: transportChosen ?? this.transportChosen,
        pollSeconds: pollSeconds ?? this.pollSeconds,
        wsPort: wsPort ?? this.wsPort,
        categories: categories ?? this.categories,
      );

  static Future<bool> get undecided async =>
      (await SharedPreferences.getInstance()).getBool(_enabledKey) == null;

  /// SharedPreferences caches per isolate, so the watcher must reload.
  static Future<WatchSettings> load({bool reload = false}) async {
    final prefs = await SharedPreferences.getInstance();
    if (reload) await prefs.reload();

    final stored = prefs.getStringList(_categoriesKey);
    final categories = stored == null
        ? defaults.categories
        : stored.map(WatchCategory.byName).nonNulls.toSet();

    return WatchSettings(
      enabled: prefs.getBool(_enabledKey) ?? false,
      transport: WatchTransport.fromName(prefs.getString(_transportKey)),
      transportChosen: prefs.getBool(_transportChosenKey) ?? false,
      pollSeconds: (prefs.getInt(_pollKey) ?? defaultPollSeconds)
          .clamp(minPollSeconds, maxPollSeconds),
      wsPort: prefs.getInt(_portKey) ?? defaultWsPort,
      categories: categories,
    );
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_enabledKey, enabled);
    await prefs.setString(_transportKey, transport.name);
    await prefs.setBool(_transportChosenKey, transportChosen);
    await prefs.setInt(_pollKey, pollSeconds);
    await prefs.setInt(_portKey, wsPort);
    await prefs.setStringList(
        _categoriesKey, categories.map((c) => c.name).toList());
  }
}
