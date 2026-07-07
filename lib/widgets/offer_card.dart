import 'package:flutter/material.dart';
import '../models/offer.dart';
import '../theme.dart';
import 'expiry_label.dart';
import 'swap_card.dart';

class OfferCard extends StatelessWidget {
  final Offer offer;
  final VoidCallback? onTap;
  final bool showActions;
  final VoidCallback? onSwap;
  final VoidCallback? onRevoke;

  const OfferCard({
    super.key,
    required this.offer,
    this.onTap,
    this.showActions = false,
    this.onSwap,
    this.onRevoke,
  });

  @override
  Widget build(BuildContext context) {
    final isExpired = offer.isExpired;
    final isInactive = isExpired || offer.isRevoked;

    return SwapCard(
      sides: offer.sides,
      subtitle: offer.isPublic ? 'Public' : 'Private',
      subtitleColor: offer.isPublic ? AppColors.success : AppColors.danger,
      timing: ExpiryLabel(expireAt: offer.expireAt),
      onTap: onTap,
      border: offer.isOwnOffer
          ? BorderSide(color: AppColors.accent, width: 1)
          : BorderSide.none,
      badges: [
        if (offer.isRevoked)
          const StatusBadge('Revoked', AppColors.danger)
        else if (isExpired)
          const StatusBadge('Expired', AppColors.textFaint)
        else
          const StatusBadge('Active', AppColors.success),
      ],
      actions: [
        if (!showActions && !isInactive && !offer.isOwnOffer)
          SizedBox(
            height: 30,
            child: ElevatedButton(
              onPressed: onSwap,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.accent,
                foregroundColor: AppColors.onAccent,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
                ),
                textStyle: const TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w600),
              ),
              child: const Text('Swap'),
            ),
          ),
        if (showActions && offer.isOwnOffer && !isInactive)
          CardDangerButton('Revoke', onPressed: onRevoke),
      ],
    );
  }
}
