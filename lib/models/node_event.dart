import '../services/notification_log.dart';
import '../services/notifications.dart';
import '../util/decimals.dart';
import '../util/ids.dart';
import '../util/json_num.dart';

enum WatchCategory {
  bids('Bids', 'Bids arriving on your offers, and yours being accepted.'),
  swaps('Swaps', 'Swaps reaching completion.'),
  wallet('Wallet activity',
      'Coins arriving or leaving your wallets, and lite-wallet sweeps.'),
  node('Node updates', 'New BasicSwap releases.'),
  offers('New offers', 'Every offer seen on the network, not just yours.');

  const WatchCategory(this.label, this.detail);

  final String label;
  final String detail;

  static WatchCategory? byName(String name) => values.asNameMap()[name];

  bool get onByDefault => this != WatchCategory.offers;
}

/// The node's NotificationTypes (basicswap_util.py). Key on the numeric id:
/// entries stored with the socket off have no `event` name.
enum NodeEventType {
  offerReceived(1, 'new_offer', 'New offer'),
  bidReceived(2, 'new_bid', 'New bid'),
  bidAccepted(3, 'bid_accepted', 'Bid accepted'),
  swapCompleted(4, 'swap_completed', 'Swap completed'),
  updateAvailable(5, 'update_available', 'Node update available'),
  sweepCompleted(6, 'sweep_completed', 'Sweep completed');

  const NodeEventType(this.id, this.wsName, this.label);

  final int id;
  final String wsName;
  final String label;

  static NodeEventType? fromId(int id) =>
      values.where((t) => t.id == id).firstOrNull;

  static NodeEventType? fromWsName(String name) =>
      values.where((t) => t.wsName == name).firstOrNull;

  EventChannel get channel => switch (this) {
        NodeEventType.offerReceived => EventChannel.newOffer,
        NodeEventType.bidReceived => EventChannel.newBid,
        NodeEventType.bidAccepted => EventChannel.bidAccepted,
        NodeEventType.swapCompleted => EventChannel.swapCompleted,
        NodeEventType.updateAvailable => EventChannel.updateAvailable,
        NodeEventType.sweepCompleted => EventChannel.sweepCompleted,
      };

  WatchCategory get category => switch (this) {
        NodeEventType.offerReceived => WatchCategory.offers,
        NodeEventType.bidReceived ||
        NodeEventType.bidAccepted =>
          WatchCategory.bids,
        NodeEventType.swapCompleted => WatchCategory.swaps,
        NodeEventType.updateAvailable => WatchCategory.node,
        NodeEventType.sweepCompleted => WatchCategory.wallet,
      };
}

class NodeEvent {
  final NodeEventType type;
  final Map<String, dynamic> data;

  /// Polled feed only: a display string in the node's local time.
  final String? stamp;

  const NodeEvent({required this.type, required this.data, this.stamp});

  String get key {
    final id = data['bid_id'] ??
        data['offer_id'] ??
        data['txid'] ??
        data['latest_version'] ??
        stamp ??
        '';
    return '${type.id}:$id';
  }

  String? get notificationTarget {
    final id = switch (type.channel.kind) {
      NotificationKind.bid => data['bid_id'],
      NotificationKind.offer => data['offer_id'],
      NotificationKind.wallet => data['ticker'] ?? data['coin_name'],
      _ => null,
    };
    final text = (id ?? '').toString();
    return text.isEmpty ? null : text;
  }

  String describe(Map<int, String> coinNames) {
    switch (type) {
      case NodeEventType.offerReceived:
        final from = _coin(coinNames, data['coin_from']);
        final to = _coin(coinNames, data['coin_to']);
        if (from == null || to == null) return _short(data['offer_id']);
        return '$from for $to';
      case NodeEventType.bidReceived:
        final swap = (data['type'] ?? '').toString();
        final on = _short(data['offer_id']);
        return swap.isEmpty ? 'On offer $on' : 'On offer $on ($swap)';
      case NodeEventType.bidAccepted:
      case NodeEventType.swapCompleted:
        return 'Bid ${_short(data['bid_id'])}';
      case NodeEventType.updateAvailable:
        final latest = (data['latest_version'] ?? '?').toString();
        final current = (data['current_version'] ?? '').toString();
        if (current.isEmpty) return 'BasicSwap v$latest is available';
        return 'BasicSwap v$current → v$latest';
      case NodeEventType.sweepCompleted:
        final amount = optDouble(data['amount']);
        final ticker = (data['ticker'] ?? data['coin_name'] ?? '').toString();
        if (amount == null) return 'Swept to the RPC wallet';
        return '${plainAmount(amount)} $ticker swept to the RPC wallet';
    }
  }

  static String? _coin(Map<int, String> names, dynamic id) {
    if (id is! num) return null;
    return names[id.toInt()];
  }

  static String _short(dynamic id) => shortId((id ?? '').toString());
}

/// coin_balance_updated carries no direction or amount, so the watcher
/// diffs /json/walletbalances.
class BalanceAlert {
  final String ticker;
  final String symbol;
  final double delta;
  final double total;

  const BalanceAlert({
    required this.ticker,
    required this.symbol,
    required this.delta,
    required this.total,
  });

  bool get incoming => delta > 0;

  String get key =>
      'balance:$ticker:${DateTime.now().microsecondsSinceEpoch}';

  String get title => incoming ? '$symbol received' : '$symbol sent';

  String get body {
    final sign = incoming ? '+' : '-';
    return '$sign${plainAmount(delta.abs())} $symbol · now ${plainAmount(total)} '
        '$symbol';
  }
}
