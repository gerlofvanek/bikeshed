import 'dart:math';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/price_history.dart';
import '../providers/app_state.dart';
import '../theme.dart';

class PairChart extends StatefulWidget {
  const PairChart({
    super.key,
    required this.coinFrom,
    required this.coinTo,
    required this.unit,
    required this.frame,
    this.mark,
  });

  final int coinFrom;
  final int coinTo;
  final String unit;
  final Widget Function(Widget chart) frame;
  final double? mark;

  @override
  State<PairChart> createState() => _PairChartState();
}

class _PairChartState extends State<PairChart> {
  static const _periods = {'24h': 1, '7d': 7, '30d': 30};

  /// The node keeps a fetch for an hour.
  static const _maxAge = Duration(hours: 2);

  int _days = 1;
  List<PricePoint>? _points;
  bool _shown = false;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(PairChart old) {
    super.didUpdateWidget(old);
    if (old.coinFrom != widget.coinFrom || old.coinTo != widget.coinTo) {
      _points = null;
      _shown = false;
      _load();
    }
  }

  Future<void> _load() async {
    final request = ++_request;
    final points = await context
        .read<AppState>()
        .loadPairHistory(widget.coinFrom, widget.coinTo, days: _days);
    if (!mounted || request != _request) return;
    final usable = points.length >= 2 &&
        DateTime.now().difference(points.last.$1) <= _maxAge;
    setState(() {
      _points = usable ? points : null;
      _shown |= usable;
    });
  }

  String get _periodLabel =>
      _periods.entries.firstWhere((e) => e.value == _days).key;

  void _pick(int days) {
    if (days == _days) return;
    setState(() => _days = days);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    if (!_shown) return const SizedBox.shrink();
    final points = _points;
    return widget.frame(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text('Market ${widget.unit}',
                  style:
                      const TextStyle(color: AppColors.textMuted, fontSize: 13)),
              const Spacer(),
              for (final MapEntry(key: label, value: days) in _periods.entries)
                _periodButton(label, days),
            ],
          ),
          const SizedBox(height: 6),
          if (points != null)
            _chart(points)
          else
            SizedBox(
              height: 140,
              child: Center(
                child: Text('No $_periodLabel history from the node.',
                    style: _faint),
              ),
            ),
        ],
      ),
    );
  }

  Widget _periodButton(String label, int days) {
    final selected = days == _days;
    return TextButton(
      onPressed: () => _pick(days),
      style: TextButton.styleFrom(
        foregroundColor: selected ? AppColors.accent : AppColors.textFaint,
        minimumSize: const Size(40, 28),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      child: Text(label,
          style: TextStyle(
              fontSize: 12,
              fontWeight: selected ? FontWeight.w700 : FontWeight.normal)),
    );
  }

  Widget _chart(List<PricePoint> points) {
    final rates = points.map((p) => p.$2);
    final low = rates.reduce(min);
    final high = rates.reduce(max);
    final now = points.last.$2;
    final change = (now / points.first.$2 - 1) * 100;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(_rate(now),
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w700)),
            const SizedBox(width: 8),
            Text(_percent(change),
                style: TextStyle(
                    color: change >= 0 ? AppColors.success : AppColors.danger,
                    fontSize: 13,
                    fontWeight: FontWeight.w600)),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 90,
          child: CustomPaint(
            painter: _SparkPainter(points, low, high, widget.mark, AppColors.accent),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Text('Low ${_rate(low)}', style: _faint),
            const Spacer(),
            Text('High ${_rate(high)}', style: _faint),
          ],
        ),
      ],
    );
  }

  static const _faint = TextStyle(color: AppColors.textFaint, fontSize: 12);

  static String _percent(double value) =>
      '${value >= 0 ? '+' : ''}${value.toStringAsFixed(2)}%';

  static String _rate(double value) {
    final decimals = value >= 1 ? 2 : (-log(value) / ln10).ceil() + 3;
    return value.toStringAsFixed(decimals.clamp(2, 12));
  }
}

class _SparkPainter extends CustomPainter {
  _SparkPainter(this.points, this.low, this.high, this.mark, this.color);

  final List<PricePoint> points;
  final double low;
  final double high;
  final double? mark;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final start = points.first.$1.millisecondsSinceEpoch;
    final span = points.last.$1.millisecondsSinceEpoch - start;
    final range = high - low;
    double x(DateTime t) =>
        span == 0 ? 0 : (t.millisecondsSinceEpoch - start) / span * size.width;
    double y(double v) => range == 0
        ? size.height / 2
        : size.height - 2 - (v - low) / range * (size.height - 4);

    final line = Path()..moveTo(x(points.first.$1), y(points.first.$2));
    for (final (time, rate) in points.skip(1)) {
      line.lineTo(x(time), y(rate));
    }
    final area = Path.from(line)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();

    canvas.drawPath(
      area,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            color.withValues(alpha: 0.28),
            color.withValues(alpha: 0),
          ],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      line,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round,
    );

    final mark = this.mark;
    if (mark != null && mark >= low && mark <= high) {
      final markY = y(mark);
      final dash = Paint()
        ..color = AppColors.warning
        ..strokeWidth = 1.5;
      for (var dx = 0.0; dx < size.width; dx += 8) {
        canvas.drawLine(
            Offset(dx, markY), Offset(min(dx + 4, size.width), markY), dash);
      }
    }
  }

  @override
  bool shouldRepaint(_SparkPainter old) =>
      old.points != points || old.mark != mark || old.color != color;
}
