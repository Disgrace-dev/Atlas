import 'dart:ui' as ui;
import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

class Lens extends StatelessWidget {
  const Lens({
    super.key,
    required this.radius,
    required this.child,
    this.enabled = true,
  });
  final double radius;
  final Widget child;
  final bool enabled;
  static ui.FragmentProgram? _program;
  static Future<void> prepare() async {
    if (!ui.ImageFilter.isShaderFilterSupported) return;
    try {
      _program = await ui.FragmentProgram.fromAsset('shaders/lens.frag');
    } catch (error) {
      debugPrint('Lens unavailable: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!enabled) return child;
    final body = DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0x1dffffff),
            Color(0x00ffffff),
            Color(0x00ffffff),
            Color(0x12ffffff),
          ],
          stops: [0, .16, .78, 1],
        ),
        border: Border.all(width: .65, color: const Color(0x64ffffff)),
      ),
      child: child,
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: _program == null
          ? body
          : _Filtered(
              _program!,
              radius,
              View.of(context).devicePixelRatio,
              body,
            ),
    );
  }
}

class _Filtered extends SingleChildRenderObjectWidget {
  const _Filtered(this.program, this.radius, this.ratio, Widget body)
    : super(child: body);
  final ui.FragmentProgram program;
  final double radius, ratio;
  @override
  _LensRender createRenderObject(BuildContext context) =>
      _LensRender(program.fragmentShader(), radius, ratio);
  @override
  void updateRenderObject(BuildContext context, _LensRender renderObject) {
    if (radius != renderObject.radius || ratio != renderObject.ratio) {
      renderObject.radius = radius;
      renderObject.ratio = ratio;
      renderObject.markNeedsPaint();
    }
  }
}

class _LensRender extends RenderBackdropFilter {
  _LensRender(this.shader, this.radius, this.ratio)
    : super(filter: ui.ImageFilter.shader(shader));
  final ui.FragmentShader shader;
  double radius, ratio;
  @override
  void paint(PaintingContext context, Offset offset) {
    final rect = MatrixUtils.transformRect(
      getTransformTo(null),
      Offset.zero & size,
    );
    if (rect.isEmpty || !rect.isFinite) return;
    final scale = ratio * rect.width / math.max(size.width, .001);
    shader
      ..setFloat(2, rect.left * ratio)
      ..setFloat(3, rect.top * ratio)
      ..setFloat(4, rect.width * ratio)
      ..setFloat(5, rect.height * ratio)
      ..setFloat(6, radius * scale)
      ..setFloat(7, scale);
    super.paint(context, offset);
  }

  @override
  void dispose() {
    super.dispose();
    shader.dispose();
  }
}

// Low contrast contours let the rim remain visible against the home screen.
class Tides extends CustomPainter {
  const Tides(this.night);
  final bool night;
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final pen = Paint()..style = PaintingStyle.stroke;
    for (int i = 0; i < 18; i++) {
      final k = i / 17;
      final path = Path()
        ..moveTo(-.1 * w, h * (.58 + .18 * k))
        ..cubicTo(
          .26 * w,
          h * (.83 + .09 * k),
          .7 * w,
          h * (.67 - .18 * k),
          1.1 * w,
          h * (.72 - .11 * k),
        );
      pen
        ..strokeWidth = i == 0 ? 1.4 : .75
        ..color = (night ? const Color(0xff84cdff) : const Color(0xff5198ef))
            .withValues(alpha: (1 - k) * .12);
      canvas.drawPath(path, pen);
    }
  }

  @override
  bool shouldRepaint(Tides old) => old.night != night;
}
