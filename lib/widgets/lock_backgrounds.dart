import 'dart:math';

import 'package:flutter/material.dart';

class LockPattern extends StatelessWidget {
  const LockPattern({super.key, required this.seed});

  static const seeds = [1, 2, 3, 4, 5, 6];

  final int seed;

  @override
  Widget build(BuildContext context) => CustomPaint(
        painter: _ScenePainter(seed),
        isComplex: true,
        willChange: false,
        child: const SizedBox.expand(),
      );
}

typedef _Scene = void Function(Canvas canvas, Size size, Random random);

class _ScenePainter extends CustomPainter {
  _ScenePainter(this.seed);

  static const _scenes = <_Scene>[
    _cityMap,
    _skyline,
    _ridges,
    _circuit,
    _shelves,
    _mosaic,
  ];

  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    // Seeded, so a scene is the same at every size and on every launch.
    _scenes[seed % _scenes.length](canvas, size, Random(seed));
  }

  @override
  bool shouldRepaint(_ScenePainter old) => old.seed != seed;
}

void _fill(Canvas canvas, Size size, Color color) =>
    canvas.drawRect(Offset.zero & size, Paint()..color = color);

void _gradient(Canvas canvas, Size size, List<Color> colors) {
  final rect = Offset.zero & size;
  canvas.drawRect(
    rect,
    Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: colors,
      ).createShader(rect),
  );
}

void _cityMap(Canvas canvas, Size size, Random random) {
  final w = size.width;
  final h = size.height;
  _fill(canvas, size, const Color(0xFF0A0D13));

  final xs = <double>[0];
  while (xs.last < 1) {
    xs.add(xs.last + 0.09 + random.nextDouble() * 0.11);
  }
  final ys = <double>[0];
  while (ys.last < 1) {
    ys.add(ys.last + 0.045 + random.nextDouble() * 0.055);
  }

  for (var i = 0; i + 1 < xs.length; i++) {
    for (var j = 0; j + 1 < ys.length; j++) {
      final block =
          Rect.fromLTRB(xs[i] * w, ys[j] * h, xs[i + 1] * w, ys[j + 1] * h)
              .deflate(w * 0.007);
      if (block.width <= 0 || block.height <= 0) continue;
      final roll = random.nextDouble();
      canvas.drawRect(
        block,
        Paint()
          ..color = roll < 0.1
              ? const Color(0xFF16351F)
              : Color.lerp(const Color(0xFF171D27), const Color(0xFF2A3441),
                  random.nextDouble())!,
      );
      if (roll < 0.35) continue;
      for (var k = 0; k < 1 + random.nextInt(3); k++) {
        final bw = block.width * (0.18 + random.nextDouble() * 0.34);
        final bh = block.height * (0.2 + random.nextDouble() * 0.4);
        canvas.drawRect(
          Rect.fromLTWH(
            block.left + random.nextDouble() * (block.width - bw),
            block.top + random.nextDouble() * (block.height - bh),
            bw,
            bh,
          ),
          Paint()..color = const Color(0xFF3E4A5D),
        );
      }
    }
  }

  var y = (0.25 + random.nextDouble() * 0.5) * h;
  final river = Path()..moveTo(-w * 0.1, y);
  for (var x = 0.0; x < 1.2; x += 0.2) {
    final drift = (random.nextDouble() - 0.5) * 0.16;
    final next = (y / h + drift).clamp(0.1, 0.9) * h;
    river.quadraticBezierTo((x + 0.1) * w, y, (x + 0.2) * w, next);
    y = next;
  }
  canvas.drawPath(
    river,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.055
      ..color = const Color(0xFF13324E),
  );
}

void _skyline(Canvas canvas, Size size, Random random) {
  final w = size.width;
  final h = size.height;
  _gradient(canvas, size, const [
    Color(0xFF080C1E),
    Color(0xFF1B2140),
    Color(0xFF432C48),
  ]);

  for (var i = 0; i < 140; i++) {
    canvas.drawCircle(
      Offset(random.nextDouble() * w, random.nextDouble() * h * 0.55),
      0.4 + random.nextDouble() * 1.4,
      Paint()
        ..color =
            Color.fromRGBO(255, 255, 255, 0.2 + random.nextDouble() * 0.7),
    );
  }
  canvas.drawCircle(
    Offset((0.15 + random.nextDouble() * 0.7) * w,
        (0.06 + random.nextDouble() * 0.18) * h),
    w * 0.055,
    Paint()..color = const Color(0xFFF2E9C9),
  );

  final lit = Paint();
  var x = -w * 0.05;
  while (x < w) {
    final bw = w * (0.09 + random.nextDouble() * 0.13);
    final top = h * (0.33 + random.nextDouble() * 0.34);
    canvas.drawRect(
      Rect.fromLTRB(x, top, x + bw, h),
      Paint()
        ..color = Color.lerp(const Color(0xFF0B1020), const Color(0xFF1E2540),
            random.nextDouble())!,
    );
    final pane = w * 0.026;
    for (var cx = x + pane * 0.6; cx < x + bw - pane; cx += pane * 1.7) {
      for (var cy = top + pane; cy < h - pane; cy += pane * 2.1) {
        if (random.nextDouble() > 0.45) continue;
        lit.color = random.nextDouble() < 0.75
            ? const Color(0xFFF2C879)
            : const Color(0xFF9FD8F2);
        canvas.drawRect(
            Rect.fromLTWH(cx, cy, pane * 0.7, pane * 1.1), lit);
      }
    }
    x += bw + w * 0.006;
  }
}

void _ridges(Canvas canvas, Size size, Random random) {
  final w = size.width;
  final h = size.height;
  _gradient(canvas, size, const [
    Color(0xFF241A38),
    Color(0xFF64395A),
    Color(0xFFAE5F3E),
  ]);

  canvas.drawCircle(
    Offset((0.2 + random.nextDouble() * 0.6) * w, h * 0.52),
    w * 0.085,
    Paint()..color = const Color(0xFFF6C177),
  );

  for (var layer = 0; layer < 5; layer++) {
    final base = 0.44 + layer * 0.085;
    final path = Path()
      ..moveTo(0, h)
      ..lineTo(0, base * h);
    var x = 0.0;
    while (x < 1) {
      final step = 0.06 + random.nextDouble() * 0.1;
      path.lineTo((x + step / 2) * w,
          (base - 0.02 - random.nextDouble() * 0.09) * h);
      path.lineTo((x + step) * w, (base + random.nextDouble() * 0.03) * h);
      x += step;
    }
    path
      ..lineTo(w, h)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..color = Color.lerp(const Color(0xFF412C4A), const Color(0xFF0B0C13),
            layer / 4)!,
    );
  }

  for (var i = 0; i < 90; i++) {
    final tx = random.nextDouble() * w;
    final ty = h * (0.82 + random.nextDouble() * 0.14);
    final size0 = w * (0.012 + random.nextDouble() * 0.018);
    canvas.drawPath(
      Path()
        ..moveTo(tx, ty - size0 * 2.2)
        ..lineTo(tx + size0, ty)
        ..lineTo(tx - size0, ty)
        ..close(),
      Paint()..color = const Color(0xFF070810),
    );
  }
}

void _circuit(Canvas canvas, Size size, Random random) {
  final w = size.width;
  final h = size.height;
  _fill(canvas, size, const Color(0xFF091E16));

  final step = w / 13;
  final down = (h / step).ceil();
  final trace = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = max(1.2, step * 0.11)
    ..strokeJoin = StrokeJoin.round
    ..color = const Color(0xFF3F9C73);

  for (var i = 0; i < 30; i++) {
    var x = random.nextInt(14) * step;
    var y = random.nextInt(down + 1) * step;
    final path = Path()..moveTo(x, y);
    for (var s = 0; s < 4 + random.nextInt(6); s++) {
      final run = step * (1 + random.nextInt(3)) * (random.nextBool() ? 1 : -1);
      if (random.nextBool()) {
        x += run;
      } else {
        y += run;
      }
      path.lineTo(x, y);
    }
    canvas.drawPath(path, trace);
    canvas.drawCircle(
        Offset(x, y), step * 0.17, Paint()..color = const Color(0xFFC08F3E));
  }

  for (var i = 0; i < 6; i++) {
    final cw = step * (1.6 + random.nextDouble() * 2.4);
    final ch = step * (1.1 + random.nextDouble() * 1.6);
    final chip = Rect.fromLTWH(random.nextDouble() * (w - cw),
        random.nextDouble() * (h - ch), cw, ch);
    canvas.drawRRect(
      RRect.fromRectAndRadius(chip, Radius.circular(step * 0.12)),
      Paint()..color = const Color(0xFF10241C),
    );
    final pins = Paint()..color = const Color(0xFFB9B27A);
    for (var px = chip.left + step * 0.2; px < chip.right; px += step * 0.32) {
      canvas.drawRect(
          Rect.fromLTWH(px, chip.top - step * 0.12, step * 0.14, step * 0.12),
          pins);
      canvas.drawRect(
          Rect.fromLTWH(px, chip.bottom, step * 0.14, step * 0.12), pins);
    }
  }

  for (var i = 0; i < 50; i++) {
    final at = Offset(random.nextDouble() * w, random.nextDouble() * h);
    canvas.drawCircle(
        at, step * 0.13, Paint()..color = const Color(0xFFC08F3E));
    canvas.drawCircle(
        at, step * 0.05, Paint()..color = const Color(0xFF091E16));
  }
}

void _shelves(Canvas canvas, Size size, Random random) {
  final w = size.width;
  final h = size.height;
  _fill(canvas, size, const Color(0xFF190F07));

  final shelves = 7 + random.nextInt(3);
  final shelfH = h / shelves;
  for (var s = 0; s < shelves; s++) {
    final board = (s + 1) * shelfH - shelfH * 0.07;
    var x = 0.0;
    while (x < w) {
      final bw = w * (0.024 + random.nextDouble() * 0.05);
      final bh = shelfH * (0.6 + random.nextDouble() * 0.32);
      final book = Rect.fromLTWH(x, board - bh, bw, bh);
      canvas.drawRect(
        book,
        Paint()
          ..color = HSLColor.fromAHSL(
            1,
            random.nextDouble() * 360,
            0.3 + random.nextDouble() * 0.35,
            0.24 + random.nextDouble() * 0.24,
          ).toColor(),
      );
      final band = Paint()..color = const Color(0x59FFFFFF);
      canvas.drawRect(
          Rect.fromLTWH(book.left, book.top + bh * 0.14, bw, bh * 0.05), band);
      if (random.nextBool()) {
        canvas.drawRect(
            Rect.fromLTWH(book.left, book.bottom - bh * 0.24, bw, bh * 0.04),
            band);
      }
      x += bw + w * 0.004;
    }
    canvas.drawRect(
      Rect.fromLTWH(0, board, w, shelfH * 0.07),
      Paint()..color = const Color(0xFF44301C),
    );
  }
}

void _mosaic(Canvas canvas, Size size, Random random) {
  final w = size.width;
  final h = size.height;
  _fill(canvas, size, const Color(0xFF0B0B10));

  const cols = 7;
  const rows = 13;
  final hue = random.nextDouble() * 360;
  final points = List.generate(
    rows + 1,
    (j) => List.generate(cols + 1, (i) {
      final edgeX = i == 0 || i == cols;
      final edgeY = j == 0 || j == rows;
      final dx = edgeX ? 0.0 : (random.nextDouble() - 0.5) * 0.6;
      final dy = edgeY ? 0.0 : (random.nextDouble() - 0.5) * 0.6;
      return Offset((i + dx) / cols * w, (j + dy) / rows * h);
    }),
  );

  final lead = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = max(1.5, w * 0.006)
    ..color = const Color(0xFF07070B);

  for (var j = 0; j < rows; j++) {
    for (var i = 0; i < cols; i++) {
      final pane = Path()
        ..moveTo(points[j][i].dx, points[j][i].dy)
        ..lineTo(points[j][i + 1].dx, points[j][i + 1].dy)
        ..lineTo(points[j + 1][i + 1].dx, points[j + 1][i + 1].dy)
        ..lineTo(points[j + 1][i].dx, points[j + 1][i].dy)
        ..close();
      canvas.drawPath(
        pane,
        Paint()
          ..color = HSLColor.fromAHSL(
            1,
            (hue + random.nextDouble() * 140) % 360,
            0.4 + random.nextDouble() * 0.35,
            0.2 + random.nextDouble() * 0.28,
          ).toColor(),
      );
      canvas.drawPath(pane, lead);
    }
  }
}
