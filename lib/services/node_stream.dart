import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'socks_proxy.dart';

enum NodeFeed { wallets, bids, offers, sentOffers, amm }

/// dart:io sends no keepalive; a socket dropped without a FIN (Tor, a
/// network change) would otherwise stay open and silent.
Future<WebSocket> connectNodeSocket(
    String baseUrl, int port, SocksProxy? proxy) async {
  final http =
      Uri.parse(baseUrl.startsWith('http') ? baseUrl : 'http://$baseUrl');
  final scheme = http.scheme == 'https' ? 'wss' : 'ws';
  final socket = await WebSocket.connect('$scheme://${http.host}:$port',
          customClient: proxy?.httpClient())
      .timeout(const Duration(seconds: 15));
  return socket..pingInterval = const Duration(seconds: 30);
}

Map<dynamic, dynamic>? decodeNodeFrame(dynamic frame) {
  try {
    final decoded = jsonDecode(frame.toString());
    return decoded is Map ? decoded : null;
  } catch (_) {
    return null;
  }
}

class OfferEvent {
  const OfferEvent(this.offerId, {this.coinFrom, this.coinTo});

  final String offerId;
  final int? coinFrom;
  final int? coinTo;
}

class NodeStream {
  NodeStream({
    required this.baseUrl,
    required this.port,
    required this.proxy,
    required this.ownsOffer,
    required this.onConnected,
    required this.onOffer,
  });

  final String baseUrl;
  final int port;
  final SocksProxy? proxy;

  /// offer_revoked and offer_expired also come for the network's offers.
  final bool Function(String offerId) ownsOffer;

  final void Function(bool connected) onConnected;
  final void Function(OfferEvent event) onOffer;

  static const _feedsByEvent = <String, List<NodeFeed>>{
    'coin_balance_updated': [NodeFeed.wallets],
    'sweep_completed': [NodeFeed.wallets],
    'swap_completed': [NodeFeed.bids, NodeFeed.wallets, NodeFeed.amm],
    'new_bid': [NodeFeed.bids],
    'bid_accepted': [NodeFeed.bids, NodeFeed.amm],
    'bid_changed': [NodeFeed.bids],
    'new_offer': [NodeFeed.offers],
    'offer_created': [NodeFeed.offers, NodeFeed.sentOffers, NodeFeed.amm],
    'offer_revoked': [NodeFeed.offers],
    'offer_expired': [NodeFeed.offers],
  };

  static const _ownOfferEvents = {'offer_revoked', 'offer_expired'};

  static const _firstRetry = Duration(seconds: 5);
  static const _maxRetry = Duration(seconds: 60);

  final _feeds = StreamController<NodeFeed>.broadcast();
  Stream<NodeFeed> get feeds => _feeds.stream;

  WebSocket? _socket;
  StreamSubscription<dynamic>? _sub;
  Timer? _retryTimer;
  Duration _retry = _firstRetry;
  bool _closed = false;
  bool _everConnected = false;

  /// A port that fails first is given up on: most proxied nodes expose only
  /// the web port.
  Future<void> start() async {
    if (_closed || _socket != null) return;
    try {
      final socket = await connectNodeSocket(baseUrl, port, proxy);
      if (_closed) {
        await socket.close();
        return;
      }
      _socket = socket;
      _everConnected = true;
      _retry = _firstRetry;
      onConnected(true);
      _sub = socket.listen(
        _onFrame,
        onDone: _reconnect,
        onError: (_) => _reconnect(),
        cancelOnError: true,
      );
    } catch (_) {
      _reconnect();
    }
  }

  Future<void> close() async {
    _closed = true;
    _retryTimer?.cancel();
    _retryTimer = null;
    await _sub?.cancel();
    _sub = null;
    await _socket?.close();
    _socket = null;
    await _feeds.close();
  }

  void _reconnect() {
    _sub?.cancel();
    _sub = null;
    _socket = null;
    if (_closed) return;
    onConnected(false);
    if (!_everConnected || _retryTimer != null) return;
    _retryTimer = Timer(_retry, () {
      _retryTimer = null;
      start();
    });
    final next = _retry * 2;
    _retry = next > _maxRetry ? _maxRetry : next;
  }

  void _onFrame(dynamic frame) {
    final decoded = decodeNodeFrame(frame);
    if (decoded == null) return;
    final event = (decoded['event'] ?? '').toString();
    final feeds = _feedsByEvent[event];
    if (feeds == null || _feeds.isClosed) return;
    for (final feed in feeds) {
      _feeds.add(feed);
    }
    final offerId = (decoded['offer_id'] ?? '').toString();
    if (event == 'new_offer') {
      onOffer(OfferEvent(offerId,
          coinFrom: int.tryParse('${decoded['coin_from']}'),
          coinTo: int.tryParse('${decoded['coin_to']}')));
    } else if (_ownOfferEvents.contains(event)) {
      onOffer(OfferEvent(offerId));
    }
    if (_ownOfferEvents.contains(event) && ownsOffer(offerId)) {
      _feeds
        ..add(NodeFeed.sentOffers)
        ..add(NodeFeed.amm);
    }
  }
}
