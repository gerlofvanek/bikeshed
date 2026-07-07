import 'package:flutter/foundation.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'notification_log.dart';

/// Never reuse an id: Android restores a recreated channel's old settings.
enum EventChannel {
  newOffer('event_offer_new', 'New offers',
      'Offers appearing on the network, not just yours.'),
  newBid('event_bid_new', 'New bids', 'Bids arriving on your offers.'),
  bidAccepted(
      'event_bid_accepted', 'Bids accepted', 'Your bids being accepted.'),
  swapCompleted(
      'event_swap_completed', 'Swaps completed', 'Swaps reaching completion.'),
  sweepCompleted('event_sweep_completed', 'Sweeps',
      'Lite-wallet balances swept into the RPC wallet.'),
  coinsReceived(
      'event_coins_received', 'Coins received', 'A wallet balance going up.'),
  coinsSent('event_coins_sent', 'Coins sent', 'A wallet balance going down.'),
  updateAvailable(
      'event_update_available', 'Node updates', 'New BasicSwap releases.');

  const EventChannel(this.id, this.title, this.description);

  final String id;
  final String title;
  final String description;

  NotificationKind get kind => switch (this) {
        EventChannel.newOffer => NotificationKind.offer,
        EventChannel.newBid ||
        EventChannel.bidAccepted ||
        EventChannel.swapCompleted =>
          NotificationKind.bid,
        EventChannel.sweepCompleted ||
        EventChannel.coinsReceived ||
        EventChannel.coinsSent =>
          NotificationKind.wallet,
        EventChannel.updateAvailable => NotificationKind.node,
      };
}

class AppNotifications {
  static const groupId = 'node_events_group';
  static const groupName = 'Node events';

  static const _legacyChannelId = 'node_events';

  static final _plugin = FlutterLocalNotificationsPlugin();

  static const _settings = InitializationSettings(
    // Status bar icons are drawn from alpha alone.
    android: AndroidInitializationSettings('@drawable/ic_stat_swap'),
  );

  static final tapped =
      ValueNotifier<({NotificationKind kind, String target})?>(null);

  static Future<void> init() async {
    await _plugin.initialize(settings: _settings);
    await _createChannels();
  }

  /// Taps reach the activity's engine, not the watcher's that posted them.
  static Future<void> listenForTaps() async {
    await _plugin.initialize(
      settings: _settings,
      onDidReceiveNotificationResponse: (response) =>
          _onTap(response.payload),
    );
    final launch = await _plugin.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp ?? false) {
      _onTap(launch!.notificationResponse?.payload);
    }
  }

  static void _onTap(String? payload) {
    final split = payload?.indexOf(':') ?? -1;
    if (split < 1) return;
    tapped.value = (
      kind: NotificationKind.byName(payload!.substring(0, split)),
      target: payload.substring(split + 1),
    );
  }

  static Future<void> _createChannels() async {
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android == null) return;
    await android.createNotificationChannelGroup(
      const AndroidNotificationChannelGroup(groupId, groupName),
    );
    for (final channel in EventChannel.values) {
      await android.createNotificationChannel(
        AndroidNotificationChannel(
          channel.id,
          channel.title,
          description: channel.description,
          groupId: groupId,
          importance: Importance.high,
        ),
      );
    }
    await android.deleteNotificationChannel(channelId: _legacyChannelId);
  }

  static Future<void> show({
    required String key,
    required String title,
    required String body,
    required EventChannel channel,
    String? target,
  }) async {
    await _plugin.show(
      id: _idFor(key),
      title: title,
      body: body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          channel.id,
          channel.title,
          channelDescription: channel.description,
          importance: Importance.high,
          priority: Priority.high,
          groupKey: groupId,
        ),
      ),
      payload: target == null ? null : '${channel.kind.name}:$target',
    );
    await NotificationLog.record(
      key: key,
      title: title,
      body: body,
      kind: channel.kind,
      target: target,
    );
    try {
      FlutterForegroundTask.sendDataToMain(NotificationLog.dataMessage);
    } catch (_) {
    }
  }

  /// String.hashCode is not stable across processes.
  static int _idFor(String key) {
    var hash = 0x811c9dc5;
    for (final unit in key.codeUnits) {
      hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
    }
    return hash & 0x7fffffff;
  }
}
