import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'orb.dart';

enum Phase { idle, listening, thinking, speaking }

class Pulse extends StatefulWidget {
  const Pulse(
    this.phase,
    this.level,
    this.tap,
    this.hold, {
    super.key,
    this.compact = false,
  });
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
    if (MediaQuery.disableAnimationsOf(context) || widget.phase == Phase.idle) {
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
                  if (state == Phase.thinking)
                    CustomPaint(painter: _Rings(p, widget.compact)),
                  if (widget.compact && power < .001 && state == Phase.idle)
                    CustomPaint(
                      painter: Field(const AlwaysStoppedAnimation(0.0)),
                    )
                  else
                    Orb(flow: p, energy: strength, speaking: speaking),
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
      pen.color = i == 0 ? blue : const Color(0xff53ccff);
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
  const WordAnswer(this.text, this.style, {required this.onStep, super.key});
  final String text;
  final TextStyle style;
  final VoidCallback onStep;
  @override
  State<WordAnswer> createState() => _WordAnswerState();
}

class _WordAnswerState extends State<WordAnswer> {
  Timer? timer;
  int end = 0;
  @override
  void initState() {
    super.initState();
    final stops = RegExp(r'\S+\s*')
        .allMatches(widget.text)
        .map((m) => m.end)
        .toList();
    if (stops.isEmpty) {
      end = widget.text.length;
      return;
    }
    end = stops.first;
    timer = Timer.periodic(const Duration(milliseconds: 48), (t) {
      final i = math.min(
        stops.length - 1,
        t.tick * math.max(1, (stops.length / 48).ceil()),
      );
      setState(() => end = stops[i.toInt()]);
      widget.onStep();
      if (i == stops.length - 1) t.cancel();
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => end >= widget.text.length
      ? SelectableText(widget.text, style: widget.style)
      : GestureDetector(
          onTap: () {
            timer?.cancel();
            setState(() => end = widget.text.length);
            widget.onStep();
          },
          child: Text(widget.text.substring(0, end), style: widget.style),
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
    if (MediaQuery.disableAnimationsOf(context)) {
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
