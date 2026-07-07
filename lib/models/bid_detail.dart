library;

import '../util/json_num.dart';

/// `/json/bids/<id>/states` returns `[at, kind, description]` triples with
/// `with_events`, and `[at, description]` pairs without.
class BidTimelineEntry {
  final DateTime at;
  final String kind;
  final String description;

  const BidTimelineEntry({
    required this.at,
    required this.kind,
    required this.description,
  });

  bool get isEvent => kind == 'event';

  factory BidTimelineEntry.fromJson(List entry) {
    final at = DateTime.fromMillisecondsSinceEpoch(
      ((entry.isNotEmpty ? entry[0] as num? : null)?.toInt() ?? 0) * 1000,
      isUtc: true,
    ).toLocal();
    final withKind = entry.length >= 3;
    return BidTimelineEntry(
      at: at,
      kind: withKind ? entry[1].toString() : 'state',
      description: withKind
          ? entry[2].toString()
          : entry.length > 1
              ? entry[1].toString()
              : '',
    );
  }
}

class BidDetail {
  final Map<String, dynamic> raw;

  const BidDetail(this.raw);

  String get coinFrom => _str('coin_from');
  String get coinTo => _str('coin_to');
  String get amountFrom => _str('amt_from');
  String get amountTo => _str('amt_to');
  String get bidRate => _str('bid_rate');
  String get bidState => _str('bid_state');
  String get stateDescription => _str('state_description');
  String get itxState => _str('itx_state');
  String get ptxState => _str('ptx_state');
  String get offerId => _str('offer_id');
  String get addrFrom => _str('addr_from');
  bool get wasSent => raw['was_sent'] == true;
  bool get canAbandon => raw['can_abandon'] == true;

  DateTime? get createdAt => _time('created_at');
  DateTime? get expiresAt => _time('expired_at');

  /// `[{type, txid, confirms}]`, present only when the swap has locked coins.
  List<Map<String, dynamic>> get txns => ((raw['txns'] as List?) ?? const [])
      .whereType<Map>()
      .map((t) => Map<String, dynamic>.from(t))
      .toList();

  String _str(String key) => (raw[key] ?? '').toString();

  DateTime? _time(String key) {
    final seconds = optInt(raw[key]);
    if (seconds == null || seconds <= 0) return null;
    return DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true)
        .toLocal();
  }
}
