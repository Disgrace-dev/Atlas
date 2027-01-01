import 'wallpaper.dart';

import 'package:flutter/gestures.dart' show DragStartBehavior;

import 'typography.dart';

import 'dart:async';
import 'dart:math';

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'symbols.dart';
import 'marks.dart';
export 'marks.dart';
export 'symbols.dart';

const pressScale = 1.19,
    stiffness = 410.0,
    damping = .68,
    stretchFactor = .044,
    buttonPress = 1.055,
    stretchX = .085,
    stretchY = .04,
    springStiffness = 420.0,
    springDamping = .62,
    overlayOpacity = .48,
    startScale = .95,
    radius = 36.0,
    buttonRadius = 22.0,
    padding = 14.0;
const openDuration = 250, closeDuration = 100;
final blurStrength = ValueNotifier<double>(.55);
Color get choiceTrack => ink.withValues(alpha: .065);
final transparency = ValueNotifier<double>(0);
double step5(double n) => (n.clamp(0, 1) * 20).round() / 20;
Color panelColor(Color c, [double? amount]) => c.withValues(
  alpha: c.a * (1 - (amount ?? transparency.value).clamp(0, 1) * .52),
);

final spectrum = ValueNotifier<List<double>>([0, 0, 0]);
final dark = ValueNotifier(true);
Color get paper =>
    dark.value ? const Color(0xff101923) : const Color(0xfff3f6fb);
Color get ink => dark.value ? const Color(0xfff3f7ff) : const Color(0xff15243b);
Color get muted =>
    dark.value ? const Color(0xffb0bfd1) : const Color(0xff596b82);
final accentIndex = ValueNotifier<int>(0);
const accentFills = [
  Color(0xff0869e7),
  Color(0xff006e87),
  Color(0xffab4907),
  Color(0xffc32956),
  Color(0xff525f74),
];
const accentLights = [
  Color(0xff79bcff),
  Color(0xff63dcef),
  Color(0xffffb169),
  Color(0xffff93ad),
  Color(0xffced7e5),
];
Color get cobalt => accentFills[accentIndex.value];
Color get blue => dark.value ? accentLights[accentIndex.value] : cobalt;
Color get accentGlow => OrbLook.swatches[accentIndex.value];
const ease = Cubic(.23, 1, .32, 1);
Color get tile => dark.value ? const Color(0xff202f43) : Colors.white;
BoxDecoration surfaceStyle([double r = 28, Color? tint]) => BoxDecoration(
  borderRadius: BorderRadius.circular(r),
  color: panelColor(tint == null ? tile : Color.alphaBlend(tint, tile)),
  border: Border.all(width: .6, color: ink.withValues(alpha: .055)),
  boxShadow: [
    BoxShadow(
      color: Colors.black.withValues(alpha: dark.value ? .12 : .045),
      blurRadius: 12,
      offset: Offset(0, 4),
    ),
  ],
);

class SurfaceClip extends StatelessWidget {
  const SurfaceClip({
    super.key,
    required this.radius,
    required this.child,
    this.enabled = true,
  });
  final double radius;
  final bool enabled;
  final Widget child;
  @override
  Widget build(BuildContext context) =>
      enabled ? Frost(radius: radius, child: child) : child;
}

class Spring {
  double x, v = 0, target;
  Spring(this.x) : target = x;
  bool step(double dt, [double k = stiffness, double d = damping]) {
    v += ((target - x) * k - 2 * d * sqrt(k) * v) * dt;
    x += v * dt;
    if ((x - target).abs() + v.abs() < .001) {
      x = target;
      v = 0;
      return false;
    }
    return true;
  }
}

mixin Motion<T extends StatefulWidget>
    on State<T>, SingleTickerProviderStateMixin<T> {
  late final Ticker ticker = createTicker(frame);
  Duration prev = Duration.zero;
  bool tick(double dt);
  void frame(Duration now) {
    var dt = ((now - prev).inMicroseconds / 1e6).clamp(.001, .05);
    prev = now;
    bool active = true;
    while (dt > 0) {
      active = tick(min(dt, .008));
      dt -= .008;
    }
    setState(() {});
    if (!active) ticker.stop();
  }

  void start() {
    if (!ticker.isActive) {
      prev = Duration.zero;
      ticker.start();
    }
  }

  @override
  void dispose() {
    ticker.dispose();
    super.dispose();
  }
}

class Press extends StatefulWidget {
  const Press(this.action, this.child, {this.tip, super.key});
  final VoidCallback? action;
  final Widget child;
  final String? tip;
  @override
  State<Press> createState() => _PressState();
}

class _PressState extends State<Press>
    with SingleTickerProviderStateMixin, Motion {
  final push = Spring(0), pull = Spring(0);
  Offset origin = Offset.zero;
  @override
  bool tick(double dt) =>
      push.step(dt, springStiffness, springDamping) | pull.step(dt);
  void release() {
    push.target = pull.target = 0;
    start();
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.action != null;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final p = reduced ? 0.0 : push.x;
    final f = reduced ? 0.0 : pull.x;
    final w = Semantics(
      button: true,
      enabled: active,
      child: Listener(
        onPointerDown: (e) {
          if (active) {
            origin = e.localPosition;
            push.target = 1;
            start();
          }
        },
        onPointerMove: (e) {
          if (push.target > 0) {
            pull.target = ((e.localPosition.dx - origin.dx).abs() / 60).clamp(
              0,
              1,
            );
            start();
          }
        },
        onPointerUp: (_) => release(),
        onPointerCancel: (_) => release(),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapCancel: release,
          onTap: !active
              ? null
              : () {
                  HapticFeedback.selectionClick();
                  widget.action!();
                },
          child: Transform.scale(
            scaleX: 1 + (buttonPress - 1) * p + stretchX * f,
            scaleY: 1 + (buttonPress - 1) * p - stretchY * f,
            child: Opacity(
              opacity: active ? 1 : .45,
              child: Stack(
                fit: StackFit.passthrough,
                alignment: Alignment.center,
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(
                      minWidth: 46,
                      minHeight: 46,
                    ),
                    child: DefaultTextStyle.merge(
                      style: const TextStyle(letterSpacing: -.35),
                      child: widget.child,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return widget.tip == null
        ? w
        : Semantics(
            label: widget.tip,
            excludeSemantics: true,
            button: true,
            enabled: active,
            onTap: widget.action,
            child: w,
          );
  }
}

class Liquid extends StatefulWidget {
  final double value;
  final ValueChanged<double> change;
  final bool toggle;
  const Liquid(this.value, this.change, {this.toggle = false, super.key});
  @override
  State<Liquid> createState() => _LiquidState();
}

class _LiquidState extends State<Liquid>
    with SingleTickerProviderStateMixin, Motion {
  late final position = Spring(widget.value);
  final touch = Spring(0), stretch = Spring(0), edge = Spring(0);
  bool held = false, drag = false;
  double startX = 0, base = 0, last = 0;
  int stamp = 0;
  @override
  void didUpdateWidget(Liquid old) {
    super.didUpdateWidget(old);
    if (!held) {
      position.target = widget.value;
      start();
    }
  }

  @override
  bool tick(double dt) =>
      position.step(dt) | touch.step(dt) | stretch.step(dt) | edge.step(dt);
  void finish(bool cancel) {
    if (!held) return;
    held = false;
    final v = cancel
        ? widget.value
        : widget.toggle
        ? (drag ? (position.x > .5 ? 1.0 : 0.0) : 1 - widget.value)
        : step5(position.x);
    position.target = v;
    touch.target = edge.target = stretch.target = 0;
    start();
    if (!cancel) {
      widget.change(v);
      HapticFeedback.selectionClick();
    }
  }

  @override
  Widget build(BuildContext context) {
    final toggle = widget.toggle;
    final reduce = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      toggled: toggle ? widget.value > .5 : null,
      value: toggle ? null : '${(widget.value * 100).round()}%',
      increasedValue: toggle
          ? null
          : '${min(100, (widget.value * 100).round() + 5)}%',
      decreasedValue: toggle
          ? null
          : '${max(0, (widget.value * 100).round() - 5)}%',
      onIncrease: toggle
          ? null
          : () => widget.change(step5(widget.value + .05)),
      onDecrease: toggle
          ? null
          : () => widget.change(step5(widget.value - .05)),
      child: SizedBox(
        width: toggle ? 58 : double.infinity,
        height: 48,
        child: LayoutBuilder(
          builder: (c, b) {
            final width = b.maxWidth, span = max(1.0, width - 32);
            final x = (reduce && !held ? widget.value : position.x).clamp(
              0.0,
              1.0,
            );
            final t = touch.x.clamp(0.0, 1.0);
            final h = toggle ? 31.0 : 6.0;
            final extra = reduce || toggle ? 0.0 : edge.x;
            final size =
                (toggle ? 24 + 3 * x : 26) *
                (1 + (pressScale - 1) * (reduce ? 0 : t));
            final w = size * (1 + (reduce ? 0 : stretch.x));
            final track = Color.lerp(
              dark.value ? Colors.white24 : Colors.black12,
              cobalt,
              toggle ? x : 0,
            )!;
            return Listener(
              onPointerDown: (e) {
                held = true;
                drag = false;
                startX = last = e.localPosition.dx;
                stamp = e.timeStamp.inMicroseconds;
                touch.target = 1;
                base = toggle ? position.x : ((startX - 16) / span).clamp(0, 1);
                position.x = position.target = base;
                position.v = 0;
                start();
              },
              onPointerMove: (e) {
                if (!held) return;
                final dx = e.localPosition.dx;
                final diff = dx - startX;
                if (diff.abs() > 3) drag = true;
                final raw = base + diff / span;
                position.x = position.target = raw.clamp(0, 1);
                edge.target = 10 * atan((raw - position.x) * span / 40);
                final speed =
                    (dx - last).abs() *
                    1e6 /
                    max(1000, e.timeStamp.inMicroseconds - stamp);
                stretch.x = min(.38, speed * stretchFactor / 100);
                stretch.v = 0;
                last = dx;
                stamp = e.timeStamp.inMicroseconds;
                if (!toggle && step5(position.x) != widget.value) {
                  widget.change(step5(position.x));
                }
                start();
              },
              onPointerCancel: (_) => finish(true),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => finish(false),
                onTapCancel: () {},
                onHorizontalDragStart: (_) {},
                onHorizontalDragUpdate: (_) {},
                onHorizontalDragEnd: (_) => finish(false),
                onHorizontalDragCancel: () => scheduleMicrotask(() {
                  if (mounted && held) finish(true);
                }),
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.center,
                  children: [
                    Positioned(
                      left: toggle ? 0 : 16 + min(0.0, extra),
                      right: toggle ? 0 : 16 - max(0.0, extra),
                      height: h,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: track,
                          borderRadius: BorderRadius.circular(40),
                        ),
                        child: toggle
                            ? null
                            : FractionallySizedBox(
                                alignment: Alignment.centerLeft,
                                widthFactor: x,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: cobalt,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                ),
                              ),
                      ),
                    ),
                    Positioned(
                      left: 16 + span * x + extra - w / 2,
                      width: w,
                      height: size,
                      child: SurfaceClip(
                        enabled: t > .01,
                        radius: 42,
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(42),
                            color: Colors.white.withValues(alpha: 1 - .08 * t),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: .86),
                              width: 1,
                            ),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x36052043),
                                blurRadius: 7,
                                offset: Offset(0, 3),
                              ),
                            ],
                          ),
                          child: Center(
                            child: Opacity(
                              opacity: t * .04,
                              child: Container(
                                width: w - 6,
                                height: toggle ? 23 : 9,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(22),
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      Colors.white54,
                                      toggle ? track : blue,
                                      Colors.white38,
                                    ],
                                  ),
                                ),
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
    );
  }
}

Future<bool?> confirm(
  BuildContext context,
  String title,
  String body,
  String action,
) => Navigator.of(context).push(Modal(title, body, action));

class Modal extends PopupRoute<bool> {
  final String title, body, action;
  Modal(this.title, this.body, this.action);
  @override
  bool get barrierDismissible => false;
  @override
  Color get barrierColor => Colors.black.withValues(alpha: overlayOpacity);
  @override
  String? get barrierLabel => null;
  @override
  Duration get transitionDuration => const Duration(milliseconds: openDuration);
  @override
  Duration get reverseTransitionDuration =>
      const Duration(milliseconds: closeDuration);
  @override
  Widget buildPage(BuildContext c, Animation<double> a, Animation<double> b) {
    Widget button(String text, bool ok) => Press(
      () => Navigator.pop(c, ok),
      Container(
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: ok ? cobalt : ink.withValues(alpha: .08),
          borderRadius: BorderRadius.circular(buttonRadius),
          border: Border.all(width: .5, color: Colors.white38),
        ),
        child: Text(
          text,
          style: TextStyle(
            color: ok ? Colors.white : ink,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.pop(c, false),
      },
      child: Focus(
        autofocus: true,
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(22),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(radius),
                child: SurfaceClip(
                  radius: radius,
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 380),
                    decoration: surfaceStyle(
                      radius,
                      paper.withValues(alpha: .90),
                    ),
                    padding: const EdgeInsets.all(padding),
                    child: Material(
                      type: MaterialType.transparency,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                            padding: const EdgeInsets.all(12),
                            child: Text(
                              title,
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w700,
                                color: ink,
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(12, 0, 12, 22),
                            child: Text(
                              body,
                              style: TextStyle(fontSize: 16, color: ink),
                            ),
                          ),
                          button(action, true),
                          const SizedBox(height: 8),
                          button('Отмена', false),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final v = animation.drive(CurveTween(curve: ease));
    return FadeTransition(
      opacity: v,
      child: ScaleTransition(
        scale: Tween(
          begin: MediaQuery.disableAnimationsOf(context) ? 1.0 : startScale,
          end: 1.0,
        ).animate(animation.drive(CurveTween(curve: bounce))),
        child: child,
      ),
    );
  }
}

Widget iconTap(
  String label,
  String icon,
  VoidCallback? action, {
  Color? color,
  bool circle = false,
}) => Press(
  action,
  SurfaceClip(
    enabled: circle,
    radius: 23,
    child: Container(
      alignment: Alignment.center,
      width: 46,
      height: 46,
      decoration: circle ? surfaceStyle() : null,
      child: MotionIcon(icon, color: color ?? ink, size: 22),
    ),
  ),
  tip: label,
);

class OrbLook {
  final int material;
  final double speed, glow;
  final bool wave;
  final Color? primary, secondary;
  const OrbLook({
    this.material = 0,
    this.speed = .55,
    this.glow = .55,
    this.wave = false,
    this.primary,
    this.secondary,
    this.tint = 0,
    this.shape = 0,
    this.intensity = .55,
    this.size = 1,
  });
  final int tint, shape;
  final double intensity, size;
  static const swatches = [
    Color(0xff258bff),
    Color(0xff00b8db),
    Color(0xffff8844),
    Color(0xffff557e),
    Color(0xff98a8bf),
  ];
  Widget apply(Widget child) {
    final c = primary ?? swatches[tint];
    // Map the blue channel to the highlight and preserve the white rim.
    List<double> mix(double channel) => [1 - channel, 0, channel, 0, 0];
    final paint =
        secondary != null || material > 0 || (tint == 0 && primary == null)
        ? child
        : ColorFiltered(
            colorFilter: ColorFilter.matrix([
              ...mix(c.r),
              ...mix(c.g),
              ...mix(c.b),
              0,
              0,
              0,
              1,
              0,
            ]),
            child: child,
          );
    return AnimatedScale(
      scale: size,
      duration: const Duration(milliseconds: 380),
      curve: bounce,
      child: paint,
    );
  }
}

class Orb extends StatefulWidget {
  final OrbLook look;
  const Orb({
    super.key,
    this.look = const OrbLook(),
    this.flow = 0,
    this.energy = 0,
    this.speaking = false,
  });
  final double flow, energy;
  final bool speaking;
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
    if (!TickerMode.valuesOf(context).enabled ||
        MediaQuery.disableAnimationsOf(context)) {
      anim.stop();
    } else if (!anim.isAnimating) {
      anim.repeat();
    }
  }

  @override
  void dispose() {
    finger.dispose();
    anim.dispose();
    super.dispose();
  }

  final finger = ValueNotifier<Offset?>(null);
  void point(PointerEvent e) {
    final size = context.size;
    if (size != null) {
      finger.value =
          (e.localPosition - size.center(Offset.zero)) *
          (250 / size.shortestSide);
    }
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: point,
    onPointerMove: point,
    onPointerCancel: (_) => finger.value = null,
    onPointerUp: (_) => finger.value = null,
    child: widget.look.apply(
      RepaintBoundary(
        child: CustomPaint(
          painter: Field(
            anim,
            look: widget.look,
            finger: finger,
            shape: widget.look.shape,
            intensity: widget.look.intensity,
            flow: widget.flow,
            energy: widget.energy,
            speaking: widget.speaking,
          ),
          size: const Size.square(250),
        ),
      ),
    ),
  );
}

class Field extends CustomPainter {
  final OrbLook look;
  final ValueNotifier<Offset?>? finger;
  final Animation<double> t;
  final double flow, energy;
  final bool speaking;
  final int shape;
  final double intensity;
  Field(
    this.t, {
    this.look = const OrbLook(),
    this.finger,
    this.shape = 0,
    this.intensity = .55,
    this.flow = 0,
    this.energy = 0,
    this.speaking = false,
  }) : super(repaint: Listenable.merge([t, spectrum, ?finger]));
  void currents(Canvas canvas, Rect bounds, bool mini) {
    // All motion stays inside the same spherical silhouette.
    final wave = speaking ? -flow : flow;
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final n = mini ? 18 : 48;
    for (int layer = 0; layer < 3; layer++) {
      final a = wave + layer * 2.094;
      final center = Offset(53 * cos(a), 42 * sin(a * 2 + layer));
      canvas.drawCircle(
        center,
        75,
        Paint()
          ..shader = RadialGradient(
            colors: [
              (speaking ? const Color(0xff146bff) : const Color(0xff00c8ff))
                  .withValues(alpha: .6 * energy),
              const Color(0x000e71ed),
            ],
          ).createShader(Rect.fromCircle(center: center, radius: 75)),
      );
    }
    for (int j = 0; j < (mini ? 4 : 12); j++) {
      final k = j / (mini ? 3 : 11);
      final path = Path();
      for (int i = 0; i <= n; i++) {
        final x = i * 2 / n - 1;
        final arc = sqrt(max(0.0, 1 - x * x));
        final f = speaking
            ? sin(x * 4.4 + wave * 2 + k * 1.35) * .66 +
                  cos(x * 7 - wave * 3 + k) * .28
            : sin(x * 5.7 - wave + k * 1.28) * .58 +
                  cos(x * 3.1 + wave * 2) * .34;
        final y =
            (k - .5) * 33 * arc +
            (12 + energy * 39) *
                (shape == 1
                    ? sin(x * 9 + wave * 2 + k * 3) * .65
                    : shape == 2
                    ? cos(x * 3 + wave + k) * .7
                    : f) *
                arc -
            13 * x;
        if (i == 0) {
          path.moveTo(94 * x, y);
        } else {
          path.lineTo(94 * x, y);
        }
      }
      pen
        ..strokeWidth = mini ? (j == 0 ? 6 : 2.5) : (j == 0 ? 2.3 : 1.05)
        ..color = Color.lerp(
          const Color(0xffffffff),
          const Color(0xff9eeaff),
          k,
        )!.withValues(alpha: energy * (j == 0 ? .97 : .5 - .23 * k));
      canvas.drawPath(path, pen);
    }
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.transparent,
            const Color(0xcc0067dd).withValues(alpha: energy * .22),
          ],
          stops: const [.58, 1],
        ).createShader(bounds),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(size.shortestSide / 250);
    final phase = t.value * 2 * pi * (1 + (look.speed * 5).round());
    final a = look.primary ?? OrbLook.swatches[look.tint],
        b = look.secondary ?? Color.lerp(a, Colors.white, .70)!;
    final pointer = finger?.value;
    final bands = spectrum.value;
    final level = energy.clamp(0.0, 1.0);
    final flatten = look.wave ? (level * 2).clamp(0.0, 1.0) : 0.0;
    if (flatten > 0) {
      for (int line = 0; line < 4; line++) {
        final path = Path();
        for (int i = 0; i <= 100; i++) {
          final x = i / 50 - 1;
          final y =
              flatten *
              (1 - x * x) *
              (28 + level * 42 + bands[line % 3] * 14) *
              sin(x * 6 + flow + line * .74) *
              cos(x * 3 - flow * .5);
          if (i == 0) {
            path.moveTo(114 * x, y);
          } else {
            path.lineTo(114 * x, y);
          }
        }
        canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2 + line * .5
            ..strokeCap = StrokeCap.round
            ..color = Color.lerp(
              a,
              b,
              line / 3,
            )!.withValues(alpha: flatten * .92),
        );
      }
      if (flatten >= .999) return;
      canvas.scale(1 + .15 * flatten, 1 - flatten);
    }
    if (look.glow > .02) {
      canvas.drawCircle(
        Offset.zero,
        104,
        Paint()
          ..shader = RadialGradient(
            colors: [
              Colors.transparent,
              a.withValues(alpha: .5 * look.glow),
              Colors.transparent,
            ],
            stops: const [.65, .89, 1],
          ).createShader(const Rect.fromLTWH(-107, -107, 214, 214)),
      );
    }
    if (energy > .001) {
      for (int ring = 0; ring < 2; ring++) {
        final path = Path();
        for (int i = 0; i <= 96; i++) {
          final a = i * pi / 48;
          final r =
              97 +
              ring * 6 +
              energy *
                  (5 + 4 * sin(5 * a + flow) + 3 * cos(8 * a - flow * 1.5));
          final x = r * cos(a), y = r * sin(a);
          if (i == 0) {
            path.moveTo(x, y);
          } else {
            path.lineTo(x, y);
          }
        }
        canvas.drawPath(
          path..close(),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6
            ..color = blue.withValues(
              alpha: energy.clamp(0, 1) * (.46 - ring * .16),
            ),
        );
      }
    }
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
    if (look.material != 0 || look.secondary != null) {
      final style = look.material;
      final deep = Color.lerp(a, Colors.black, .55)!;
      p.shader = RadialGradient(
        center: Alignment(
          pointer == null ? -.28 : pointer.dx / 115,
          pointer == null ? -.38 : pointer.dy / 115,
        ),
        radius: .85,
        colors: [b, a, deep, b],
        stops: const [0, .45, .79, 1],
      ).createShader(rect);
      canvas.drawRect(rect, p);
      if (style == 2) {
        p.shader = SweepGradient(
          transform: GradientRotation(phase),
          colors: [deep, Colors.white, a, Colors.white, deep, b, deep],
        ).createShader(rect);
        canvas.drawRect(rect, p);
      }
      if (style == 4 || style == 5) {
        final nodes = <Offset>[];
        for (int i = 0; i < (style == 4 ? 50 : 165); i++) {
          final angle = i * 2.39996 + phase * (i % 3 + 1);
          final r =
              (9 +
                  82 * sqrt((i + 1) / (style == 4 ? 50 : 165)) +
                  4 * sin(phase + i)) *
              (1 + level * .10 * bands[i % 3]);
          final point = Offset.fromDirection(angle, r);
          if (style == 4) {
            for (final n in nodes) {
              if ((n - point).distanceSquared < 720) {
                canvas.drawLine(
                  n,
                  point,
                  Paint()
                    ..color = b.withValues(alpha: .54)
                    ..strokeWidth = .8,
                );
              }
            }
          }
          nodes.add(point);
          canvas.drawCircle(
            point,
            .72 + (i % 4) * .43 + level * bands[i % 3],
            Paint()..color = Colors.white.withValues(alpha: .78),
          );
        }
      } else if (style == 6) {
        for (int i = 0; i < 9; i++) {
          canvas.save();
          canvas.rotate(phase + i * .69);
          canvas.drawOval(
            Rect.fromCenter(
              center: Offset.zero,
              width: 168,
              height: 52 + 22 * sin(phase + i),
            ),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.6
              ..color = b.withValues(alpha: .72),
          );
          canvas.restore();
        }
        canvas.drawCircle(
          Offset.zero,
          22 + 8 * sin(phase * 3) + 8 * level,
          Paint()..color = Colors.white,
        );
      } else {
        for (int i = 0; i < 54; i++) {
          final k = i / 54;
          final line = Path();
          for (int x = -98; x <= 98; x += 4) {
            final y =
                (k - .5) * (style == 3 ? 138 : 85) +
                (style == 2 ? 10 : 23) * sin(x * .037 + k * 5 + phase) +
                (9 + level * 18 * bands[i % 3]) * cos(x * .059 - phase + k * 7);
            if (x == -98) {
              line.moveTo(x.toDouble(), y);
            } else {
              line.lineTo(x.toDouble(), y);
            }
          }
          canvas.drawPath(
            line,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = style == 3 ? 3 : .95
              ..color = Color.lerp(
                b,
                Colors.white,
                k,
              )!.withValues(alpha: style == 2 ? .18 : .44),
          );
        }
      }
    } else {
      for (int layer = 0; layer < 3; layer++) {
        canvas.save();
        canvas.rotate(
          [-.56, .42, -.19][layer] +
              (.04 + intensity * .26) * sin(phase + layer) +
              (shape == 1
                  ? layer * .62
                  : shape == 2
                  ? phase
                  : 0) +
              energy * (speaking ? .67 : .43) * sin(flow + layer * 2),
        );
        final ribbon = Path();
        final stroke = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = .74
          ..color = const Color(0x70ffffff);
        for (int i = 0; i < 32; i++) {
          final k = i / 31;
          final y =
              layer * 18 -
              33 +
              (2 + intensity * 13) * sin(phase + layer) +
              k * 40;
          final bend = shape == 1
              ? 1.4
              : shape == 2
              ? .38
              : 1.0;
          final path = Path()
            ..moveTo(-110, y - 20)
            ..cubicTo(
              -14,
              y + bend * (-104 + 85 * k + (6 + intensity * 25) * cos(phase)),
              -25,
              y + bend * (122 - 95 * k),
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
    }
    if (pointer != null) {
      canvas.drawCircle(
        pointer,
        50,
        Paint()
          ..shader = const RadialGradient(
            colors: [Color(0x99ffffff), Colors.transparent],
          ).createShader(Rect.fromCircle(center: pointer, radius: 50)),
      );
    }
    if (energy > .01) {
      for (int i = 0; i < 19; i++) {
        final x = (i - 9) * 8.0;
        final h =
            level *
            (6 + bands[i % 3] * 18 + 9 * sin(i + flow).abs()) *
            (1 - x.abs() / 100);
        canvas.drawLine(
          Offset(x, -h),
          Offset(x, h),
          Paint()
            ..strokeWidth = 3
            ..strokeCap = StrokeCap.round
            ..color = Colors.white.withValues(alpha: level * .75),
        );
      }
    }
    if (energy > .001) currents(canvas, rect, size.shortestSide < 90);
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
  bool shouldRepaint(Field old) =>
      old.look != look ||
      old.t != t ||
      old.shape != shape ||
      old.intensity != intensity ||
      old.flow != flow ||
      old.energy != energy ||
      old.speaking != speaking;
}

class Bounce extends Curve {
  const Bounce();
  @override
  double transformInternal(double t) =>
      1 - exp(-6 * t) * (cos(8 * t) + .75 * sin(8 * t));
}

const bounce = Bounce();

class EdgeFade extends StatelessWidget {
  const EdgeFade(this.child, {this.top = 0, super.key});
  final double top;
  final Widget child;
  @override
  Widget build(BuildContext context) => ShaderMask(
    blendMode: BlendMode.dstIn,
    shaderCallback: (r) {
      final f = ((top > 0 ? 32 : 24) / max(1, r.height)).clamp(0.0, .22);
      return LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: const [
          Colors.transparent,
          Colors.white,
          Colors.white,
          Colors.transparent,
        ],
        stops: [
          (top / max(1, r.height)).clamp(0.0, .38),
          (top / max(1, r.height)).clamp(0.0, .38) + f,
          1 - f,
          1,
        ],
      ).createShader(r);
    },
    child: child,
  );
}

class SolidPanel extends StatelessWidget {
  const SolidPanel(this.child, {this.r = 25, this.dense = false, super.key});
  final Widget child;
  final double r;
  final bool dense;
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(r),
    child: SurfaceClip(
      radius: r,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        decoration: surfaceStyle(r, paper.withValues(alpha: dense ? .88 : .14)),
        child: child,
      ),
    ),
  );
}

class ThemePicker extends StatefulWidget {
  const ThemePicker(this.value, this.changed, {super.key});
  final String value;
  final ValueChanged<String> changed;
  static const modes = {
    'system': 'Система',
    'light': 'Светлая',
    'dark': 'Тёмная',
  };
  @override
  State<ThemePicker> createState() => _ThemePickerState();
}

class _ThemePickerState extends State<ThemePicker>
    with SingleTickerProviderStateMixin, Motion {
  int get index => ThemePicker.modes.keys.toList().indexOf(widget.value);
  late final slide = Spring(index.toDouble());
  final squeeze = Spring(0);
  bool dragging = false;
  @override
  bool tick(double dt) => slide.step(dt, 390, .71) | squeeze.step(dt, 410, .7);
  @override
  void didUpdateWidget(ThemePicker old) {
    super.didUpdateWidget(old);
    if (!dragging && widget.value != old.value) {
      slide.target = index.toDouble();
      start();
    }
  }

  void follow(double x, double width) {
    dragging = true;
    final pos = (x / width * 3 - .5).clamp(0.0, 2.0);
    slide.x = slide.target = pos;
    slide.v = 0;
    squeeze.target = 1;
    if (pos.round() != index) {
      HapticFeedback.selectionClick();
      widget.changed(ThemePicker.modes.keys.elementAt(pos.round()));
    }
    start();
  }

  void end() {
    dragging = false;
    slide.target = slide.x.roundToDouble();
    squeeze.target = 0;
    start();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return LayoutBuilder(
      builder: (c, b) => GestureDetector(
        key: const Key('theme-track'),
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: (d) => follow(d.localPosition.dx, b.maxWidth),
        onHorizontalDragUpdate: (d) => follow(d.localPosition.dx, b.maxWidth),
        onHorizontalDragEnd: (_) => end(),
        onHorizontalDragCancel: end,
        child: Row(
          children: [
            for (final (i, e) in ThemePicker.modes.entries.indexed)
              Expanded(
                child: Semantics(
                  selected: index == i,
                  child: Press(
                    () => widget.changed(e.key),
                    Builder(
                      builder: (context) {
                        final amount =
                            (1 -
                                    ((reduced ? index.toDouble() : slide.x) - i)
                                        .abs())
                                .clamp(0.0, 1.0);
                        final active = i == index;
                        final night = i == 2;
                        const day = Color(0xffe6eefb),
                            midnight = Color(0xff122036);
                        return Padding(
                          padding: EdgeInsets.symmetric(horizontal: 4),
                          child: Column(
                            children: [
                              Transform.scale(
                                scale: .94 + .06 * amount + .02 * squeeze.x,
                                child: Container(
                                  height: 77,
                                  width: 90,
                                  padding: EdgeInsets.all(3),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(18),
                                    border: Border.all(
                                      width: 2,
                                      color: Color.lerp(
                                        Colors.transparent,
                                        blue,
                                        amount,
                                      )!,
                                    ),
                                  ),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(13),
                                    child: Stack(
                                      fit: StackFit.expand,
                                      children: [
                                        for (final isDark in [false, true])
                                          if (i == 0 || isDark == night)
                                            ClipRect(
                                              clipper: _Side(i == 0, isDark),
                                              child: ColoredBox(
                                                color: isDark ? midnight : day,
                                                child: Padding(
                                                  padding: EdgeInsets.symmetric(
                                                    horizontal: 9,
                                                    vertical: 8,
                                                  ),
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      Mark(
                                                        isDark ? I.moon : I.sun,
                                                        color: isDark
                                                            ? Colors.white
                                                            : cobalt,
                                                        size: 14,
                                                      ),
                                                      Spacer(),
                                                      FractionallySizedBox(
                                                        widthFactor: .66,
                                                        child: Container(
                                                          height: 5,
                                                          decoration: BoxDecoration(
                                                            color: isDark
                                                                ? Colors.white70
                                                                : Colors.white,
                                                            borderRadius:
                                                                BorderRadius.circular(
                                                                  4,
                                                                ),
                                                          ),
                                                        ),
                                                      ),
                                                      SizedBox(height: 6),
                                                      Align(
                                                        alignment: Alignment
                                                            .centerRight,
                                                        child: FractionallySizedBox(
                                                          widthFactor: .7,
                                                          child: Container(
                                                            height: 11,
                                                            decoration:
                                                                BoxDecoration(
                                                                  color: isDark
                                                                      ? blue
                                                                      : cobalt,
                                                                  borderRadius:
                                                                      BorderRadius.circular(
                                                                        6,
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
                                        if (i == 0)
                                          Positioned(
                                            right: 8,
                                            top: 8,
                                            child: Mark(
                                              I.moon,
                                              color: Colors.white,
                                              size: 14,
                                            ),
                                          ),
                                        Positioned(
                                          top: 4,
                                          right: 4,
                                          child: AnimatedScale(
                                            scale: active ? 1 : 0,
                                            duration: Duration(
                                              milliseconds: reduced ? 0 : 340,
                                            ),
                                            curve: bounce,
                                            child: Container(
                                              padding: EdgeInsets.all(3),
                                              decoration: BoxDecoration(
                                                shape: BoxShape.circle,
                                                color: cobalt,
                                              ),
                                              child: Mark(
                                                I.done,
                                                color: Colors.white,
                                                size: 12,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              SizedBox(height: 5),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  e.value,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: active
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                    color: Color.lerp(muted, blue, amount),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Side extends CustomClipper<Rect> {
  final bool split, right;
  const _Side(this.split, this.right);
  @override
  Rect getClip(Size size) => !split
      ? Offset.zero & size
      : Rect.fromLTWH(
          right ? size.width * .5 : 0,
          0,
          size.width * .5,
          size.height,
        );
  @override
  bool shouldReclip(_Side old) => old.split != split || old.right != right;
}

class SideFade extends StatefulWidget {
  const SideFade(this.child, {super.key, this.blurEdges = false});
  final bool blurEdges;
  final Widget child;
  @override
  State<SideFade> createState() => _SideFadeState();
}

class _SideFadeState extends State<SideFade> {
  double before = 0, after = 0;
  void measure(ScrollMetrics m) {
    if (m.axis != Axis.horizontal) return;
    final left = min(1.0, m.extentBefore / 10),
        right = min(1.0, m.extentAfter / 10);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && (left != before || right != after)) {
        setState(() {
          before = left;
          after = right;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollMetricsNotification>(
        onNotification: (n) {
          measure(n.metrics);
          return false;
        },
        child: NotificationListener<ScrollNotification>(
          onNotification: (n) {
            measure(n.metrics);
            return false;
          },
          child: ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (r) {
              final f = ((widget.blurEdges ? 30 : 18) / max(1, r.width)).clamp(
                0.0,
                .22,
              );
              return LinearGradient(
                colors: [
                  Colors.white.withValues(alpha: 1 - before),
                  Colors.white,
                  Colors.white,
                  Colors.white.withValues(alpha: 1 - after),
                ],
                stops: [0, f, 1 - f, 1],
              ).createShader(r);
            },
            child: !widget.blurEdges
                ? widget.child
                : Stack(
                    children: [
                      widget.child,
                      for (final left in [true, false])
                        if ((left ? before : after) > 0)
                          Positioned(
                            top: 0,
                            bottom: 0,
                            left: left ? 0 : null,
                            right: left ? null : 0,
                            width: 20,
                            child: IgnorePointer(
                              child: ClipRect(
                                child: BackdropFilter(
                                  filterConfig: ImageFilterConfig.blur(
                                    bounded: true,
                                    sigmaX: 3 * (left ? before : after),
                                    sigmaY: 2 * (left ? before : after),
                                  ),
                                  child: const SizedBox.expand(),
                                ),
                              ),
                            ),
                          ),
                    ],
                  ),
          ),
        ),
      );
}

class PopIn extends StatelessWidget {
  const PopIn({super.key, required this.child, this.delay = 0});
  final Widget child;
  final int delay;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: Duration(
      milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 360 + delay,
    ),
    builder: (_, v, w) {
      final x = ((v * (360 + delay) - delay) / 360).clamp(0.0, 1.0);
      final t = bounce.transform(x);
      return Opacity(
        opacity: (x * 3).clamp(0.0, 1.0),
        child: Transform.translate(
          offset: Offset(0, 9 * (1 - t)),
          child: Transform.scale(scale: .96 + .04 * t, child: w),
        ),
      );
    },
    child: child,
  );
}

class PromptPreview extends StatefulWidget {
  const PromptPreview(this.text, {super.key});
  final String text;
  @override
  State<PromptPreview> createState() => _PromptPreviewState();
}

class _PromptPreviewState extends State<PromptPreview> {
  bool open = false;
  @override
  Widget build(BuildContext context) {
    final parts = widget.text.split('\n\n');
    final duration = Duration(
      milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 360,
    );
    return Padding(
      padding: EdgeInsets.only(top: 14, bottom: 3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Press(
            () => setState(() => open = !open),
            Row(
              children: [
                Container(
                  width: 37,
                  height: 37,
                  decoration: BoxDecoration(
                    color: blue.withValues(alpha: .11),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Mark(I.text_quote, color: blue, size: 20),
                ),
                SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Системный промт',
                        style: AtlasType.section.copyWith(fontSize: 16),
                      ),
                      Text(
                        'Атлас  ·  Базовые правила',
                        style: AtlasType.caption.copyWith(color: muted),
                      ),
                    ],
                  ),
                ),
                AnimatedRotation(
                  turns: open ? .5 : 0,
                  duration: duration,
                  curve: bounce,
                  child: Mark(I.chevron_down, color: muted, size: 18),
                ),
              ],
            ),
          ),
          SizedBox(height: 10),
          if (open)
            Text(parts.first, style: AtlasType.prose.copyWith(color: ink)),
          AnimatedSize(
            duration: duration,
            alignment: Alignment.topLeft,
            curve: ease,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (open)
                  for (final (i, part) in parts.skip(1).indexed)
                    PopIn(
                      delay: i * 40,
                      child: Padding(
                        padding: EdgeInsets.only(top: 14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              part.split('\n').first,
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: blue,
                                fontSize: 14,
                              ),
                            ),
                            SizedBox(height: 4),
                            Text(
                              part.split('\n').skip(1).join('\n'),
                              style: TextStyle(
                                fontSize: 14,
                                height: 1.4,
                                color: ink,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
              ],
            ),
          ),
          Padding(padding: EdgeInsets.only(top: 15), child: Divider(height: 1)),
        ],
      ),
    );
  }
}

class AccessChoice extends StatefulWidget {
  const AccessChoice(this.title, this.ask, this.change, {super.key});
  final String title;
  final bool ask;
  final ValueChanged<bool> change;
  @override
  State<AccessChoice> createState() => _AccessState();
}

class _AccessState extends State<AccessChoice> {
  bool expanded = false;
  static String label(bool value) => value ? 'С подтверждением' : 'Сразу';
  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    final duration = Duration(milliseconds: reduced ? 0 : 260);
    final mode = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: AnimatedSwitcher(
            duration: duration,
            child: Text(
              label(widget.ask),
              key: ValueKey(widget.ask),
              style: TextStyle(
                color: widget.ask ? blue : muted,
                fontSize: 13,
                letterSpacing: -.3,
              ),
            ),
          ),
        ),
        const SizedBox(width: 5),
        AnimatedRotation(
          turns: expanded ? .5 : 0,
          duration: duration,
          curve: ease,
          child: Mark(I.chevron_down, color: muted, size: 14),
        ),
      ],
    );
    final title = Text(
      widget.title,
      style: TextStyle(
        color: ink,
        fontSize: 15,
        fontWeight: FontWeight.w500,
        letterSpacing: -.34,
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          expanded: expanded,
          button: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => expanded = !expanded),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 49),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 9),
                child: Row(
                  children: [
                    AnimatedContainer(
                      duration: duration,
                      width: 4,
                      height: expanded ? 24 : 14,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(4),
                        color: widget.ask ? blue : muted.withValues(alpha: .38),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: LayoutBuilder(
                        builder: (_, box) =>
                            MediaQuery.textScalerOf(context).scale(14) > 16 ||
                                box.maxWidth < 272
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  title,
                                  const SizedBox(height: 4),
                                  mode,
                                ],
                              )
                            : Row(
                                children: [
                                  Expanded(child: title),
                                  const SizedBox(width: 6),
                                  ConstrainedBox(
                                    constraints: BoxConstraints(
                                      maxWidth: box.maxWidth * .49,
                                    ),
                                    child: mode,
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
        ),
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: expanded ? 1 : 0),
          duration: Duration(
            milliseconds: reduced
                ? 0
                : expanded
                ? 450
                : 215,
          ),
          curve: expanded ? bounce : Curves.easeOutCubic,
          builder: (_, v, child) => v <= 0
              ? const SizedBox.shrink()
              : ClipRect(
                  child: Align(
                    alignment: Alignment.topCenter,
                    heightFactor: v,
                    child: Opacity(
                      opacity: (v * 1.6).clamp(0, 1),
                      child: IgnorePointer(ignoring: !expanded, child: child),
                    ),
                  ),
                ),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 11),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: ink.withValues(alpha: .048),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Column(
                  children: [
                    for (final ask in [false, true])
                      Semantics(
                        selected: ask == widget.ask,
                        button: true,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            if (ask != widget.ask) {
                              widget.change(ask);
                            } else {
                              setState(() => expanded = false);
                            }
                          },
                          child: AnimatedContainer(
                            duration: duration,
                            decoration: BoxDecoration(
                              color: ask == widget.ask
                                  ? blue.withValues(alpha: .12)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 13,
                              vertical: 11,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    label(ask),
                                    style: TextStyle(
                                      fontSize: 15,
                                      color: ask == widget.ask ? blue : ink,
                                    ),
                                  ),
                                ),
                                MotionIcon(
                                  ask == widget.ask ? I.verified : I.ring,
                                  color: ask == widget.ask ? blue : muted,
                                  size: 21,
                                ),
                              ],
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
      ],
    );
  }
}

class OptionStrip extends StatefulWidget {
  const OptionStrip(
    this.title,
    this.choices,
    this.index,
    this.select, {
    this.bottomGap = 16,
    super.key,
  });
  final double bottomGap;
  final String title;
  final List<String> choices;
  final int index;
  final ValueChanged<int> select;
  @override
  State<OptionStrip> createState() => _StripState();
}

class _StripState extends State<OptionStrip> {
  double? hover;
  void track(double x, double width) {
    final pos = ((x - 3) / (width - 6) * widget.choices.length - .5).clamp(
      0.0,
      widget.choices.length - 1.0,
    );
    final before = hover?.round() ?? widget.index;
    setState(() => hover = pos);
    if (pos.round() != before) widget.select(pos.round());
  }

  void finish() => setState(() => hover = null);
  @override
  Widget build(BuildContext context) {
    final n = widget.choices.length;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final position = hover ?? widget.index.toDouble();
    return Padding(
      padding: EdgeInsets.only(bottom: widget.bottomGap),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.title.isNotEmpty) ...[
            Text(
              widget.title,
              style: TextStyle(
                fontSize: 15,
                color: ink,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 9),
          ],
          LayoutBuilder(
            builder: (_, box) => GestureDetector(
              behavior: HitTestBehavior.opaque,
              dragStartBehavior: DragStartBehavior.down,
              onHorizontalDragUpdate: (d) {
                if (d.delta.dx != 0) {
                  track(d.localPosition.dx, box.maxWidth);
                }
              },
              onHorizontalDragEnd: (_) => finish(),
              onHorizontalDragCancel: finish,
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  color: choiceTrack,
                ),
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: AnimatedAlign(
                        duration: Duration(
                          milliseconds: reduced || hover != null ? 0 : 340,
                        ),
                        curve: bounce,
                        alignment: Alignment(2 * position / (n - 1) - 1, 0),
                        child: FractionallySizedBox(
                          widthFactor: 1 / n,
                          heightFactor: 1,
                          child: AnimatedScale(
                            scale: hover == null || reduced ? 1 : 1.04,
                            duration: Duration(milliseconds: reduced ? 0 : 150),
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: cobalt,
                                borderRadius: BorderRadius.circular(17),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: .09),
                                    blurRadius: 6,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        for (int i = 0; i < n; i++)
                          Expanded(
                            child: Semantics(
                              selected: widget.index == i,
                              button: true,
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () => widget.select(i),
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    minHeight: 40,
                                  ),
                                  child: Center(
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 11,
                                        horizontal: 2,
                                      ),
                                      child: AnimatedDefaultTextStyle(
                                        duration: Duration(
                                          milliseconds: reduced ? 0 : 125,
                                        ),
                                        style: DefaultTextStyle.of(context)
                                            .style
                                            .copyWith(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                              color: position.round() == i
                                                  ? Colors.white
                                                  : muted,
                                            ),
                                        child: Text(
                                          widget.choices[i],
                                          textAlign: TextAlign.center,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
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
}

class FilterRow extends StatelessWidget {
  const FilterRow({super.key, required this.visible, required this.child});
  final bool visible;
  final Widget child;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: visible ? 1 : 0, end: visible ? 1 : 0),
    duration: Duration(
      milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 330,
    ),
    curve: Curves.easeInOutCubic,
    child: child,
    builder: (_, v, content) => v <= 0
        ? const SizedBox.shrink()
        : ClipRect(
            child: Align(
              heightFactor: v,
              alignment: Alignment.topCenter,
              child: IgnorePointer(
                ignoring: !visible,
                child: Opacity(opacity: v.clamp(0, 1), child: content),
              ),
            ),
          ),
  );
}

class VolumeNumber extends StatefulWidget {
  const VolumeNumber(this.value, {super.key});
  final int value;
  @override
  State<VolumeNumber> createState() => _VolumeNumberState();
}

class _VolumeNumberState extends State<VolumeNumber>
    with SingleTickerProviderStateMixin {
  late final roll = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 170),
    value: 1,
  );
  late int previous = widget.value;
  @override
  void didUpdateWidget(VolumeNumber old) {
    super.didUpdateWidget(old);
    if (old.value == widget.value) {
      return;
    }
    if (MediaQuery.disableAnimationsOf(context)) {
      roll.value = 1;
      previous = widget.value;
      return;
    }
    // During a continuous drag, change the destination without restarting every frame.
    if (!roll.isAnimating || roll.value > .65) {
      previous = old.value;
      roll.forward(from: 0);
    }
  }

  @override
  void dispose() {
    roll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = DefaultTextStyle.of(context).style.copyWith(
      color: blue,
      fontSize: 16,
      fontWeight: FontWeight.w600,
      height: 1.55,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Semantics(
      label: '${widget.value}%',
      excludeSemantics: true,
      child: AnimatedBuilder(
        animation: roll,
        builder: (_, child) {
          final t = sin(pi * roll.value);
          return Transform.translate(
            offset: Offset((widget.value >= previous ? 1 : -1) * t * 2, -2 * t),
            child: Transform.scale(scale: 1 + .105 * t, child: child),
          );
        },
        child: Text('${widget.value}%', style: style),
      ),
    );
  }
}

Widget doneCircle(VoidCallback onDone, {String label = 'Готово'}) => Semantics(
  label: label,
  button: true,
  child: Press(
    onDone,
    Container(
      width: 44,
      height: 44,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: cobalt,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: cobalt.withValues(alpha: .2),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: MotionIcon(I.done, color: Colors.white, size: 22),
    ),
  ),
);
Widget routeRow(
  String icon,
  String label,
  VoidCallback onTap, {
  bool inset = false,
}) => Press(
  onTap,
  Container(
    decoration: inset
        ? BoxDecoration(
            color: choiceTrack,
            borderRadius: BorderRadius.circular(20),
          )
        : surfaceStyle(20),
    padding: const EdgeInsets.all(16),
    child: Row(
      children: [
        MotionIcon(icon, color: blue, size: 20),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              color: ink,
              fontWeight: FontWeight.w600,
              fontSize: 16,
            ),
          ),
        ),
        MotionIcon(I.chevron_down, color: muted, size: 16),
      ],
    ),
  ),
);
Future<void> atlasSheet(
  BuildContext c,
  String title,
  WidgetBuilder body, {
  bool mini = false,
}) => showModalBottomSheet<void>(
  context: c,
  backgroundColor: Colors.transparent,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (page) => AnimatedPadding(
    duration: const Duration(milliseconds: 220),
    curve: ease,
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(page).bottom),
    child: FractionallySizedBox(
      heightFactor: mini ? .60 : .83,
      child: SheetPanel(
        mini: mini,
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              Container(
                width: 40,
                height: 5,
                margin: const EdgeInsets.only(top: 11, bottom: 9),
                decoration: BoxDecoration(
                  color: muted.withValues(alpha: .45),
                  borderRadius: BorderRadius.circular(5),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: [
                    const SizedBox(width: 46),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          title,
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          style: TextStyle(
                            color: ink,
                            fontSize: 21,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    doneCircle(() => Navigator.pop(page)),
                  ],
                ),
              ),
              Expanded(child: EdgeFade(body(page))),
            ],
          ),
        ),
      ),
    ),
  ),
);

class Frost extends StatelessWidget {
  const Frost({
    super.key,
    required this.child,
    this.radius = 0,
    this.amount,
    this.blur,
    this.cacheWallpaper = false,
    this.top = false,
  });
  final Widget child;
  final double radius;
  final double? amount, blur;
  final bool cacheWallpaper;
  final bool top;
  @override
  Widget build(BuildContext context) {
    final value = amount ?? transparency.value;
    final sigma = 32 * (blur ?? blurStrength.value);
    return ClipRRect(
      borderRadius: top
          ? BorderRadius.vertical(top: Radius.circular(radius))
          : BorderRadius.circular(radius),
      child: RegionBlur(
        sigma: value > 0 ? sigma : 0,
        cacheWallpaper: cacheWallpaper,
        child: child,
      ),
    );
  }
}

class SheetPanel extends StatelessWidget {
  const SheetPanel({
    super.key,
    required this.child,
    this.mini = false,
    this.radius = 34,
  });
  final Widget child;
  final bool mini;
  final double radius;
  @override
  Widget build(BuildContext context) => Frost(
    radius: radius,
    top: true,
    amount: mini ? 0 : null,
    child: Material(color: mini ? paper : panelColor(paper), child: child),
  );
}

Future<T?> paperSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  bool showDragHandle = false,
  bool useSafeArea = false,
  ShapeBorder? shape,
  bool mini = false,
}) => showModalBottomSheet<T>(
  context: context,
  backgroundColor: Colors.transparent,
  shape: shape,
  clipBehavior: Clip.antiAlias,
  useSafeArea: useSafeArea,
  isScrollControlled: isScrollControlled,
  builder: (c) => SheetPanel(
    mini: mini,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showDragHandle)
          Center(
            child: Container(
              width: 38,
              height: 5,
              margin: const EdgeInsets.symmetric(vertical: 13),
              decoration: BoxDecoration(
                color: muted.withValues(alpha: .42),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
        Flexible(child: builder(c)),
      ],
    ),
  ),
);

class StyleChoices extends StatelessWidget {
  const StyleChoices(
    this.labels,
    this.selected,
    this.change, {
    super.key,
    this.icons,
    this.horizontal = false,
  });
  final List<String> labels;
  final int selected;
  final ValueChanged<int> change;
  final Widget Function(int, Color)? icons;
  final bool horizontal;
  @override
  Widget build(BuildContext context) {
    final duration = Duration(
      milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 290,
    );
    Widget item(int i) {
      final on = i == selected;
      return Semantics(
        selected: on,
        button: true,
        child: Press(
          () => change(i),
          AnimatedContainer(
            duration: duration,
            curve: ease,
            padding: EdgeInsets.symmetric(
              vertical: 10,
              horizontal: horizontal ? 14 : 5,
            ),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(horizontal ? 24 : 17),
              color: on ? cobalt : choiceTrack,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icons != null) ...[
                  AnimatedScale(
                    scale: on ? 1.12 : 1,
                    duration: duration,
                    curve: bounce,
                    child: icons!(i, on ? Colors.white : blue),
                  ),
                  const SizedBox(height: 6),
                ],
                AnimatedDefaultTextStyle(
                  duration: duration,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: on ? Colors.white : ink,
                  ),
                  child: horizontal
                      ? Text(labels[i], textAlign: TextAlign.center)
                      : SizedBox(
                          width: double.infinity,
                          height: MediaQuery.textScalerOf(context).scale(20),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              labels[i],
                              maxLines: 1,
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (horizontal) {
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        child: Row(
          children: [
            for (int i = 0; i < labels.length; i++)
              Padding(padding: const EdgeInsets.only(right: 6), child: item(i)),
          ],
        ),
      );
    }
    return LayoutBuilder(
      builder: (_, box) {
        final count =
            box.maxWidth < 270 ||
                MediaQuery.textScalerOf(context).scale(14) > 17
            ? 2
            : 3;
        return _ChoiceDrag(
          count: labels.length,
          selected: selected,
          change: change,
          builder: (keys) => Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              for (int i = 0; i < labels.length; i++)
                SizedBox(
                  key: keys[i],
                  width: (box.maxWidth - 8 * (count - 1)) / count,
                  child: item(i),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _ChoiceDrag extends StatefulWidget {
  const _ChoiceDrag({
    required this.count,
    required this.selected,
    required this.change,
    required this.builder,
  });
  final int count, selected;
  final ValueChanged<int> change;
  final Widget Function(List<GlobalKey>) builder;
  @override
  State<_ChoiceDrag> createState() => _ChoiceDragState();
}

class _ChoiceDragState extends State<_ChoiceDrag> {
  final keys = <GlobalKey>[];
  int? last;
  void track(Offset point) {
    for (final (i, k) in keys.indexed) {
      final b = k.currentContext?.findRenderObject() as RenderBox?;
      if (b != null &&
          b.hasSize &&
          (Offset.zero & b.size).contains(b.globalToLocal(point))) {
        if (i != (last ?? widget.selected)) {
          last = i;
          widget.change(i);
          HapticFeedback.selectionClick();
        }
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    while (keys.length < widget.count) {
      keys.add(GlobalKey());
    }
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragStart: (d) {
        last = null;
        track(d.globalPosition);
      },
      onHorizontalDragUpdate: (d) => track(d.globalPosition),
      onLongPressStart: (d) {
        last = null;
        track(d.globalPosition);
      },
      onLongPressMoveUpdate: (d) => track(d.globalPosition),
      child: widget.builder(keys),
    );
  }
}

class ExpansionArrow extends StatelessWidget {
  const ExpansionArrow({super.key});
  @override
  Widget build(BuildContext context) {
    final controller = ExpansibleController.of(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (_, child) => AnimatedRotation(
        turns: controller.isExpanded ? 0.5 : 0.0,
        duration: Duration(
          milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 300,
        ),
        curve: ease,
        child: child,
      ),
      child: Mark(I.chevron_down, color: muted, size: 17),
    );
  }
}

/// Keep scrolling local to the list. A second pass accounts for variable row
/// heights that were estimated before the last messages entered the viewport.
class ChatViewport extends StatefulWidget {
  const ChatViewport(this.controller, {required this.child, super.key});
  final ScrollController controller;
  final Widget child;
  @override
  State<ChatViewport> createState() => _ChatViewportState();
}

class _ChatViewportState extends State<ChatViewport> {
  bool visible = false, returning = false;
  int generation = 0;
  void measure() {
    final c = widget.controller;
    if (!mounted || !c.hasClients || !c.position.hasContentDimensions) return;
    final after = c.position.extentAfter;
    final next =
        !returning &&
        after >
            (visible
                ? 76
                : min(260, c.position.viewportDimension * .6).clamp(120, 260));
    if (next != visible) setState(() => visible = next);
  }

  Future<void> go() async {
    final c = widget.controller;
    if (!c.hasClients || returning) return;
    final ticket = ++generation;
    final instant = MediaQuery.disableAnimationsOf(context);
    setState(() {
      visible = false;
      returning = true;
    });
    for (int i = 0; i < 5; i++) {
      if (!mounted || ticket != generation || !c.hasClients) return;
      final p = c.position;
      if (p.extentAfter < .5) break;
      if (instant) {
        c.jumpTo(p.maxScrollExtent);
      } else {
        await c.animateTo(
          p.maxScrollExtent,
          duration: Duration(
            milliseconds: i == 0
                ? (300 + p.extentAfter / 12).round().clamp(340, 690)
                : 175,
          ),
          curve: i == 0 ? Curves.easeInOutCubic : Curves.easeOutCubic,
        );
      }
      await WidgetsBinding.instance.endOfFrame;
    }
    if (mounted && ticket == generation) {
      returning = false;
      measure();
    }
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollMetricsNotification>(
        onNotification: (n) {
          if (n.depth == 0) {
            WidgetsBinding.instance.addPostFrameCallback((_) => measure());
          }
          return false;
        },
        child: NotificationListener<ScrollNotification>(
          onNotification: (n) {
            if (n.depth == 0) {
              if (n is ScrollStartNotification && n.dragDetails != null ||
                  n is ScrollUpdateNotification && n.dragDetails != null) {
                generation++;
                returning = false;
              }
              measure();
            }
            return false;
          },
          child: Stack(
            fit: StackFit.expand,
            children: [
              widget.child,
              Positioned(
                bottom: 10,
                left: 0,
                right: 0,
                child: Center(
                  child: AnimatedSwitcher(
                    duration: Duration(
                      milliseconds: MediaQuery.disableAnimationsOf(context)
                          ? 0
                          : 260,
                    ),
                    reverseDuration: const Duration(milliseconds: 130),
                    transitionBuilder: (w, a) => FadeTransition(
                      opacity: a,
                      child: ScaleTransition(
                        scale: Tween(begin: .72, end: 1.0).animate(
                          CurvedAnimation(parent: a, curve: Curves.easeOutBack),
                        ),
                        child: w,
                      ),
                    ),
                    child: visible
                        ? DecoratedBox(
                            key: const ValueKey('jump-latest'),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  blurStyle: BlurStyle.outer,
                                  color: Colors.black.withValues(alpha: .14),
                                  blurRadius: 18,
                                  offset: const Offset(0, 5),
                                ),
                              ],
                            ),
                            child: iconTap(
                              'К последнему сообщению',
                              I.arrow_down,
                              go,
                              circle: true,
                              color: ink,
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
}
