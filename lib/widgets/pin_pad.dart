import 'package:flutter/material.dart';
import '../theme.dart';

/// Announces the count, never the digits.
class PinDots extends StatelessWidget {
  const PinDots({super.key, required this.filled, required this.of});

  final int filled;
  final int of;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: filled == 0
          ? 'No digits entered, $of needed'
          : '$filled of $of digits entered',
      liveRegion: true,
      excludeSemantics: true,
      child: SizedBox(
        height: 28,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < of; i++)
              Container(
                width: 14,
                height: 14,
                margin: const EdgeInsets.symmetric(horizontal: 6),
                decoration: BoxDecoration(
                  color: i < filled ? AppColors.accent : Colors.transparent,
                  shape: BoxShape.circle,
                  border: Border.all(
                      color: i < filled ? AppColors.accent : AppColors.border,
                      width: 1.5),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class PinPad extends StatelessWidget {
  const PinPad({
    super.key,
    required this.onDigit,
    required this.onBackspace,
    required this.onSubmit,
    required this.submitLabel,
    this.enabled = true,
    this.canBackspace = true,
  });

  final ValueChanged<String> onDigit;
  final VoidCallback onBackspace;

  final VoidCallback? onSubmit;
  final String submitLabel;

  final bool enabled;
  final bool canBackspace;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final row in const [
          ['1', '2', '3'],
          ['4', '5', '6'],
          ['7', '8', '9'],
        ])
          _row([for (final digit in row) _digit(digit)]),
        _row([
          _action(
            icon: Icons.backspace_outlined,
            label: 'Delete the last digit',
            onPressed: enabled && canBackspace ? onBackspace : null,
          ),
          _digit('0'),
          _action(
            icon: Icons.check,
            label: submitLabel,
            onPressed: enabled ? onSubmit : null,
            filled: true,
          ),
        ]),
      ],
    );
  }

  Widget _row(List<Widget> children) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (final child in children)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: child,
              ),
          ],
        ),
      );

  Widget _digit(String digit) {
    return _key(
      label: digit,
      onPressed: enabled ? () => onDigit(digit) : null,
      child: Text(
        digit,
        style: const TextStyle(
            color: AppColors.text, fontSize: 28, fontWeight: FontWeight.w500),
      ),
    );
  }

  Widget _action({
    required IconData icon,
    required String label,
    required VoidCallback? onPressed,
    bool filled = false,
  }) {
    return _key(
      label: label,
      onPressed: onPressed,
      filled: filled,
      child: Icon(icon,
          size: 26,
          color: filled
              ? (onPressed == null ? AppColors.textFaint : AppColors.onAccent)
              : AppColors.textMuted),
    );
  }

  Widget _key({
    required String label,
    required VoidCallback? onPressed,
    required Widget child,
    bool filled = false,
  }) {
    final background = filled
        ? (onPressed == null ? AppColors.surface : AppColors.accent)
        : AppColors.surface;
    return Semantics(
      button: true,
      enabled: onPressed != null,
      label: label,
      excludeSemantics: true,
      child: SizedBox(
        width: 78,
        height: 78,
        child: Material(
          color: background,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            child: Center(child: child),
          ),
        ),
      ),
    );
  }
}

class PinPanel extends StatelessWidget {
  const PinPanel({
    super.key,
    required this.title,
    required this.message,
    required this.dots,
    required this.pad,
    this.footer,
  });

  final String title;
  final Widget message;
  final PinDots dots;
  final PinPad pad;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                header: true,
                child: Text(title,
                    style: const TextStyle(
                        color: AppColors.text,
                        fontSize: 20,
                        fontWeight: FontWeight.w600)),
              ),
              const SizedBox(height: 6),
              message,
              const SizedBox(height: 20),
              dots,
              const SizedBox(height: 20),
              pad,
              ?footer,
            ],
          ),
        ),
      ),
    );
  }
}
