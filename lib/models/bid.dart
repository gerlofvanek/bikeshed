import 'swap_sides.dart';

class Bid {
  final String bidId;
  final String offerId;
  final String coinFrom;
  final String coinTo;
  final String amountFrom;
  final String? amountTo;
  final String bidRate;
  final String bidState;
  final String addrFrom;
  final int createdAt;
  final int expireAt;

  final String? planId;

  final String? planTarget;

  const Bid({
    required this.bidId,
    required this.offerId,
    required this.coinFrom,
    required this.coinTo,
    required this.amountFrom,
    required this.amountTo,
    required this.bidRate,
    required this.bidState,
    required this.addrFrom,
    required this.createdAt,
    required this.expireAt,
    this.planId,
    this.planTarget,
  });

  factory Bid.fromJson(Map<String, dynamic> json) {
    return Bid(
      bidId: (json['bid_id'] ?? '').toString(),
      offerId: (json['offer_id'] ?? '').toString(),
      coinFrom: (json['coin_from'] ?? '').toString(),
      coinTo: (json['coin_to'] ?? 'Unknown').toString(),
      amountFrom: (json['amount_from'] ?? '0').toString(),
      amountTo: json['amount_to']?.toString(),
      bidRate: (json['bid_rate'] ?? '0').toString(),
      bidState: (json['bid_state'] ?? 'Unknown').toString(),
      addrFrom: (json['addr_from'] ?? '').toString(),
      createdAt: (json['created_at'] as num?)?.toInt() ?? 0,
      expireAt: (json['expire_at'] as num?)?.toInt() ?? 0,
      planId: json['plan_id']?.toString(),
      planTarget: json['plan_target']?.toString(),
    );
  }

  SwapSides sides({required bool wasSent}) {
    final offered = amountFrom;
    final bidder = amountTo ?? '—';
    return SwapSides(
      sendAmount: wasSent ? bidder : offered,
      sendCoin: wasSent ? coinTo : coinFrom,
      receiveAmount: wasSent ? offered : bidder,
      receiveCoin: wasSent ? coinFrom : coinTo,
      rate: bidRate,
      rateUnit: '$coinTo/$coinFrom',
    );
  }

  /// The node stops checking `expire_at` once a swap is under way.
  static const _expirableStates = {
    'Sent',
    'Receiving',
    'Received',
    'Auto accept delay',
    'Auto accept failed',
    'Request sent',
    'Bid Sent',
    'Bid Received',
  };

  bool get canExpire => _expirableStates.contains(bidState);

  bool get isExpired =>
      canExpire && DateTime.now().millisecondsSinceEpoch ~/ 1000 > expireAt;

  bool get isSmartBuyLeg => planId != null && planId!.isNotEmpty;

  static const planFailedStates = {
    'Abandoned',
    'Auto accept failed',
    'Error',
    'Expired',
    'Failed',
    'Failed, refunded',
    'Failed, swiped',
    'Failed, swiped, sending mercy',
    'Failed, swiped, recovering',
    'Failed, swiped, recovered',
    'Failed, swiped, mercy unused',
    'Rejected',
    'Scriptless tx recovered',
    'Timed-out',
  };

  /// "Failed" and "Scriptless tx recovered" stay out: the node is still recovering the lock.
  static const _finalStates = {
    'Abandoned',
    'Completed',
    'Error',
    'Expired',
    'Failed, refunded',
    'Failed, swiped',
    'Failed, swiped, recovered',
    'Failed, swiped, mercy unused',
    'Rejected',
    'Timed-out',
    'Swap Completed',
    'Bid Error',
    'Bid Expired',
    'Bid Rejected',
  };

  static bool isFinalState(String state) => _finalStates.contains(state);

  bool get isPlanFailed => planFailedStates.contains(bidState);

  bool get isPlanSettled => isPlanFailed || isCompleted;

  static const _activeStates = {
    'Sent',
    'Received',
    'Accepted',
    'Bid Sent',
    'Bid Received',
    'Bid Accepted',
  };

  bool get isActive => _activeStates.contains(bidState);

  bool get isCompleted =>
      bidState == 'Completed' || bidState == 'Swap Completed';
  bool get isAbandoned => bidState.toLowerCase().contains('abandon');
  bool get isFailed =>
      !isAbandoned &&
      (planFailedStates.contains(bidState) ||
          bidState == 'Bid Rejected' ||
          bidState == 'Bid Expired' ||
          bidState == 'Bid Error' ||
          bidState.toLowerCase().contains('fail') ||
          bidState.toLowerCase().contains('error'));
}
