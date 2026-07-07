import 'package:flutter/material.dart';
import '../theme.dart';

class ChunkedAddress extends StatelessWidget {
  const ChunkedAddress(this.address, {super.key, this.fontSize = 13});

  final String address;
  final double fontSize;

  static const _chunk = 4;

  @override
  Widget build(BuildContext context) {
    final colon = address.lastIndexOf(':');
    final prefix = colon < 0 ? '' : address.substring(0, colon + 1);
    final body = address.substring(colon + 1);

    final spans = <TextSpan>[
      if (prefix.isNotEmpty) ...[
        TextSpan(text: prefix, style: const TextStyle(color: AppColors.textFaint)),
        const TextSpan(text: ' '),
      ],
    ];
    for (var i = 0; i < body.length; i += _chunk) {
      final end = i + _chunk < body.length ? i + _chunk : body.length;
      spans.add(TextSpan(
        text: body.substring(i, end),
        style: TextStyle(
          color: (i ~/ _chunk).isEven ? AppColors.text : AppColors.textFaint,
        ),
      ));
      if (end < body.length) spans.add(const TextSpan(text: ' '));
    }

    return Text.rich(
      TextSpan(children: spans),
      style: TextStyle(
        fontSize: fontSize,
        fontFamily: 'monospace',
        height: 1.5,
      ),
    );
  }
}
