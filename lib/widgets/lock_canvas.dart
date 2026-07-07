import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/app_lock.dart';
import '../theme.dart';
import 'lock_backgrounds.dart';

/// A rotation would move the spot off the landmark it was set against.
mixin PortraitOnly<T extends StatefulWidget> on State<T> {
  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  }

  @override
  void dispose() {
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    super.dispose();
  }
}

/// [pan] drives the painter directly so a drag repaints only the glyphs.
class LockCanvas extends StatefulWidget {
  const LockCanvas({
    super.key,
    required this.layout,
    required this.numbers,
    required this.pan,
    required this.patternSeed,
    this.imagePath,
    this.circledCell,
    this.draggable = true,
    this.onTapCell,
    this.onDragEnd,
  });

  final LockLayout layout;
  final List<int> numbers;

  final ValueNotifier<Offset> pan;

  final int patternSeed;
  final String? imagePath;

  final int? circledCell;

  final bool draggable;
  final ValueChanged<int>? onTapCell;

  final VoidCallback? onDragEnd;

  @override
  State<LockCanvas> createState() => _LockCanvasState();
}

class _LockCanvasState extends State<LockCanvas> {
  static const _style = TextStyle(fontSize: 22, fontWeight: FontWeight.w700);

  /// An outline, not a blurred shadow: shadows on this many glyphs stutter.
  late final List<TextPainter> _outline = _glyphs(
    _style.copyWith(
      foreground: Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5
        ..color = Colors.black,
    ),
  );
  late final List<TextPainter> _fill =
      _glyphs(_style.copyWith(color: Colors.white));

  List<TextPainter> _glyphs(TextStyle style) => List.generate(
        LockGrid.digits,
        (i) => TextPainter(
          text: TextSpan(text: '${i + 1}', style: style),
          textDirection: TextDirection.ltr,
          // A scaled glyph would move the spot.
          textScaler: TextScaler.noScaling,
        )..layout(),
      );

  @override
  void dispose() {
    for (final glyph in [..._outline, ..._fill]) {
      glyph.dispose();
    }
    super.dispose();
  }

  void _drag(Offset delta) {
    final area = widget.layout.area;
    widget.pan.value = Offset(
      LockGrid.frac(widget.pan.value.dx + delta.dx / area.width),
      LockGrid.frac(widget.pan.value.dy + delta.dy / area.height),
    );
  }

  void _tap(Offset position) {
    final onTapCell = widget.onTapCell;
    if (onTapCell == null) return;
    final area = widget.layout.area;
    final point = Offset(position.dx / area.width, position.dy / area.height);
    onTapCell(widget.layout.nearestTo(point, widget.pan.value));
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanUpdate: widget.draggable ? (d) => _drag(d.delta) : null,
      // A tap is not an answer and costs no try.
      onPanEnd: widget.draggable ? (_) => widget.onDragEnd?.call() : null,
      onTapUp: (d) => _tap(d.localPosition),
      child: Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(
            child: Stack(
              fit: StackFit.expand,
              children: [
                _background(),
                const ColoredBox(color: Color(0x59000000)),
              ],
            ),
          ),
          RepaintBoundary(
            child: CustomPaint(
              painter: _NumbersPainter(
                layout: widget.layout,
                numbers: widget.numbers,
                pan: widget.pan,
                circledCell: widget.circledCell,
                outline: _outline,
                fill: _fill,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _background() {
    final path = widget.imagePath;
    if (path == null) return LockPattern(seed: widget.patternSeed);
    return Image.file(
      File(path),
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => LockPattern(seed: widget.patternSeed),
    );
  }
}

class _NumbersPainter extends CustomPainter {
  _NumbersPainter({
    required this.layout,
    required this.numbers,
    required this.pan,
    required this.outline,
    required this.fill,
    this.circledCell,
  }) : super(repaint: pan);

  final LockLayout layout;
  final List<int> numbers;
  final ValueNotifier<Offset> pan;
  final List<TextPainter> outline;
  final List<TextPainter> fill;
  final int? circledCell;

  @override
  void paint(Canvas canvas, Size size) {
    final offset = pan.value;
    const ringRadius = 20.0;
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = AppColors.accent;
    final margin = ringRadius + fill.first.height;

    for (var i = 0; i < numbers.length; i++) {
      final digit = numbers[i];
      final at = layout.positionOf(i);
      final home = Offset(
        LockGrid.frac(at.dx + offset.dx) * size.width,
        LockGrid.frac(at.dy + offset.dy) * size.height,
      );
      for (var ox = -1; ox <= 1; ox++) {
        for (var oy = -1; oy <= 1; oy++) {
          final centre = home + Offset(ox * size.width, oy * size.height);
          if (centre.dx < -margin || centre.dx > size.width + margin) continue;
          if (centre.dy < -margin || centre.dy > size.height + margin) continue;
          if (i == circledCell) {
            canvas.drawCircle(centre, ringRadius, ring);
            canvas.drawCircle(centre, LockGrid.tolerance, ring);
          }
          final glyph = fill[digit - 1];
          final corner = centre - Offset(glyph.width / 2, glyph.height / 2);
          outline[digit - 1].paint(canvas, corner);
          glyph.paint(canvas, corner);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_NumbersPainter old) =>
      old.numbers != numbers ||
      old.circledCell != circledCell ||
      old.pan != pan;
}

/// Translucent: a spot can be set under it.
class LockPanel extends StatelessWidget {
  const LockPanel({super.key, required this.children});

  final List<Widget> children;

  static Widget title(String text) => Text(
        text,
        style: const TextStyle(
            color: AppColors.text, fontSize: 17, fontWeight: FontWeight.w600),
      );

  static Widget button(String label, VoidCallback? onPressed) => SizedBox(
        height: 46,
        child: ElevatedButton(
          onPressed: onPressed,
          child: Text(label,
              style:
                  const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.bottomCenter,
      child: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          color: Color(0xBF111827),
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
      ),
    );
  }
}
