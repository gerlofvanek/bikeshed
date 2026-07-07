import 'package:flutter/material.dart';
import '../theme.dart';

class ConfirmRow extends StatelessWidget {
  const ConfirmRow(this.label, this.value,
      {super.key, this.singleLine = false, this.color});

  final String label;
  final String value;
  final Color? color;

  final bool singleLine;

  Widget _text() => Text(
        value,
        textAlign: TextAlign.right,
        softWrap: !singleLine,
        style: TextStyle(
            color: color ?? Colors.white,
            fontSize: 14,
            fontWeight: FontWeight.w600),
      );

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: const TextStyle(color: AppColors.textMuted, fontSize: 14)),
          const SizedBox(width: 12),
          Flexible(
            child: singleLine
                ? FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: _text(),
                  )
                : _text(),
          ),
        ],
      ),
    );
  }
}
