import 'dart:math';

import 'package:flutter/material.dart';

import 'theme.dart';

/// The TeamUp mark: one unbroken kolam line joining six dots (people).
/// [progress] 0-1 draws the line bit by bit.
class KolamPainter extends CustomPainter {
  KolamPainter(this.progress);

  final double progress;

  static const columns = 3, rows = 2;

  /// Follows the line around the dots. Dots sit one unit apart.
  static Path line(double unit) {
    final points = <(Offset, Offset)>[]; // position and direction
    var x = 0.0, y = -0.5, dx = 1.0, dy = 1.0;
    for (var i = 0; i < 4 * columns * rows; i++) {
      if (x == -0.5) dx = 1;
      if (x == columns - 0.5) dx = -1;
      if (y == -0.5) dy = 1;
      if (y == rows - 0.5) dy = -1;
      final onSide = x == -0.5 || x == columns - 0.5;
      final onTop = y == -0.5 || y == rows - 0.5;
      final direction = onSide
          ? Offset(0, dy)
          : onTop
          ? Offset(dx, 0)
          : Offset(dx, dy) * sqrt1_2;
      points.add((Offset(x, y) * unit, direction * unit * 0.28));
      x += dx / 2;
      y += dy / 2;
    }
    final path = Path()..moveTo(points.first.$1.dx, points.first.$1.dy);
    for (var i = 0; i < points.length; i++) {
      final (from, fromTurn) = points[i];
      final (to, toTurn) = points[(i + 1) % points.length];
      final a = from + fromTurn, b = to - toTurn;
      path.cubicTo(a.dx, a.dy, b.dx, b.dy, to.dx, to.dy);
    }
    return path..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.shortestSide * 0.165; // same proportions as the app icon
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(-pi / 4);
    canvas.translate(-unit, -unit / 2);
    final stroke = Paint()
      ..color = rice
      ..style = PaintingStyle.stroke
      ..strokeWidth = unit * 0.1
      ..strokeCap = StrokeCap.round;
    for (final metric in line(unit).computeMetrics()) {
      canvas.drawPath(metric.extractPath(0, metric.length * progress), stroke);
    }
    for (var i = 0; i < columns; i++) {
      for (var j = 0; j < rows; j++) {
        // The gold dot is the person you are looking for.
        final special = i == 2 && j == 0;
        canvas.drawCircle(
          Offset(i * unit, j * unit),
          unit * (special ? 0.1625 : 0.13),
          Paint()..color = special ? gold : rice,
        );
      }
    }
  }

  @override
  bool shouldRepaint(KolamPainter old) => old.progress != progress;
}

/// Shows the mark drawing itself, then fades to [child], which is already loading underneath.
class Splash extends StatefulWidget {
  const Splash({super.key, required this.child});

  final Widget child;

  @override
  State<Splash> createState() => _SplashState();
}

class _SplashState extends State<Splash> with SingleTickerProviderStateMixin {
  late final animation = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200));
  late final draw = CurvedAnimation(
    parent: animation,
    curve: const Interval(0, .72, curve: Curves.easeInOut),
  );
  late final text = CurvedAnimation(parent: animation, curve: const Interval(.45, .72));
  late final fade = ReverseAnimation(CurvedAnimation(parent: animation, curve: const Interval(.86, 1)));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (animation.isAnimating || animation.isCompleted) return;
    // Respect the phone's "remove animations" setting.
    if (MediaQuery.disableAnimationsOf(context)) {
      animation.value = 1;
    } else {
      animation.forward();
    }
  }

  @override
  void dispose() {
    animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: animation,
    child: widget.child,
    builder: (context, child) => Stack(
      children: [
        child!,
        if (!animation.isCompleted)
          Positioned.fill(
            child: FadeTransition(
              opacity: fade,
              child: Material(
                color: night,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CustomPaint(size: const Size.square(288), painter: KolamPainter(draw.value)),
                    Align(
                      alignment: const Alignment(0, .62),
                      child: FadeTransition(
                        opacity: text,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('TeamUp', style: heading(44, rice)),
                            const Text(
                              'Find your people. Build together.',
                              style: TextStyle(color: rice, fontSize: 16),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    ),
  );
}
