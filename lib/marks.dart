import 'package:flutter/widgets.dart';

import 'symbols.dart';

class Mark extends StatelessWidget {
  const Mark(
    this.icon, {
    super.key,
    required this.color,
    required this.size,
    this.from,
    this.progress = 1,
  });
  final String icon;
  final String? from;
  final Color color;
  final double size, progress;
  @override
  Widget build(BuildContext context) => Center(
    widthFactor: 1,
    heightFactor: 1,
    child: CustomPaint(
      size: Size.square(size),
      painter: _MarkPainter(icon, from, color, progress),
    ),
  );
}

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.icon, this.from, this.color, this.t);
  final String icon;
  final String? from;
  final Color color;
  final double t;
  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 1.95
      ..color = color;
    canvas.scale(size.width / 24, size.height / 24);
    final direct = transitions['$from>$icon'];
    final frames = direct ?? transitions['$icon>$from'];
    if (frames != null && t > 0 && t < 1) {
      final pos = (direct == null ? 1 - t : t) * (frames.length - 1);
      final a = frames[pos.floor()], b = frames[pos.ceil()];
      for (int j = 0; j < a.length; j++) {
        double n(int i) => a[j][i] + (b[j][i] - a[j][i]) * (pos - pos.floor());
        final path = Path()..moveTo(n(1), n(2));
        for (int i = 3; i < a[j].length; i += 2) {
          path.lineTo(n(i), n(i + 1));
        }
        if (a[j][0] == 1) path.close();
        if (path.getBounds().longestSide > .2) canvas.drawPath(path, pen);
      }
      return;
    }
    for (final data in paths[t <= 0 ? from ?? icon : icon]!) {
      final path = Path()..moveTo(data[1], data[2]);
      for (int i = 3; i < data.length; i += 6) {
        path.cubicTo(
          data[i],
          data[i + 1],
          data[i + 2],
          data[i + 3],
          data[i + 4],
          data[i + 5],
        );
      }
      if (data[0] == 1) path.close();
      canvas.drawPath(path, pen);
    }
  }

  @override
  bool shouldRepaint(_MarkPainter old) =>
      old.icon != icon || old.from != from || old.t != t || old.color != color;
}

class MotionIcon extends StatefulWidget {
  const MotionIcon(
    this.icon, {
    super.key,
    required this.color,
    required this.size,
  });
  final String icon;
  final Color color;
  final double size;
  @override
  State<MotionIcon> createState() => _MotionState();
}

class _MotionState extends State<MotionIcon>
    with SingleTickerProviderStateMixin {
  late final controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 330),
    value: 1,
  );
  String? from;
  @override
  void didUpdateWidget(MotionIcon old) {
    super.didUpdateWidget(old);
    if (old.icon != widget.icon) {
      final start = from == widget.icon ? 1 - controller.value : 0.0;
      from = old.icon;
      controller.forward(from: start);
    }
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: controller,
    builder: (c, _) {
      final t = MediaQuery.disableAnimationsOf(c) ? 1.0 : controller.value;
      return Transform.scale(
        scale: 1 + .105 * 4 * t * (1 - t),
        child: Mark(
          widget.icon,
          from: from,
          progress: Curves.easeInOut.transform(t),
          color: widget.color,
          size: widget.size,
        ),
      );
    },
  );
}
