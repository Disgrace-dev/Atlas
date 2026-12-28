import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:iconsax_plus/iconsax_plus.dart';

typedef I = IconsaxPlusLinear;
const blue = Color(0xff0669ec),
    ink = Color(0xff15243b),
    muted = Color(0xff596b82),
    paper = Color(0xfff3f6fb);
const ease = Cubic(.23, 1, .32, 1);
BoxDecoration glass([double radius = 26]) => BoxDecoration(
  color: const Color(0xeaffffff),
  borderRadius: BorderRadius.circular(radius),
  border: Border.all(color: Colors.white, width: 1.2),
  boxShadow: const [
    BoxShadow(color: Color(0x0d27548c), blurRadius: 18, offset: Offset(0, 6)),
    BoxShadow(color: Color(0x08233d5c), blurRadius: 3, offset: Offset(0, 1)),
  ],
);

class Press extends StatefulWidget {
  const Press(this.action, this.child, {this.tip, super.key});
  final VoidCallback? action;
  final Widget child;
  final String? tip;
  @override
  State<Press> createState() => _PressState();
}

class _PressState extends State<Press> {
  bool down = false;
  void change(bool b) {
    if (down != b) setState(() => down = b);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.action != null;
    final w = Semantics(
      button: true,
      enabled: enabled,
      child: Listener(
        onPointerDown: (_) => change(enabled),
        onPointerUp: (_) => change(false),
        onPointerCancel: (_) => change(false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapCancel: () => change(false),
          onTap: enabled
              ? () {
                  HapticFeedback.selectionClick();
                  widget.action!();
                }
              : null,
          child: AnimatedScale(
            scale: down && !MediaQuery.disableAnimationsOf(context) ? 0.97 : 1,
            duration: const Duration(milliseconds: 160),
            curve: ease,
            child: Opacity(
              opacity: enabled ? (down ? 0.65 : 1) : .45,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 46, minWidth: 46),
                child: widget.child,
              ),
            ),
          ),
        ),
      ),
    );
    return widget.tip == null ? w : Tooltip(message: widget.tip!, child: w);
  }
}

Widget iconTap(
  String label,
  IconData icon,
  VoidCallback? action, {
  Color color = ink,
  bool circle = false,
}) => Press(
  action,
  Container(
    alignment: Alignment.center,
    width: 46,
    height: 46,
    decoration: circle ? glass() : null,
    child: Icon(icon, color: color, size: 22),
  ),
  tip: label,
);

class Orb extends StatefulWidget {
  const Orb({super.key});
  @override
  State<Orb> createState() => _OrbState();
}

class _OrbState extends State<Orb> with SingleTickerProviderStateMixin {
  late final anim = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 12),
  );
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      anim.stop();
    } else if (!anim.isAnimating) {
      anim.repeat();
    }
  }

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
    const rect = Rect.fromLTWH(-94, -94, 188, 188);
    final p = Paint();
    canvas.drawOval(
      const Rect.fromLTWH(-63, 97, 126, 9),
      Paint()
        ..color = const Color(0x442d86ff)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
    );
    canvas.save();
    canvas.clipPath(Path()..addOval(rect), doAntiAlias: true);
    p.shader = const RadialGradient(
      center: Alignment(-.3, -.56),
      radius: .86,
      colors: [
        Colors.white,
        Color(0xffb7eaff),
        Color(0xff309bff),
        Color(0xff0352df),
        Color(0xff9adfff),
      ],
      stops: [0, .35, .64, .85, 1],
    ).createShader(rect);
    canvas.drawRect(rect, p);
    for (int layer = 0; layer < 3; layer++) {
      canvas.save();
      canvas.rotate([-.56, .42, -.19][layer] + .18 * sin(phase + layer));
      final ribbon = Path();
      final stroke = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .74
        ..color = const Color(0x70ffffff);
      for (int i = 0; i < 32; i++) {
        final k = i / 31;
        final y = layer * 18 - 33 + 9 * sin(phase + layer) + k * 40;
        final path = Path()
          ..moveTo(-110, y - 20)
          ..cubicTo(
            -14,
            y - 104 + 85 * k + 20 * cos(phase),
            -25,
            y + 122 - 95 * k,
            110,
            y - 25,
          );
        if (i == 0) {
          ribbon.addPath(path, Offset.zero);
          ribbon.lineTo(110, 120);
          ribbon.lineTo(-110, 120);
          ribbon.close();
          p.shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              const Color(0x15ffffff),
              [
                const Color(0xc2096bff),
                const Color(0xa6b8fcff),
                const Color(0xbd0054ea),
              ][layer],
              const Color(0x44ffffff),
            ],
          ).createShader(rect);
          canvas.drawPath(ribbon, p);
        }
        stroke.color = Colors.white.withValues(
          alpha: i == 0 ? 0.85 : .34 * (1 - k),
        );
        canvas.drawPath(path, stroke);
      }
      canvas.restore();
    }
    p.shader = const RadialGradient(
      colors: [
        Color(0x00ffffff),
        Color(0x00ffffff),
        Color(0x99ffffff),
        Colors.white,
      ],
      stops: [0, .83, .98, 1],
    ).createShader(rect);
    canvas.drawRect(rect, p);
    canvas.restore();
  }

  @override
  bool shouldRepaint(Field old) => old.t != t;
}
