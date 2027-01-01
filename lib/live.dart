import 'answer.dart';

import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'orb.dart';

enum Phase { idle, listening, thinking, speaking, working, failed }

class Pulse extends StatefulWidget {
  const Pulse(
    this.phase,
    this.level,
    this.tap,
    this.hold, {
    super.key,
    this.compact = false,
    this.look = const OrbLook(),
  });
  final OrbLook look;
  final Phase phase;
  final double level;
  final VoidCallback tap, hold;
  final bool compact;
  @override
  State<Pulse> createState() => _PulseState();
}

class _PulseState extends State<Pulse> with SingleTickerProviderStateMixin {
  late final cycle = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1700),
  );
  void sync() {
    if (!TickerMode.valuesOf(context).enabled ||
        MediaQuery.disableAnimationsOf(context) ||
        widget.phase == Phase.idle) {
      cycle.stop();
    } else if (!cycle.isAnimating) {
      cycle.repeat();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    sync();
  }

  @override
  void didUpdateWidget(Pulse old) {
    super.didUpdateWidget(old);
    sync();
  }

  @override
  void dispose() {
    cycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    final state = widget.phase;
    final caption = switch (state) {
      Phase.idle => 'Голосовой ввод',
      Phase.thinking => 'Обрабатываю запрос',
      Phase.working => 'Выполняю действие',
      Phase.failed => 'Не удалось выполнить',
      Phase.speaking => 'Перебить ответ',
      Phase.listening => 'Закончить запись',
    };
    return Semantics(
      label: caption,
      button: true,
      hint: 'Удерживайте для голосового диалога',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.tap,
        onLongPress: widget.hold,
        child: TweenAnimationBuilder<double>(
          tween: Tween(
            end: state == Phase.listening
                ? .36 + .64 * widget.level
                : state == Phase.working
                ? 0.72
                : state == Phase.failed
                ? 0.24
                : state == Phase.speaking
                ? .92
                : 0.0,
          ),
          duration: Duration(milliseconds: reduced ? 0 : 185),
          curve: Curves.easeOut,
          builder: (_, power, _) => AnimatedBuilder(
            animation: cycle,
            builder: (_, _) {
              final p = reduced ? 0.0 : cycle.value * 2 * math.pi;
              final speaking = state == Phase.speaking;
              final strength = speaking
                  ? power *
                        (.84 + .10 * math.sin(3 * p) + .06 * math.cos(7 * p))
                  : power;
              return Stack(
                fit: StackFit.expand,
                children: [
                  if (state == Phase.failed)
                    Center(
                      child: FractionallySizedBox(
                        widthFactor: .88,
                        heightFactor: .88,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              width: 2.5,
                              color: Colors.redAccent.withValues(
                                alpha: .62 + .28 * math.sin(p),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (state == Phase.working)
                    CustomPaint(painter: _Rings(-p * 2, widget.compact)),
                  if (state == Phase.thinking) ...[
                    CustomPaint(painter: _Rings(p, widget.compact)),
                    CustomPaint(painter: _Rings(-p * 2, widget.compact)),
                  ],
                  if (widget.compact && power < .001 && state == Phase.idle)
                    widget.look.apply(
                      CustomPaint(
                        painter: Field(
                          const AlwaysStoppedAnimation(0.0),
                          look: widget.look,
                          shape: widget.look.shape,
                          intensity: widget.look.intensity,
                        ),
                      ),
                    )
                  else
                    Orb(
                      look: widget.look,
                      flow: p,
                      energy: strength * (.32 + .68 * widget.look.intensity),
                      speaking: speaking,
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Rings extends CustomPainter {
  _Rings(this.p, this.small);
  final double p;
  final bool small;
  @override
  bool shouldRepaint(_Rings old) => old.p != p || old.small != small;
  @override
  void paint(Canvas c, Size s) {
    final r = s.shortestSide * .44;
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = small ? 1.7 : 2
      ..strokeCap = StrokeCap.round;
    for (int i = 0; i < 2; i++) {
      pen.color = i == 0 ? blue : accentGlow;
      c.drawArc(
        Rect.fromCircle(center: s.center(Offset.zero), radius: r),
        p + math.pi * i,
        1.56 + .64 * math.sin(p),
        false,
        pen,
      );
    }
  }
}

class WordAnswer extends StatefulWidget {
  const WordAnswer(
    this.text,
    this.style, {
    required this.onStep,
    this.interval = 24,
    this.budget,
    this.byWord = false,
    this.done,
    this.start = 0,
    super.key,
  });
  final String text;
  final TextStyle style;
  final VoidCallback onStep;
  final int interval;
  final int? budget;
  final bool byWord;
  final VoidCallback? done;
  final int start;
  @override
  State<WordAnswer> createState() => _WordAnswerState();
}

class _WordAnswerState extends State<WordAnswer> {
  Timer? timer;
  int end = 0;
  @override
  void initState() {
    super.initState();
    final stops = <int>[if (widget.start > 0) widget.start];
    var offset = 0;
    final display = previewText(widget.text);
    final units = widget.byWord
        ? RegExp(r'\s*\S+|\s+$').allMatches(display).map((m) => m[0]!)
        : display.characters;
    for (final cluster in units) {
      offset += cluster.length;
      if (offset > widget.start) stops.add(offset);
    }
    if (stops.length < 2) {
      end = widget.text.length;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.done?.call();
      });
      return;
    }
    end = stops.first;
    final period = Duration(milliseconds: widget.interval);
    final ticks = math.min(
      stops.length - 1,
      math.max(
        1,
        (widget.budget ?? (widget.byWord ? 1600 : 3000)) ~/ widget.interval,
      ),
    );
    timer = Timer.periodic(period, (t) {
      final i = math.min(
        stops.length - 1,
        (t.tick * (stops.length - 1) / ticks).floor(),
      );
      setState(() => end = stops[i]);
      widget.onStep();
      if (i == stops.length - 1) {
        t.cancel();
        end = widget.text.length;
        widget.done?.call();
      }
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => end >= widget.text.length
      ? Answer(widget.text, selectable: true, style: widget.style)
      : GestureDetector(
          onTap: () {
            timer?.cancel();
            setState(() => end = widget.text.length);
            widget.onStep();
            widget.done?.call();
          },
          child: Answer(
            widget.text,
            visible: end,
            selectable: false,
            style: widget.style,
          ),
        );
}

class Tilt extends StatefulWidget {
  const Tilt(this.child, {super.key});
  final Widget child;
  @override
  State<Tilt> createState() => _TiltState();
}

class _TiltState extends State<Tilt> {
  StreamSubscription<dynamic>? sub;
  Offset offset = Offset.zero;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!Platform.isAndroid || MediaQuery.disableAnimationsOf(context)) {
      sub?.cancel();
      sub = null;
      offset = Offset.zero;
      return;
    }
    sub ??= const EventChannel('atlas/tilt')
        .receiveBroadcastStream()
        .listen((v) {
          if (mounted && v is List) {
            setState(
              () => offset = Offset(
                (v[0] as num).toDouble(),
                (v[1] as num).toDouble(),
              ),
            );
          }
        }, onError: (_) {});
  }

  @override
  void dispose() {
    sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<Offset>(
    tween: Tween(begin: Offset.zero, end: offset),
    duration: const Duration(milliseconds: 170),
    curve: Curves.easeOut,
    child: widget.child,
    builder: (_, v, w) => Transform.translate(offset: v, child: w),
  );
}

class ChatPhoto extends StatelessWidget {
  const ChatPhoto(this.bytes, {super.key});
  final Uint8List bytes;
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Открыть фото',
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        final gate = context.findAncestorStateOfType<_MotionGateState>();
        Navigator.of(context).push(
          PageRouteBuilder<void>(
            opaque: false,
            barrierColor: Colors.transparent,
            transitionDuration: Duration(
              milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 430,
            ),
            reverseTransitionDuration: Duration(
              milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 270,
            ),
            transitionsBuilder: (_, a, b, c) =>
                FadeTransition(opacity: a, child: c),
            pageBuilder: (_, a, b) => _Viewer(bytes, a, gate),
          ),
        );
      },
      child: Hero(
        tag: bytes,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.memory(
            bytes,
            height: 150,
            width: 220,
            fit: BoxFit.cover,
          ),
        ),
      ),
    ),
  );
}

class _Viewer extends StatefulWidget {
  const _Viewer(this.bytes, this.transition, this.gate);
  final Animation<double> transition;
  final _MotionGateState? gate;
  final Uint8List bytes;
  @override
  State<_Viewer> createState() => _ViewerState();
}

class _ViewerState extends State<_Viewer> with SingleTickerProviderStateMixin {
  final view = TransformationController();
  late final zoom = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 265),
  );
  Matrix4Tween? tween;
  double drag = 0;
  bool dragging = false;
  bool controls = true;
  Offset? tap;
  void animate(Matrix4 target) {
    tween = Matrix4Tween(begin: view.value.clone(), end: target);
    if (MediaQuery.disableAnimationsOf(context)) {
      view.value = target;
    } else {
      zoom.forward(from: 0);
    }
  }

  @override
  void initState() {
    super.initState();
    widget.transition.addStatusListener(trackCover);
    trackCover(widget.transition.status);
    zoom.addListener(
      () => view.value = tween!.transform(
        Curves.easeOutCubic.transform(zoom.value),
      ),
    );
  }

  void trackCover(AnimationStatus status) {
    widget.gate?.cover(status == AnimationStatus.completed && drag == 0);
  }

  @override
  void dispose() {
    widget.transition.removeStatusListener(trackCover);
    widget.gate?.cover(false);
    zoom.dispose();
    view.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.black.withValues(alpha: 1 - (drag.abs() / 470).clamp(0, .7)),
    child: Stack(
      fit: StackFit.expand,
      children: [
        Listener(
          onPointerDown: (d) {
            if (tap == null && view.value.getMaxScaleOnAxis() <= 1.01) {
              tap = d.position;
            } else {
              widget.gate?.cover(widget.transition.isCompleted);
              tap = null;
              setState(() {
                drag = 0;
                dragging = false;
              });
            }
          },
          onPointerMove: (d) {
            if (tap == null) return;
            final delta = d.position - tap!;
            if (delta.dy.abs() > delta.dx.abs() && delta.dy.abs() > 6) {
              widget.gate?.cover(false);
              setState(() {
                dragging = true;
                drag = delta.dy;
              });
            }
          },
          onPointerCancel: (_) {
            widget.gate?.cover(widget.transition.isCompleted);
            tap = null;
            setState(() {
              dragging = false;
              drag = 0;
            });
          },
          onPointerUp: (_) {
            tap = null;
            if (drag.abs() > 105) {
              Navigator.pop(context);
              return;
            }
            widget.gate?.cover(widget.transition.isCompleted);
            setState(() {
              dragging = false;
              drag = 0;
            });
          },
          child: AnimatedContainer(
            duration: dragging || MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 330),
            curve: Curves.easeOutBack,
            alignment: Alignment.center,
            transformAlignment: Alignment.center,
            transform: Matrix4.translationValues(0, drag, 0)
              ..scaleByDouble(
                1 - (drag.abs() / 1300).clamp(0, .18),
                1 - (drag.abs() / 1300).clamp(0, .18),
                1,
                1,
              ),
            child: SizedBox.expand(
              child: GestureDetector(
                onTap: () => setState(() => controls = !controls),
                onDoubleTapDown: (d) {
                  final p = d.localPosition;
                  final target = view.value.getMaxScaleOnAxis() > 1.01
                      ? Matrix4.identity()
                      : (Matrix4.identity()
                          ..translateByDouble(-p.dx * 1.5, -p.dy * 1.5, 0, 1)
                          ..scaleByDouble(2.5, 2.5, 1, 1));
                  animate(target);
                },
                onDoubleTap: () {},
                child: InteractiveViewer(
                  transformationController: view,
                  maxScale: 6,
                  onInteractionStart: (_) => zoom.stop(),
                  child: Hero(
                    tag: widget.bytes,
                    child: Image.memory(widget.bytes, fit: BoxFit.contain),
                  ),
                ),
              ),
            ),
          ),
        ),
        if (controls)
          SafeArea(
            child: Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 24),
                child: ValueListenableBuilder<Matrix4>(
                  valueListenable: view,
                  builder: (_, transform, child) => Press(
                    () => animate(Matrix4.identity()),
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(26),
                        border: Border.all(color: Colors.white24),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 10,
                      ),
                      child: Text(
                        '${(100 * transform.getMaxScaleOnAxis()).round()} %',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        if (controls)
          SafeArea(
            child: Align(
              alignment: Alignment.topRight,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Semantics(
                  label: 'Закрыть фото',
                  button: true,
                  child: Press(
                    () => Navigator.of(context).pop(),
                    Container(
                      width: 46,
                      height: 46,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.black54,
                      ),
                      child: const Mark(I.close, color: Colors.white, size: 24),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

// Measure the final header position after layout, including system insets and text scaling.
class OrbFlight extends FlowDelegate {
  OrbFlight(this.head, this.start, this.ratio, this.progress);
  final GlobalKey head;
  final Offset start;
  final double ratio, progress;
  @override
  void paintChildren(FlowPaintingContext context) {
    final box = head.currentContext?.findRenderObject() as RenderBox?;
    final center = context.size.center(Offset.zero);
    final delta = box == null || progress >= 1
        ? Offset.zero
        : (box.globalToLocal(start) - center) * (1 - progress);
    final scale = 1 + (ratio - 1) * (1 - progress);
    context.paintChild(
      0,
      transform: Matrix4.identity()
        ..translateByDouble(delta.dx + center.dx, delta.dy + center.dy, 0, 1)
        ..scaleByDouble(scale, scale, 1, 1)
        ..translateByDouble(-center.dx, -center.dy, 0, 1),
    );
  }

  @override
  bool shouldRepaint(OrbFlight old) =>
      old.progress != progress || old.start != start || old.ratio != ratio;
}

class MotionGate extends StatefulWidget {
  const MotionGate({super.key, required this.covered, required this.child});
  final bool covered;
  final Widget child;
  @override
  State<MotionGate> createState() => _MotionGateState();
}

class _MotionGateState extends State<MotionGate> {
  bool photo = false;
  void cover(bool value) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && photo != value) setState(() => photo = value);
    });
  }

  @override
  Widget build(BuildContext context) =>
      TickerMode(enabled: !widget.covered && !photo, child: widget.child);
}
