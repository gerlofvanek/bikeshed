import 'package:flutter/material.dart';
import '../models/bid.dart';
import '../theme.dart';
import '../util/stamp.dart';
import 'expiry_label.dart';
import 'smart_buy_badge.dart';
import 'swap_card.dart';

class BidCard extends StatelessWidget {
  final Bid bid;
  final VoidCallback? onAbandon;
  final VoidCallback? onTap;

  final bool showPlanBadge;

  /// Which list this came from; bids carry no direction field of their own.
  final bool wasSent;

  const BidCard({
    super.key,
    required this.bid,
    this.onAbandon,
    this.onTap,
    this.showPlanBadge = true,
    this.wasSent = false,
  });

  Color _stateColor() {
    if (bid.isCompleted) return AppColors.success;
    if (bid.isFailed) return AppColors.danger;
    if (bid.isAbandoned) return AppColors.warning;
    if (bid.isActive) return AppColors.accent;
    return AppColors.textMuted;
  }

  Widget _createdLabel() {
    if (bid.createdAt <= 0) return const SizedBox.shrink();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.history, size: 13, color: AppColors.textMuted),
        const SizedBox(width: 4),
        Text(
          '${wasSent ? 'Sent' : 'Received'} ${formatEpoch(bid.createdAt)}',
          style: const TextStyle(color: AppColors.textMuted, fontSize: 13),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final stateColor = _stateColor();

    return SwapCard(
      sides: bid.sides(wasSent: wasSent),
      subtitle: wasSent ? 'Sent' : 'Received',
      subtitleColor: AppColors.textMuted,
      timing: bid.canExpire
          ? ExpiryLabel(expireAt: bid.expireAt)
          : _createdLabel(),
      onTap: onTap,
      border: BorderSide(color: stateColor),
      badges: [
        if (showPlanBadge && bid.isSmartBuyLeg) const SmartBuyBadge(),
        StatusBadge(bid.bidState, stateColor),
      ],
      actions: [
        if (bid.isActive && onAbandon != null)
          CardDangerButton('Abandon', onPressed: onAbandon),
      ],
    );
  }
}
