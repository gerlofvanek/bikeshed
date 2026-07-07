import 'package:flutter/material.dart';
import '../theme.dart';

class LabelValueRow extends StatelessWidget {
  final String label;
  final String value;
  final double labelWidth;
  final double spacing;
  final bool selectable;
  final VoidCallback? onTap;

  const LabelValueRow(
    this.label,
    this.value, {
    super.key,
    required this.labelWidth,
    this.spacing = 4,
    this.selectable = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
        color: onTap == null ? AppColors.text : AppColors.accent, fontSize: 13);
    return Padding(
      padding: EdgeInsets.symmetric(vertical: spacing),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: MediaQuery.textScalerOf(context).scale(labelWidth),
            child: Text(label,
                style: const TextStyle(color: AppColors.textFaint, fontSize: 13)),
          ),
          Expanded(
            child: selectable
                ? SelectableText(value, onTap: onTap, style: style)
                : Text(value, style: style),
          ),
        ],
      ),
    );
  }
}
