import 'package:flutter/material.dart';
import '../models/bid_filter.dart';
import '../theme.dart';

Future<void> showBidFilterSheet(
  BuildContext context,
  ValueNotifier<BidFilter> filter,
) {
  return showModalBottomSheet<void>(
    context: context,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (_) => SafeArea(
      child: ValueListenableBuilder<BidFilter>(
        valueListenable: filter,
        builder: (context, value, _) => _BidFilterSheet(
          filter: value,
          onChanged: (next) => filter.value = next,
        ),
      ),
    ),
  );
}

class _BidFilterSheet extends StatelessWidget {
  final BidFilter filter;
  final ValueChanged<BidFilter> onChanged;

  const _BidFilterSheet({required this.filter, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                'Filter swaps',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold),
              ),
              const Spacer(),
              TextButton(
                onPressed:
                    filter.isEmpty ? null : () => onChanged(const BidFilter()),
                child: const Text('Clear all'),
              ),
            ],
          ),
          _group('State', [
            for (final status in BidStatus.values)
              _chip(
                label: status.label,
                selected: filter.statuses.contains(status),
                onSelected: (_) => onChanged(filter.toggleStatus(status)),
              ),
          ]),
          _group('Type', [
            for (final kind in BidKind.values)
              _chip(
                label: kind.label,
                selected: filter.kinds.contains(kind),
                onSelected: (_) => onChanged(filter.toggleKind(kind)),
              ),
          ]),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Done'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _group(String title, List<Widget> chips) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 8),
            child: Text(title,
                style:
                    const TextStyle(color: AppColors.textMuted, fontSize: 13)),
          ),
          Wrap(spacing: 8, runSpacing: 8, children: chips),
        ],
      );

  Widget _chip({
    required String label,
    required bool selected,
    required ValueChanged<bool> onSelected,
  }) {
    return FilterChip(
      label: Text(label),
      selected: selected,
      onSelected: onSelected,
      backgroundColor: AppColors.card,
      selectedColor: AppColors.accent,
      checkmarkColor: AppColors.onAccent,
      side: BorderSide(color: selected ? AppColors.accent : AppColors.border),
      labelStyle: TextStyle(
        color: selected ? AppColors.onAccent : AppColors.textMuted,
        fontSize: 13,
      ),
    );
  }
}
