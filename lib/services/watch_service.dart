import 'package:flutter/services.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'node_watcher.dart';
import 'notification_log.dart';
import 'watch_settings.dart';

class WatchService {
  static const _serviceId = 2601;

  /// specialUse: from Android 15 a dataSync service is capped at six hours a day.
  static const _serviceTypes = [ForegroundServiceTypes.specialUse];

  static void _init(WatchSettings settings) {
    final socket = settings.transport == WatchTransport.websocket;
    final interval = socket ? 60000 : settings.pollSeconds * 1000;

    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'node_watch',
        channelName: 'Node watcher',
        channelDescription: 'Keeps the connection to your node open.',
        channelImportance: NotificationChannelImportance.LOW,
        priority: NotificationPriority.LOW,
        onlyAlertOnce: true,
      ),
      iosNotificationOptions: const IOSNotificationOptions(),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.repeat(interval),
        // A frame on an open socket wakes the CPU; the poller's timer does not.
        allowWakeLock: !socket,
        allowWifiLock: false,
      ),
    );
  }

  static Future<bool> get isRunning => FlutterForegroundTask.isRunningService;

  /// Never asks for a permission: it runs at launch with no user attending.
  static Future<bool> resume(WatchSettings settings) async {
    if (await FlutterForegroundTask.checkNotificationPermission() !=
        NotificationPermission.granted) {
      return false;
    }
    return await start(settings) == null;
  }

  static Future<String?> ensurePermission() async {
    if (await FlutterForegroundTask.checkNotificationPermission() ==
        NotificationPermission.granted) {
      return null;
    }
    final granted = await FlutterForegroundTask.requestNotificationPermission();
    return granted == NotificationPermission.granted
        ? null
        : 'Android is blocking notifications for this app.';
  }

  static Future<String?> start(WatchSettings settings) async {
    final denied = await ensurePermission();
    if (denied != null) return denied;

    _init(settings);
    // restartService, soon after a start, left the watcher stuck on
    // "Starting…"; the wake lock only changes on a start.
    await stop();

    final result = await FlutterForegroundTask.startService(
      serviceId: _serviceId,
      serviceTypes: _serviceTypes,
      notificationTitle: 'Watching your node',
      notificationText: 'Starting…',
      notificationButtons: const [
        NotificationButton(id: NodeWatcher.exitAction, text: 'Exit'),
      ],
      // Read through a manifest meta-data entry; a name matching none falls back
      // to the launcher icon.
      notificationIcon: const NotificationIcon(
        metaDataName: 'blue.bikeshed.NOTIFICATION_ICON',
      ),
      callback: startNodeWatcher,
    );
    return result is ServiceRequestFailure ? '${result.error}' : null;
  }

  static void listenForExit() =>
      FlutterForegroundTask.addTaskDataCallback(_onWatcherData);

  static void _onWatcherData(Object data) {
    if (data == NodeWatcher.exitAction) SystemNavigator.pop();
  }

  static Future<void> stop() async {
    if (await isRunning) await FlutterForegroundTask.stopService();
  }

  static Future<void> forgetHistory() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(NodeWatcher.seenKey);
    await prefs.remove(NodeWatcher.balancesKey);
    await prefs.remove(NodeWatcher.updateKey);
    await prefs.remove(NotificationLog.storageKey);
  }

  static Future<void> requestBatteryExemption() =>
      FlutterForegroundTask.requestIgnoreBatteryOptimization();

  static Future<bool> get batteryExempt =>
      FlutterForegroundTask.isIgnoringBatteryOptimizations;
}
