/// `coinFrom` is the coin received, `coinTo` the coin paid; rates are coinTo per coinFrom.
library;

import '../util/decimals.dart';
import 'bid.dart';

/// A retry re-plans against the live book; [planId] joins its legs to the buy.
class PlanShortfall {
  final String planId;

  final String coinFrom;
  final String coinTo;
  final double amount;

  final int legCount;

  const PlanShortfall({
    required this.planId,
    required this.coinFrom,
    required this.coinTo,
    required this.amount,
    required this.legCount,
  });

  static PlanShortfall? of(List<Bid> legs, double? minBid) {
    if (legs.isEmpty) return null;
    final first = legs.first;
    final planId = first.planId;
    if (planId == null || planId.isEmpty) return null;

    double sum(bool Function(Bid leg) test) => legs.where(test).fold(
        0.0, (total, leg) => total + (double.tryParse(leg.amountFrom) ?? 0));

    final target = double.tryParse(first.planTarget ?? '');
    final double unfilled;
    if (target != null) {
      // In-progress legs count, so the shortfall corrects itself if one later fails.
      unfilled = target - sum((leg) => !leg.isPlanFailed);
    } else {
      // Buys placed before the node stored a target.
      if (legs.any((leg) => !leg.isPlanSettled)) return null;
      unfilled = sum((leg) => leg.isPlanFailed);
    }

    if (unfilled <= 0 || unfilled < (minBid ?? 0)) return null;
    return PlanShortfall(
      planId: planId,
      coinFrom: first.coinFrom,
      coinTo: first.coinTo,
      amount: unfilled,
      legCount: legs.length,
    );
  }

  /// Four decimals, as the node's own client rounds a shortfall.
  String get amountLabel => plainAmount(double.parse(amount.toStringAsFixed(4)));
}

class PlanLeg {
  final String offerId;
  final String amount;
  final String rate;
  final String cost;
  final bool own;

  PlanLeg.fromJson(Map<String, dynamic> json)
      : offerId = (json['offer_id'] ?? '').toString(),
        amount = (json['amount'] ?? '0').toString(),
        rate = (json['rate'] ?? '0').toString(),
        cost = (json['cost'] ?? '0').toString(),
        own = json['own'] == true;

  Map<String, dynamic> toLegRequest() => {
        'offer_id': offerId,
        'amount': amount,
      };
}

class ExcludedOffer {
  final String offerId;
  final String amount;
  final String rate;
  final String reason;

  ExcludedOffer.fromJson(Map<String, dynamic> json)
      : offerId = (json['offer_id'] ?? '').toString(),
        amount = (json['amount'] ?? '0').toString(),
        rate = (json['rate'] ?? '0').toString(),
        reason = (json['reason'] ?? '').toString();
}

enum FillMode { receive, spend }

enum RateAnchor {
  market,
  best;

  static RateAnchor fromWire(String? wire) =>
      wire == 'best' ? RateAnchor.best : RateAnchor.market;
}

class BuyPlan {
  final String coinFrom;
  final String coinTo;
  final List<PlanLeg> legs;
  final List<ExcludedOffer> excluded;
  final int numBids;
  final String totalReceive;
  final String fees;
  final String netReceive;
  final String totalSpend;
  final String avgRate;
  final double? pctVsMarket;
  final FillMode mode;

  /// In coinFrom for [FillMode.receive], coinTo for [FillMode.spend].
  final String unfilled;

  /// False when the search hit its node budget: valid, but not proven optimal.
  final bool exhaustive;

  BuyPlan.fromJson(Map<String, dynamic> json)
      : coinFrom = (json['coin_from'] ?? '').toString(),
        coinTo = (json['coin_to'] ?? '').toString(),
        legs = [
          for (final e in (json['legs'] ?? []) as List)
            PlanLeg.fromJson(e as Map<String, dynamic>)
        ],
        excluded = [
          for (final e in (json['excluded'] ?? []) as List)
            ExcludedOffer.fromJson(e as Map<String, dynamic>)
        ],
        numBids = (json['num_bids'] ?? 0) as int,
        totalReceive = (json['total_receive'] ?? '0').toString(),
        fees = (json['fees'] ?? '0').toString(),
        netReceive = (json['net_receive'] ?? '0').toString(),
        totalSpend = (json['total_spend'] ?? '0').toString(),
        avgRate = (json['avg_rate'] ?? '0').toString(),
        pctVsMarket = (json['pct_vs_market'] as num?)?.toDouble(),
        mode = json['mode'] == 'spend' ? FillMode.spend : FillMode.receive,
        unfilled = (json['unfilled'] ?? '0').toString(),
        exhaustive = json['exhaustive'] != false;

  bool get isEmpty => legs.isEmpty;

  bool get isPartial => (double.tryParse(unfilled) ?? 0) > 0;
}

class FailedLeg {
  final String error;

  FailedLeg.fromJson(Map<String, dynamic> json)
      : error = (json['error'] ?? 'Unknown error').toString();
}

class BulkBidResult {
  final int placedCount;
  final List<FailedLeg> failed;

  BulkBidResult.fromJson(Map<String, dynamic> json)
      : placedCount = ((json['placed'] ?? []) as List).length,
        failed = [
          for (final e in (json['failed'] ?? []) as List)
            FailedLeg.fromJson(e as Map<String, dynamic>)
        ];
}
