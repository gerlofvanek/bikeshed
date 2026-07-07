import 'dart:async';

import 'package:flutter/material.dart';
import '../theme.dart';

class ExpiryLabel extends StatefulWidget {
  /// Epoch seconds.
  final int expireAt;

  const ExpiryLabel({super.key, required this.expireAt});

  static String format(Duration d) {
    if (d.inSeconds <= 0) return 'Expired';
    if (d.inDays > 0) return '${d.inDays}d ${d.inHours.remainder(24)}h';
    if (d.inHours > 0) return '${d.inHours}h ${d.inMinutes.remainder(60)}m';
    return '${d.inMinutes}m ${d.inSeconds.remainder(60)}s';
  }

  static Color colorFor(Duration d) {
    if (d.inMinutes <= 5) return AppColors.textMuted;
    if (d.inMinutes <= 30) return AppColors.accent;
    return AppColors.success;
  }

  @override
  State<ExpiryLabel> createState() => _ExpiryLabelState();
}

class _ExpiryLabelState extends State<ExpiryLabel> {
  Timer? _ticker;

  Duration get _timeLeft {
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final left = widget.expireAt - now;
    return Duration(seconds: left < 0 ? 0 : left);
  }

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  @override
  void didUpdateWidget(ExpiryLabel old) {
    super.didUpdateWidget(old);
    if (old.expireAt != widget.expireAt) _schedule();
  }

  void _schedule() {
    _ticker?.cancel();
    _ticker = null;
    if (_timeLeft == Duration.zero) return;
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      setState(() {});
      if (_timeLeft == Duration.zero) _ticker?.cancel();
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final timeLeft = _timeLeft;
    final color = ExpiryLabel.colorFor(timeLeft);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.access_time, size: 13, color: color),
        const SizedBox(width: 4),
        Text(
          timeLeft == Duration.zero
              ? 'Expired'
              : 'Expires in ${ExpiryLabel.format(timeLeft)}',
          style: TextStyle(color: color, fontSize: 13),
        ),
      ],
    );
  }
}
