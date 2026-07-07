import 'dart:io';

import 'package:path_provider/path_provider.dart';

enum Snapshot {
  wallets('/json/walletbalances'),
  bids('/json/bids'),
  sentBids('/json/sentbids'),
  sentOffers('/json/sentoffers'),
  ammState('/amm/state'),
  ammPage('/amm');

  const Snapshot(this.path);

  final String path;

  static Snapshot? forPath(String path) =>
      values.where((s) => s.path == path).firstOrNull;
}

class NodeSnapshot {
  static Future<Directory> _dir() async =>
      Directory('${(await getApplicationSupportDirectory()).path}/snapshot');

  /// Written aside and renamed, so a read never meets half a file.
  static Future<void> save(Snapshot snapshot, String body) async {
    try {
      final dir = await _dir();
      await dir.create(recursive: true);
      final file = File('${dir.path}/${snapshot.name}');
      final temp = File('${file.path}.${DateTime.now().microsecondsSinceEpoch}');
      await temp.writeAsString(body, flush: true);
      await temp.rename(file.path);
    } catch (_) {}
  }

  static Future<Map<Snapshot, String>> load() async {
    final saved = <Snapshot, String>{};
    try {
      final dir = await _dir();
      for (final snapshot in Snapshot.values) {
        final file = File('${dir.path}/${snapshot.name}');
        if (await file.exists()) saved[snapshot] = await file.readAsString();
      }
    } catch (_) {}
    return saved;
  }

  static Future<void> clear() async {
    try {
      final dir = await _dir();
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {}
  }
}
