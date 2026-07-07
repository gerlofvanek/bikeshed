import 'package:flutter/material.dart';
import '../theme.dart';

/// Scrolls, so the RefreshIndicator above it has something to drag.
class EmptyState extends StatelessWidget {
  final IconData icon;
  final String message;
  final String? hint;

  const EmptyState({
    super.key,
    required this.icon,
    required this.message,
    this.hint,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (_, constraints) => ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          SizedBox(
            height: constraints.maxHeight,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: AppColors.textFaint, size: 48),
                const SizedBox(height: 12),
                Text(message,
                    style: const TextStyle(color: AppColors.textMuted)),
                if (hint != null) ...[
                  const SizedBox(height: 4),
                  Text(hint!,
                      style: const TextStyle(
                          color: AppColors.textFaint, fontSize: 14)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
