import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

/// One process for the whole app, shared by the UI and the watcher.
class BuiltInTor {
  static const _channel = MethodChannel('blue.bikeshed.tor');
  static const _startLimit = Duration(seconds: 30);
  static const _bootstrapLimit = Duration(minutes: 3);
  static const _lookupLimit = Duration(minutes: 5);
  static const _refetchEvery = Duration(seconds: 15);

  /// Only the app can open this socket, unlike a localhost port.
  static Future<InternetAddress> socks() async =>
      _unix(await _start(), 'socks');

  /// A fresh install, or finding an onion descriptor, can take longer than a node request.
  static Future<void> ready({
    required void Function(int percent) onBootstrap,
    required void Function() onLookup,
    String? onion,
    String? clientKey,
  }) async {
    final dir = await _start();
    final control = await _Control.open(dir);
    try {
      await _bootstrap(control, onBootstrap);
      if (onion != null) {
        final labels = onion.split('.');
        final address = labels[labels.length - 2];
        if (clientKey != null) await _addClientKey(control, address, clientKey);
        // A cached descriptor predates a client key added since.
        await _lookUp(control, address, onLookup, cached: clientKey == null);
      }
    } finally {
      control.close();
    }
  }

  static bool isClientKey(String key) => _base32(key)?.length == 32;

  static Future<void> forgetClientKeys() =>
      _channel.invokeMethod('forgetClientKeys');

  static Future<void> _addClientKey(
      _Control control, String address, String key) async {
    final bytes = _base32(key);
    if (bytes == null || bytes.length != 32) {
      throw const SocketException('The client key is not valid.');
    }
    // Permanent keeps it in ClientOnionAuthDir across restarts. 251 means it
    // replaced the key held for that address.
    final reply = (await control.request('ONION_CLIENT_AUTH_ADD $address '
            'x25519:${base64.encode(bytes)} Flags=Permanent'))
        .last;
    if (!reply.startsWith('250') && !reply.startsWith('251')) {
      throw SocketException('Tor refused the client key: $reply');
    }
  }

  static List<int>? _base32(String text) {
    const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
    final out = <int>[];
    var buffer = 0;
    var bits = 0;
    for (final char in text.trim().toUpperCase().split('')) {
      final value = alphabet.indexOf(char);
      if (value < 0) return null;
      buffer = (buffer << 5 | value) & 0xfff;
      bits += 5;
      if (bits >= 8) {
        bits -= 8;
        out.add(buffer >> bits & 0xff);
      }
    }
    return out;
  }

  static Future<void> _bootstrap(
      _Control control, void Function(int percent) onBootstrap) async {
    final deadline = DateTime.now().add(_bootstrapLimit);
    while (true) {
      final phase = (await control.send('GETINFO status/bootstrap-phase')).first;
      final percent =
          int.parse(RegExp(r'PROGRESS=(\d+)').firstMatch(phase)!.group(1)!);
      onBootstrap(percent);
      if (percent == 100) return;
      if (DateTime.now().isAfter(deadline)) {
        final summary = RegExp(r'SUMMARY="([^"]*)"').firstMatch(phase)?.group(1);
        throw SocketException(
            'Tor did not connect within ${_bootstrapLimit.inMinutes} min; '
            'it stopped at $percent%${summary == null ? '' : ', $summary'}.');
      }
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
  }

  static Future<void> _lookUp(_Control control, String address,
      void Function() onLookup, {required bool cached}) async {
    if (cached &&
        (await control.request('GETINFO hs/client/desc/id/$address'))
            .last
            .startsWith('250')) {
      return;
    }
    onLookup();
    await control.send('SETEVENTS HS_DESC');
    var asked = 0;
    final failures = <String, int>{};
    final deadline = DateTime.now().add(_lookupLimit);
    while (DateTime.now().isBefore(deadline)) {
      // Each fetch asks the next directory, and a stalled one is given two minutes.
      await control.send('HSFETCH $address');
      final next = DateTime.now().add(_refetchEvery);
      while (true) {
        final until = next.isBefore(deadline) ? next : deadline;
        final event = await control.event(until.difference(DateTime.now()));
        if (event == null) break;
        // 650 HS_DESC <action> <address> <auth> <directory> ...
        final fields = event.split(' ');
        if (fields.length < 4 || fields[1] != 'HS_DESC' || fields[3] != address) {
          continue;
        }
        switch (fields[2]) {
          case 'RECEIVED':
            return;
          case 'REQUESTED':
            asked++;
          case 'FAILED':
            final reason =
                RegExp(r'REASON=(\S+)').firstMatch(event)?.group(1) ?? 'UNKNOWN';
            failures[reason] = (failures[reason] ?? 0) + 1;
        }
      }
    }
    final answers = [
      for (final MapEntry(:key, :value) in failures.entries)
        '${key.toLowerCase().replaceAll('_', ' ')} ($value)'
    ];
    final directories = asked == 1 ? 'directory' : 'directories';
    final outcome = asked == 0
        ? 'it found no directory to ask'
        : answers.isEmpty
            ? 'it asked $asked $directories'
            : 'it asked $asked $directories, which answered ${answers.join(', ')}';
    throw SocketException('Tor could not find the node\'s onion service '
        'within ${_lookupLimit.inMinutes} min: $outcome.');
  }

  static Future<void> stop() => _channel.invokeMethod('stop');

  static Future<String> log() async {
    final dir = await _channel.invokeMethod<String>('directory');
    try {
      return await File('$dir/log').readAsString();
    } on FileSystemException {
      return '';
    }
  }

  static InternetAddress _unix(String dir, String name) =>
      InternetAddress('$dir/$name', type: InternetAddressType.unix);

  /// The cookie is written after the sockets open, and deleted before each start.
  static Future<String> _start() async {
    final String dir;
    try {
      dir = (await _channel.invokeMethod<String>('start'))!;
    } on PlatformException catch (e) {
      throw SocketException('Tor did not start: ${e.message}');
    }
    final cookie = File('$dir/control_auth_cookie');
    final deadline = DateTime.now().add(_startLimit);
    while (true) {
      if (await cookie.exists()) {
        try {
          (await Socket.connect(_unix(dir, 'socks'), 0)).destroy();
          return dir;
        } on SocketException {
          // Not listening yet: checked below.
        }
      }
      if (!(await _channel.invokeMethod<bool>('running'))!) {
        throw SocketException('Tor stopped: ${await _lastProblem(dir)}');
      }
      if (DateTime.now().isAfter(deadline)) {
        throw SocketException(
            'Tor did not open its sockets within ${_startLimit.inSeconds} s.');
      }
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
  }

  static Future<String> _lastProblem(String dir) async {
    try {
      final lines = await File('$dir/log').readAsLines();
      return lines.lastWhere(
          (line) => line.contains('[err]') || line.contains('[warn]'),
          orElse: () => lines.isEmpty ? 'it logged nothing.' : lines.last);
    } on FileSystemException {
      return 'it logged nothing.';
    }
  }
}

/// Lines are queued, so a timed wait never loses a later event.
class _Control {
  _Control._(this._socket) {
    _socket
        .cast<List<int>>()
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((line) {
      (line.startsWith('650 ') ? _events : _replies).add(line);
      _wake();
    }, onError: (_) => _end(), onDone: _end);
  }

  static Future<_Control> open(String dir) async {
    final control =
        _Control._(await Socket.connect(BuiltInTor._unix(dir, 'control'), 0));
    try {
      final cookie = await File('$dir/control_auth_cookie').readAsBytes();
      await control.send('AUTHENTICATE ${[
        for (final byte in cookie) byte.toRadixString(16).padLeft(2, '0')
      ].join()}');
    } catch (_) {
      control.close();
      rethrow;
    }
    return control;
  }

  final Socket _socket;
  final _replies = <String>[];
  final _events = <String>[];
  Completer<void>? _arrived;
  bool _ended = false;

  void _wake() {
    _arrived?.complete();
    _arrived = null;
  }

  void _end() {
    _ended = true;
    _wake();
  }

  Future<bool> _await(List<String> lines, [Duration? limit]) async {
    final deadline = limit == null ? null : DateTime.now().add(limit);
    while (lines.isEmpty) {
      if (_ended) {
        throw const SocketException('Tor closed its control connection.');
      }
      final arrived = (_arrived ??= Completer<void>()).future;
      if (deadline == null) {
        await arrived;
        continue;
      }
      try {
        await arrived.timeout(deadline.difference(DateTime.now()));
      } on TimeoutException {
        return lines.isNotEmpty;
      }
    }
    return true;
  }

  Future<String> _reply() async {
    await _await(_replies);
    return _replies.removeAt(0);
  }

  Future<List<String>> request(String command) async {
    _socket.write('$command\r\n');
    final lines = <String>[];
    while (true) {
      final line = await _reply();
      lines.add(line);
      if (line.length < 4) continue;
      if (line[3] == '+') {
        while (await _reply() != '.') {}
      } else if (line[3] == ' ') {
        return lines;
      }
    }
  }

  /// The error names only the command, keeping the cookie out of it.
  Future<List<String>> send(String command) async {
    final lines = await request(command);
    if (!lines.last.startsWith('250')) {
      throw SocketException(
          'Tor refused ${command.split(' ').first}: ${lines.last}');
    }
    return lines;
  }

  Future<String?> event(Duration limit) async =>
      await _await(_events, limit) ? _events.removeAt(0) : null;

  void close() => _socket.destroy();
}
