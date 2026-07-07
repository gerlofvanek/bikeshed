import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum NotificationKind {
  bid,
  offer,
  wallet,
  node,

  other;

  static NotificationKind byName(String? name) =>
      values.asNameMap()[name] ?? other;
}

class LoggedNotification {
  const LoggedNotification({
    required this.key,
    required this.title,
    required this.body,
    required this.at,
    this.kind = NotificationKind.other,
    this.target,
    this.read = false,
  });

  final String key;

  final String title;
  final String body;
  final DateTime at;

  final NotificationKind kind;

  final String? target;

  final bool read;

  bool get canOpen => target != null && kind != NotificationKind.other;

  LoggedNotification asRead() => LoggedNotification(
        key: key,
        title: title,
        body: body,
        at: at,
        kind: kind,
        target: target,
        read: true,
      );

  Map<String, dynamic> toJson() => {
        'key': key,
        'title': title,
        'body': body,
        'at': at.millisecondsSinceEpoch,
        'kind': kind.name,
        if (target != null) 'target': target,
        if (read) 'read': true,
      };

  static LoggedNotification? fromJson(Map<String, dynamic> json) {
    final key = json['key'];
    final at = json['at'];
    if (key is! String || at is! int) return null;
    return LoggedNotification(
      key: key,
      title: (json['title'] ?? '').toString(),
      body: (json['body'] ?? '').toString(),
      at: DateTime.fromMillisecondsSinceEpoch(at),
      kind: NotificationKind.byName(json['kind'] as String?),
      target: json['target'] as String?,
      read: json['read'] == true,
    );
  }
}

/// Written from both isolates; each caches the preferences, so reload before
/// writing.
class NotificationLog extends ChangeNotifier {
  static const storageKey = 'notification_log';

  static const dataMessage = 'notification_logged';

  static const cap = 50;

  NotificationLog() {
    FlutterForegroundTask.addTaskDataCallback(_onWatcherData);
  }

  List<LoggedNotification> _entries = const [];
  List<LoggedNotification> get entries => _entries;

  int get unread => _entries.where((e) => !e.read).length;

  @override
  void dispose() {
    FlutterForegroundTask.removeTaskDataCallback(_onWatcherData);
    super.dispose();
  }

  void _onWatcherData(Object data) {
    if (data == dataMessage) load();
  }

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    _entries = _decode(prefs.getString(storageKey));
    notifyListeners();
  }

  Future<void> markAllRead() async {
    if (unread == 0) return;
    _entries = [for (final entry in _entries) entry.asRead()];
    notifyListeners();
    await _save();
  }

  Future<void> clear() async {
    if (_entries.isEmpty) return;
    _entries = const [];
    notifyListeners();
    await _save();
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    await prefs.setString(storageKey, _encode(_entries));
  }

  static Future<void> record({
    required String key,
    required String title,
    required String body,
    required NotificationKind kind,
    String? target,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      final entries = _decode(prefs.getString(storageKey))
        ..removeWhere((e) => e.key == key);
      entries.insert(
        0,
        LoggedNotification(
          key: key,
          title: title,
          body: body,
          at: DateTime.now(),
          kind: kind,
          target: target,
        ),
      );
      if (entries.length > cap) entries.removeRange(cap, entries.length);
      await prefs.setString(storageKey, _encode(entries));
    } catch (_) {
    }
  }

  static List<LoggedNotification> _decode(String? raw) {
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      return [
        for (final item in decoded)
          if (item is Map<String, dynamic>) ?LoggedNotification.fromJson(item),
      ];
    } catch (_) {
      return [];
    }
  }

  static String _encode(List<LoggedNotification> entries) =>
      jsonEncode([for (final entry in entries) entry.toJson()]);
}
