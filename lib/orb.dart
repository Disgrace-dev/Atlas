import 'dart:math';

import 'package:material_ui/material_ui.dart';

const mint = Color(0xff83f9e3),
    lav = Color(0xffaba4ff),
    muted = Color(0xffa5b1c6),
    panel = Color(0xff171f2d),
    night = Color(0xff090e18);

class Orb extends StatefulWidget {
  const Orb({super.key});
  @override
  State<Orb> createState() => _OrbState();
}

class _OrbState extends State<Orb> with SingleTickerProviderStateMixin {
  late final anim = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 16),
  )..repeat();
  @override
  void dispose() {
    anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(painter: Field(anim), size: const Size.square(250)),
  );
}

class Field extends CustomPainter {
  final Animation<double> t;
  Field(this.t) : super(repaint: t);
  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(size.shortestSide / 250);
    final phase = t.value * 2 * pi;
    final p = Paint()
      ..shader = const RadialGradient(
        colors: [Color(0xff152039), Color(0xff173849), Color(0x001d445c)],
        stops: [0, .54, 1],
      ).createShader(const Rect.fromLTWH(-125, -125, 250, 250));
    canvas.drawCircle(Offset.zero, 125, p);
    p
      ..style = PaintingStyle.stroke
      ..strokeWidth = .74
      ..blendMode = BlendMode.plus;
    for (int i = 0; i < 56; i++) {
      final k = i / 55, path = Path();
      p.shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          mint.withValues(alpha: .27),
          Color.lerp(const Color(0x404ebcff), const Color(0x605d32fb), k)!,
          lav.withValues(alpha: .34),
        ],
      ).createShader(const Rect.fromLTWH(-90, -90, 180, 180));
      for (int j = 0; j <= 144; j++) {
        final a = j * pi / 72;
        final r =
            74 +
            11 * sin(3 * a + phase + 4 * k) +
            7 * cos(2 * a - phase - 5 * k) +
            4 * sin(5 * a + phase + k * 6) +
            6 * k;
        if (j == 0) {
          path.moveTo(r, 0);
        } else {
          path.lineTo(r * cos(a), r * sin(a));
        }
      }
      canvas.drawPath(path, p);
    }
    p
      ..shader = null
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 4;
    for (int i = -4; i <= 4; i++) {
      final h =
          (1 - i.abs() / 5) * (11 + 10 * (1 + sin(phase * 6 + i * 1.6)) / 2);
      p.color = Color.lerp(mint, lav, (i + 4) / 8)!;
      canvas.drawLine(Offset(i * 7.0, -h), Offset(i * 7.0, h), p);
    }
    p
      ..strokeWidth = 1.6
      ..color = const Color(0x666cbccb);
    for (int j = 0; j < 90; j++) {
      final a = j * pi / 45 + phase;
      canvas.drawLine(
        Offset(cos(a), sin(a)) * 105,
        Offset(cos(a), sin(a)) * (j % 15 == 0 ? 110 : 105.2),
        p,
      );
    }
  }

  @override
  bool shouldRepaint(Field old) => old.t != t;
}
