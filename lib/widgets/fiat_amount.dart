import 'package:flutter/material.dart';
import '../models/fiat.dart';
import '../theme.dart';

class FiatUnitToggle extends StatelessWidget {
  const FiatUnitToggle({
    super.key,
    required this.coinTicker,
    required this.fiatTicker,
    required this.inFiat,
    required this.onSelect,
  });

  final String coinTicker;
  final String fiatTicker;
  final bool inFiat;

  final ValueChanged<bool> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(6),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _segment(fiatTicker, inFiat, () => onSelect(true)),
            Container(width: 1, height: 20, color: AppColors.border),
            _segment(coinTicker, !inFiat, () => onSelect(false)),
          ],
        ),
      ),
    );
  }

  Widget _segment(String label, bool active, VoidCallback onTap) {
    return InkWell(
      onTap: active ? null : onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        color: active ? AppColors.accent : Colors.transparent,
        child: Text(
          label,
          style: TextStyle(
            color: active ? AppColors.onAccent : AppColors.textMuted,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class FiatCounterpart extends StatelessWidget {
  const FiatCounterpart({
    super.key,
    required this.text,
    required this.coinLabel,
    required this.conversion,
    required this.inFiat,
  });

  final String text;

  final String coinLabel;

  final FiatConversion conversion;
  final bool inFiat;

  @override
  Widget build(BuildContext context) {
    final counterpart =
        conversion.counterpart(text, inFiat: inFiat, coinLabel: coinLabel);
    if (counterpart == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text(
        counterpart,
        style: const TextStyle(color: AppColors.textMuted, fontSize: 13),
      ),
    );
  }
}
