import 'package:flutter/material.dart';
import '../models/bid.dart';
import '../models/smart_buy.dart';
import '../theme.dart';
import 'bid_card.dart';
import 'coin_icon.dart';
import 'smart_buy_badge.dart';

class PlanGroupCard extends StatelessWidget {
  final List<Bid> legs;

  final void Function(Bid bid)? onAbandonLeg;
  final void Function(Bid bid)? onTapLeg;

  final PlanShortfall? shortfall;
  final VoidCallback? onRetry;

  final bool wasSent;

  const PlanGroupCard({
    super.key,
    required this.legs,
    this.onAbandonLeg,
    this.onTapLeg,
    this.shortfall,
    this.onRetry,
    this.wasSent = true,
  });

  @override
  Widget build(BuildContext context) {
    final first = legs.first;
    final sides = first.sides(wasSent: wasSent);
    final completed = legs.where((b) => b.isCompleted).length;
    final failed = legs.where((b) => b.isFailed || b.isAbandoned).length;
    final active = legs.where((b) => b.isActive).length;

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      color: AppColors.card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Theme(
        // ExpansionTile draws its own dividers over the card edge otherwise.
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 12),
          childrenPadding: const EdgeInsets.only(bottom: 4),
          iconColor: AppColors.textMuted,
          collapsedIconColor: AppColors.textMuted,
          title: Row(
            children: [
              CoinIcon(coinName: sides.sendCoin, size: 28),
              const SizedBox(width: 4),
              const Icon(Icons.arrow_forward,
                  color: AppColors.textMuted, size: 12),
              const SizedBox(width: 4),
              CoinIcon(coinName: sides.receiveCoin, size: 28),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${sides.sendCoin} → ${sides.receiveCoin}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
              ),
              const SmartBuyBadge(),
            ],
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${legs.length} leg${legs.length == 1 ? '' : 's'}'
                  '${first.planTarget != null ? ' · target ${first.planTarget} ${first.coinFrom}' : ''}',
                  style: const TextStyle(color: AppColors.textMuted, fontSize: 13),
                ),
                const SizedBox(height: 2),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final (count, label, color) in [
                      (active, 'in progress', AppColors.accent),
                      (completed, 'completed', AppColors.success),
                      (failed, 'failed', AppColors.danger),
                    ])
                      if (count > 0)
                        Text('$count $label',
                            style: TextStyle(color: color, fontSize: 12)),
                  ],
                ),
                if (shortfall != null && onRetry != null) ...[
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: ElevatedButton.icon(
                      onPressed: onRetry,
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 4),
                        visualDensity: VisualDensity.compact,
                      ),
                      icon: const Icon(Icons.refresh, size: 16),
                      label: Text(
                        'Retry ${shortfall!.amountLabel} ${shortfall!.coinFrom}',
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          children: [
            for (final bid in legs)
              BidCard(
                bid: bid,
                wasSent: wasSent,
                onTap: onTapLeg == null ? null : () => onTapLeg!(bid),
                showPlanBadge: false,
                onAbandon:
                    onAbandonLeg == null ? null : () => onAbandonLeg!(bid),
              ),
          ],
        ),
      ),
    );
  }
}
