import 'package:flutter/material.dart';
import '../models/swap_sides.dart';
import '../theme.dart';
import 'amount_tile.dart';
import 'coin_icon.dart';

class StatusBadge extends StatelessWidget {
  final String text;
  final Color color;

  const StatusBadge(this.text, this.color, {super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color),
      ),
      child: Text(
        text,
        overflow: TextOverflow.ellipsis,
        style:
            TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600),
      ),
    );
  }
}

class CardDangerButton extends StatelessWidget {
  const CardDangerButton(this.label, {super.key, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 30,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.danger,
          side: const BorderSide(color: AppColors.danger),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
          textStyle: const TextStyle(fontSize: 13),
        ),
        child: Text(label),
      ),
    );
  }
}

class SwapCard extends StatelessWidget {
  final SwapSides sides;

  final String subtitle;
  final Color subtitleColor;

  final List<Widget> badges;

  final Widget timing;

  final List<Widget> actions;

  final VoidCallback? onTap;
  final BorderSide border;

  const SwapCard({
    super.key,
    required this.sides,
    required this.subtitle,
    required this.subtitleColor,
    required this.timing,
    this.badges = const [],
    this.actions = const [],
    this.onTap,
    this.border = BorderSide.none,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      color: AppColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: border,
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CoinIcon(coinName: sides.sendCoin, size: 36),
                  const SizedBox(width: 6),
                  const Icon(Icons.arrow_forward,
                      color: AppColors.textMuted, size: 16),
                  const SizedBox(width: 6),
                  CoinIcon(coinName: sides.receiveCoin, size: 36),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${sides.sendCoin} → ${sides.receiveCoin}',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.text,
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Text(
                              subtitle,
                              style: TextStyle(
                                  color: subtitleColor, fontSize: 12),
                            ),
                            if (badges.isNotEmpty) ...[
                              const SizedBox(width: 8),
                              Expanded(
                                child: Wrap(
                                  alignment: WrapAlignment.end,
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: badges,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                spacing: 8,
                children: [
                  for (final (label, value, unit) in [
                    ('Send', sides.sendAmount, sides.sendCoin),
                    ('Receive', sides.receiveAmount, sides.receiveCoin),
                    ('Rate', sides.rate, sides.rateUnit),
                  ])
                    Expanded(
                        child: AmountTile(label: label, value: value, unit: unit)),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  timing,
                  const Spacer(),
                  ...actions,
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
