import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'design.dart';

class CircuitLines extends StatelessWidget {
  const CircuitLines({
    super.key,
    this.emphasis = 1,
    this.halo,
    this.aroundPortrait = false,
  });
  final double emphasis;
  final Color? halo;
  final bool aroundPortrait;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: RepaintBoundary(
      child: CustomPaint(
        painter: _CircuitPainter(
          color: context.colors.secondary,
          emphasis: emphasis,
          dark: context.colors.brightness == Brightness.dark,
          halo: halo,
          aroundPortrait: aroundPortrait,
        ),
      ),
    ),
  );
}

class _CircuitPainter extends CustomPainter {
  const _CircuitPainter({
    required this.color,
    required this.emphasis,
    required this.dark,
    required this.halo,
    required this.aroundPortrait,
  });
  final Color color;
  final double emphasis;
  final bool dark;
  final Color? halo;
  final bool aroundPortrait;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    final ink = color.withValues(alpha: (dark ? .24 : .18) * emphasis);
    final trace = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .85
      ..strokeJoin = StrokeJoin.round
      ..shader = LinearGradient(
        colors: [ink.withValues(alpha: 0), ink, ink.withValues(alpha: 0)],
        stops: const [.02, .68, 1],
      ).createShader(Offset.zero & size);
    final pin = Paint()..color = ink;
    if (halo case final signal?) {
      final radius = math.min(size.height * .39, size.width * .36);
      final center = Offset(size.width / 2, size.height * .43);
      final rim = Paint()
        ..color = signal.withValues(alpha: .55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8;
      canvas.drawOval(
        Rect.fromCenter(
          center: center,
          width: radius * 2,
          height: radius * 2.12,
        ),
        rim,
      );
      rim.color = signal.withValues(alpha: .19);
      canvas.drawOval(
        Rect.fromCenter(
          center: center,
          width: radius * 2.1,
          height: radius * 2.23,
        ),
        rim,
      );
    }
    if (aroundPortrait) {
      final mask = Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(Offset.zero & size)
        ..addOval(
          Rect.fromCenter(
            center: Offset(size.width * .50, size.height * .49),
            width: size.width * .58,
            height: size.height * .72,
          ),
        );
      canvas.clipPath(mask);
    }
    final flow = size.height * .56;
    final unit = math.min(size.height * .042, 17.0);
    for (var row = 0; row < 15; row++) {
      final a = flow + (row - 7) * unit;
      final b = a + (row % 4 - 1.5) * unit;
      final c = b + ((row * 7) % 5 - 2) * unit;
      final x0 = size.width * (.06 + row % 4 * .024);
      final x1 = size.width * (.24 + row % 5 * .032);
      final x2 = size.width * (.55 + row % 3 * .064);
      final end = size.width * (.79 + row % 5 * .031);
      final path = Path()
        ..moveTo(x0, a)
        ..lineTo(x1, a)
        ..lineTo(x1 + (b - a).abs(), b)
        ..lineTo(x2, b)
        ..lineTo(x2 + (c - b).abs(), c)
        ..lineTo(end, c);
      canvas.drawPath(path, trace);
      canvas.drawCircle(Offset(end, c), row % 3 == 0 ? 2.3 : 1.5, pin);
      if (row.isEven) canvas.drawCircle(Offset(x1, a), 1.4, pin);
    }
    pin.color = ink.withValues(alpha: ink.a * .67);
    for (var row = 0; row < 5; row++) {
      for (var column = 0; column < 8; column++) {
        if ((row * column + row + column) % 7 < 3) continue;
        final x = size.width * .12 + column * 8;
        final y = flow - unit * 4 + row * 8;
        canvas.drawRect(Rect.fromLTWH(x, y, 2.1, 2.1), pin);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CircuitPainter old) =>
      old.color != color ||
      old.dark != dark ||
      old.emphasis != emphasis ||
      old.halo != halo ||
      old.aroundPortrait != aroundPortrait;
}
