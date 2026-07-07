import 'swap_sides.dart';

class Offer {
  final String offerId;
  final String addrFrom;
  final String coinFrom;
  final String coinTo;
  final String amountFrom;
  final String amountTo;
  final String rate;

  /// In `coin_from`, the coin the maker sells.
  final String minBidAmount;
  final int createdAt;
  final int expireAt;
  final int lockType;
  final int lockValue;
  final bool isOwnOffer;
  final bool isRevoked;
  final bool isPublic;
  final int autoAcceptType;

  const Offer({
    required this.offerId,
    required this.addrFrom,
    required this.coinFrom,
    required this.coinTo,
    required this.amountFrom,
    required this.amountTo,
    required this.rate,
    required this.minBidAmount,
    required this.createdAt,
    required this.expireAt,
    required this.lockType,
    required this.lockValue,
    required this.isOwnOffer,
    required this.isRevoked,
    required this.isPublic,
    required this.autoAcceptType,
  });

  factory Offer.fromJson(Map<String, dynamic> json) {
    return Offer(
      offerId: (json['offer_id'] ?? '').toString(),
      addrFrom: (json['addr_from'] ?? '').toString(),
      coinFrom: (json['coin_from'] ?? '').toString(),
      coinTo: (json['coin_to'] ?? '').toString(),
      amountFrom: (json['amount_from'] ?? '0').toString(),
      amountTo: (json['amount_to'] ?? '0').toString(),
      rate: (json['rate'] ?? '0').toString(),
      minBidAmount: (json['min_bid_amount'] ?? '0').toString(),
      createdAt: (json['created_at'] as num?)?.toInt() ?? 0,
      expireAt: (json['expire_at'] as num?)?.toInt() ?? 0,
      lockType: (json['lock_type'] as num?)?.toInt() ?? 0,
      lockValue: (json['lock_value'] as num?)?.toInt() ?? 0,
      isOwnOffer: json['is_own_offer'] ?? false,
      isRevoked: json['is_revoked'] ?? false,
      isPublic: json['is_public'] ?? true,
      autoAcceptType: (json['auto_accept_type'] ?? 0) as int,
    );
  }

  SwapSides get sides {
    final maker = isOwnOffer;
    return SwapSides(
      sendAmount: maker ? amountFrom : amountTo,
      sendCoin: maker ? coinFrom : coinTo,
      receiveAmount: maker ? amountTo : amountFrom,
      receiveCoin: maker ? coinTo : coinFrom,
      rate: rate,
      rateUnit: '$coinTo/$coinFrom',
    );
  }

  bool get isExpired =>
      DateTime.now().millisecondsSinceEpoch ~/ 1000 > expireAt;

  Duration get timeLeft {
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final left = expireAt - now;
    return Duration(seconds: left < 0 ? 0 : left);
  }
}
