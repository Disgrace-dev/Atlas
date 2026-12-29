import 'live.dart';

import 'package:flutter/services.dart';

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'orb.dart';

const introFlag = 'atlas.intro.completed';

class AtlasIntro extends StatefulWidget {
  const AtlasIntro({
    super.key,
    required this.onFinish,
    this.onStart,
    this.onSpark,
    this.look = const OrbLook(),
  });
  final VoidCallback? onStart, onSpark;
  final OrbLook look;
  final Future<void> Function() onFinish;
  @override
  State<AtlasIntro> createState() => _AtlasIntroState();
}

class _AtlasIntroState extends State<AtlasIntro> with TickerProviderStateMixin {
  late final entrance = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2250),
  );
  late final orbit = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 18),
  );
  late final departure = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 540),
  );
  bool? reduced;
  bool leaving = false;
  bool spark = false;
  void tick() {
    if (!spark && !leaving && reduced == false && entrance.value >= .55) {
      spark = true;
      widget.onSpark?.call();
    }
    if (entrance.value > .32 && !fired && reduced == false) {
      fired = true;
      HapticFeedback.lightImpact();
    }
  }

  bool fired = false;
  @override
  void initState() {
    super.initState();
    entrance.addListener(tick);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MediaQuery.disableAnimationsOf(context);
    if (reduced == reduce) return;
    reduced = reduce;
    if (reduce) {
      entrance.value = 1;
      orbit.stop();
    } else {
      entrance.forward();
      orbit.repeat();
    }
  }

  @override
  void dispose() {
    entrance.dispose();
    orbit.dispose();
    departure.dispose();
    super.dispose();
  }

  Future<void> finish() async {
    if (leaving) return;
    leaving = true;
    widget.onStart?.call();

    if (reduced != true) {
      try {
        await departure.forward().orCancel;
      } on TickerCanceled {
        return;
      }
    }
    if (mounted) await widget.onFinish();
  }

  Widget reveal(double start, Widget child) {
    final t = Interval(start, start + .29).transform(entrance.value);
    final slide = Curves.easeOutBack.transform(t);
    return IgnorePointer(
      ignoring: t < .12,
      child: Opacity(
        opacity:
            Curves.easeOut.transform(t) *
            (1 -
                const Interval(
                  0,
                  .45,
                  curve: Curves.easeInOut,
                ).transform(departure.value)),
        child: Transform.translate(
          offset: Offset(0, 24 * (1 - slide)),
          child: Transform.scale(scale: .96 + slide * .04, child: child),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final night = dark.value;
    final background = night
        ? const Color(0xff081321)
        : const Color(0xfff4f8ff);
    return AnimatedBuilder(
      animation: Listenable.merge([entrance, departure]),
      builder: (context, _) {
        final out = Curves.easeOutCubic.transform(departure.value);
        return Opacity(
          opacity:
              1 -
              const Interval(
                .45,
                1,
                curve: Curves.easeInOut,
              ).transform(departure.value),
          child: ColoredBox(
            color: background,
            child: SafeArea(
              child: LayoutBuilder(
                builder: (context, box) {
                  final minHeight = math.max(0.0, box.maxHeight - 24);
                  final art = math.min(
                    490.0,
                    math.min(
                      box.maxWidth * 1.18,
                      math.max(190.0, box.maxHeight * .54),
                    ),
                  );
                  final size = math.min(art, box.maxWidth * 1.12);
                  final t = entrance.value;
                  final bloom = Curves.easeOutBack.transform(
                    const Interval(.07, .56).transform(t),
                  );
                  return SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: minHeight),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          SizedBox(
                            height: art,
                            width: box.maxWidth,
                            child: Transform.translate(
                              offset: Offset(0, -out * 26),
                              child: Tilt(
                                GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  excludeFromSemantics: true,
                                  onTap: reduced! || leaving
                                      ? null
                                      : () {
                                          if (entrance.isCompleted) {
                                            fired = false;
                                            entrance.forward(from: 0);
                                          }
                                        },
                                  child: Stack(
                                    alignment: Alignment.center,
                                    clipBehavior: Clip.none,
                                    children: [
                                      Positioned.fill(
                                        child: RepaintBoundary(
                                          child: CustomPaint(
                                            painter: _Sky(
                                              orbit,
                                              t,
                                              size,
                                              night,
                                              false,
                                            ),
                                          ),
                                        ),
                                      ),
                                      Transform.scale(
                                        scale:
                                            (.015 + .985 * bloom) *
                                            (1 - out * .15),
                                        child: SizedBox.square(
                                          dimension: size * .72,
                                          child: Orb(look: widget.look),
                                        ),
                                      ),
                                      Positioned.fill(
                                        child: IgnorePointer(
                                          child: RepaintBoundary(
                                            child: CustomPaint(
                                              painter: _Sky(
                                                orbit,
                                                t,
                                                size,
                                                night,
                                                true,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Transform.translate(
                            offset: Offset(0, out * 22),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                              ),
                              child: Column(
                                children: [
                                  reveal(
                                    .32,
                                    Text.rich(
                                      TextSpan(
                                        children: [
                                          const TextSpan(text: 'Привет, я '),
                                          TextSpan(
                                            text: 'Атлас',
                                            style: TextStyle(color: blue),
                                          ),
                                        ],
                                      ),
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: box.maxWidth < 355 ? 32 : 37,
                                        letterSpacing: -.95,
                                        height: 1.16,
                                        color: ink,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 15),
                                  reveal(
                                    .45,
                                    ConstrainedBox(
                                      constraints: const BoxConstraints(
                                        maxWidth: 315,
                                      ),
                                      child: Text(
                                        'Помогу с делами, запомню важное и\u00a0отвечу на вопросы.',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          color: muted,
                                          fontSize: 17,
                                          height: 1.38,
                                          letterSpacing: -.35,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 20),
                          reveal(
                            .62,
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 27,
                              ),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 370,
                                ),
                                child: Press(
                                  finish,
                                  Container(
                                    constraints: const BoxConstraints(
                                      minHeight: 58,
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 14,
                                      horizontal: 18,
                                    ),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(48),
                                      gradient: LinearGradient(
                                        colors: [
                                          Color.lerp(cobalt, accentGlow, .22)!,
                                          cobalt,
                                        ],
                                      ),
                                      border: Border.all(
                                        color: accentGlow.withValues(
                                          alpha: .27,
                                        ),
                                        width: .8,
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: cobalt.withValues(alpha: .19),
                                          blurRadius: 28,
                                          offset: Offset(0, 9),
                                        ),
                                      ],
                                    ),
                                    child: const Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Flexible(
                                          child: Text(
                                            'Начать',
                                            style: TextStyle(
                                              fontWeight: FontWeight.w600,
                                              color: Color(0xffffffff),
                                              fontSize: 18,
                                              height: 1.2,
                                              letterSpacing: -.38,
                                            ),
                                          ),
                                        ),
                                        SizedBox(width: 10),
                                        RotatedBox(
                                          quarterTurns: 1,
                                          child: Mark(
                                            I.arrow_up,
                                            color: Color(0xffffffff),
                                            size: 20,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Sky extends CustomPainter {
  _Sky(this.time, this.progress, this.extent, this.night, this.front)
    : super(repaint: time);
  final Animation<double> time;
  final double progress, extent;
  final bool night, front;

  @override
  bool shouldRepaint(_Sky old) =>
      old.progress != progress || old.night != night || old.extent != extent;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(extent / 400);
    final angle = time.value * math.pi * 2;
    final light = night ? Color.lerp(blue, const Color(0xffffffff), .4)! : blue;
    final p = Paint();
    final phase = Curves.easeOutCubic.transform(
      const Interval(0, .66).transform(progress),
    );
    if (!front) {
      const area = Rect.fromLTWH(-280, -280, 560, 560);
      p.shader = RadialGradient(
        colors: [
          accentGlow.withValues(alpha: .44 * phase),
          accentGlow.withValues(alpha: .18 * phase),
          accentGlow.withValues(alpha: 0),
        ],
        stops: const [0, .48, 1],
      ).createShader(area);
      canvas.drawCircle(Offset.zero, 280, p);
      p.shader = null;
      for (int i = 0; i < 68; i++) {
        final a = i * 2.4 + angle * .14 + (1 - phase) * 1.1;
        final r = 104 + i * 51 % 109 + (1 - phase) * 90;
        final at = Offset(math.cos(a), math.sin(a)) * r;
        final alpha = .3 + .24 * math.sin(angle * 2 + i);
        p.color = light.withValues(alpha: alpha * phase);
        canvas.drawCircle(at, .48 + i % 4 * .2, p);
      }
    }
    for (int i = 0; i < 2; i++) {
      canvas.save();
      canvas.rotate(
        (i == 0 ? -.38 : .51) + .11 * math.sin(angle + i) + (1 - phase) * .82,
      );
      final rx = (i == 0 ? 173.0 : 151.0) * (.4 + .6 * phase);
      final ry = (i == 0 ? 65.0 : 91.0) * phase;
      final ellipse = Rect.fromLTRB(-rx, -ry, rx, ry);
      p
        ..style = PaintingStyle.stroke
        ..strokeWidth = i == 0 ? .98 : .72
        ..color = (front ? const Color(0xffffffff) : light).withValues(
          alpha: (i == 0 ? .5 : .25) * phase,
        );
      canvas.drawArc(ellipse, front ? 0 : math.pi, math.pi, false, p);
      final a =
          (angle * (i == 0 ? 2 : -1) + i * math.pi + 2.56 + phase * 4.4) %
          (2 * math.pi);
      if ((a < math.pi) == front) {
        final at = Offset(rx * math.cos(a), ry * math.sin(a));
        p
          ..style = PaintingStyle.fill
          ..color = light.withValues(alpha: .5 * phase)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
        canvas.drawCircle(at, 6, p);
        p
          ..maskFilter = null
          ..color = (front || night ? const Color(0xffffffff) : light)
              .withValues(alpha: phase);
        canvas.drawCircle(at, i == 0 ? 3.3 : 2.4, p);
      }
      canvas.restore();
    }
    if (front) {
      final star = Curves.easeOutBack.transform(
        const Interval(.3, .57).transform(progress),
      );
      canvas.translate(75, -81);
      canvas.scale(star * (1 + .1 * math.sin(angle * 3)));
      p
        ..style = PaintingStyle.fill
        ..color = accentGlow.withValues(alpha: .6)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12);
      canvas.drawCircle(Offset.zero, 18, p);
      p
        ..maskFilter = null
        ..color = const Color(0xffffffff);
      canvas.drawPath(
        Path()
          ..moveTo(0, -24)
          ..quadraticBezierTo(2, -2, 22, 0)
          ..quadraticBezierTo(2, 2, 0, 24)
          ..quadraticBezierTo(-2, 2, -22, 0)
          ..quadraticBezierTo(-2, -2, 0, -24)
          ..close(),
        p,
      );
    }
  }
}
