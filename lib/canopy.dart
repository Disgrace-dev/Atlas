part of 'memory_tree.dart';

class TreeStyle {
  TreeStyle(Personal p)
    : glow = p.fraction('treeGlow', .5),
      density = p.fraction('treeDensity', .55),
      speed = p.fraction('treeSpeed', .45),
      shape = p.index('treeShape'),
      tint = p.index('treeColor', 0, 5);
  final double glow, density, speed;
  final int shape, tint;
  Color color(int i) => tint == 0
      ? _tone(i)
      : tint == 1
      ? blue
      : (dark.value ? accentLights : accentFills)[tint - 1];
  Path path(Offset a, Offset b) {
    final p = Path()..moveTo(a.dx, a.dy);
    if (shape == 1) return p..lineTo(b.dx, b.dy);
    if (shape == 2) {
      return p
        ..lineTo(a.dx, b.dy)
        ..lineTo(b.dx, b.dy);
    }
    return p..cubicTo(
      a.dx,
      a.dy + (b.dy - a.dy) * .7,
      a.dx + (b.dx - a.dx) * .45,
      b.dy,
      b.dx,
      b.dy,
    );
  }
}

class Canopy extends StatefulWidget {
  const Canopy({
    super.key,
    required this.data,
    required this.style,
    required this.sources,
    required this.editable,
    required this.onSelect,
    required this.link,
    required this.look,
  });
  final TreeData data;
  final TreeStyle style;
  final Set<String> sources;
  final bool editable;
  final ValueChanged<TreeItem> onSelect;
  final void Function(TreeItem, TreeItem) link;
  final OrbLook look;
  @override
  State<Canopy> createState() => _MapState();
}

class _MapState extends State<Canopy> with TickerProviderStateMixin {
  final camera = TransformationController();
  late final flight = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 570),
  );
  late final pulse = AnimationController(
    vsync: this,
    duration: Duration(
      milliseconds: (5600 - 4300 * widget.style.speed).round(),
    ),
  );
  Animation<Matrix4>? move;
  TreeItem? selected;
  late final data = widget.data;
  late final sorted = data.items.toList()
    ..sort((a, b) {
      final cat = a.category.compareTo(b.category);
      if (cat != 0) return cat;
      return (data.topic(a) ?? '').compareTo(data.topic(b) ?? '');
    });
  late final sources = sorted
      .where((n) => widget.sources.contains(data.ids[n]))
      .toSet();
  bool started = false;
  int sourceIndex = 0;
  void nextSource() {
    sourceIndex = (sourceIndex + 1) % sources.length;
    setState(() => selected = null);
    fly(positions[sources.elementAt(sourceIndex)]!, 1.18);
  }

  Size view = Size.zero;
  final positions = <TreeItem, Offset>{};
  double width = 0;
  double height = 0;
  double get card => width * .41;
  @override
  void initState() {
    super.initState();
    flight.addListener(() {
      if (move != null) camera.value = move!.value;
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context) ||
        widget.style.speed == 0 ||
        !TickerMode.valuesOf(context).enabled) {
      pulse.stop();
    } else if (!pulse.isAnimating) {
      pulse.repeat();
    }
  }

  @override
  void dispose() {
    flight.dispose();
    pulse.dispose();
    camera.dispose();
    super.dispose();
  }

  void fly(Offset pos, double zoom) {
    final target = Matrix4.identity()
      ..translateByDouble(
        view.width / 2 - pos.dx * zoom,
        view.height * .43 - pos.dy * zoom,
        0,
        1,
      )
      ..scaleByDouble(zoom, zoom, 1, 1);
    flight.stop();
    if (MediaQuery.disableAnimationsOf(context)) {
      camera.value = target;
      return;
    }
    move = Matrix4Tween(
      begin: camera.value,
      end: target,
    ).animate(flight.drive(CurveTween(curve: ease)));
    flight.forward(from: 0);
  }

  void pick(TreeItem n) {
    if (selected == n) {
      widget.onSelect(n);
      return;
    }
    setState(() => selected = n);
    fly(positions[n]!, 1.24);
  }

  Widget tileFor(TreeItem n, bool active, bool chosen) {
    final color = widget.style.color(n.category);
    final topic = data.topic(n);
    final label = topic ?? Memory.categories[n.category];
    Widget cardBody(bool over) => AnimatedContainer(
      duration: const Duration(milliseconds: 230),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        color: Color.alphaBlend(
          color.withValues(alpha: over || chosen ? 0.2 : .055),
          tile,
        ),
        border: Border.all(
          color: color.withValues(alpha: chosen || over ? 1 : .42),
          width: chosen || over ? 1.7 : .8,
        ),
        boxShadow: active
            ? [
                BoxShadow(
                  color: color.withValues(alpha: .38 * widget.style.glow),
                  blurRadius: 15,
                ),
              ]
            : [],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            children: [
              Mark(_icons[n.category], color: color, size: 14),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Flexible(
            child: Text(
              n.text.replaceFirst(RegExp(r'^\d{4}-\d\d-\d\d \d\d:\d\d · '), ''),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: ink, height: 1.2, fontSize: 13),
            ),
          ),
        ],
      ),
    );
    Widget item(bool over) =>
        GestureDetector(onTap: () => pick(n), child: cardBody(over));
    if (!widget.editable) return item(false);
    return DragTarget<TreeItem>(
      onWillAcceptWithDetails: (v) => v.data != n,
      onAcceptWithDetails: (v) {
        widget.link(v.data, n);
        setState(() => selected = n);
      },
      builder: (_, c, _) => LongPressDraggable<TreeItem>(
        data: n,
        feedback: Material(
          color: Colors.transparent,
          child: SizedBox(width: card, height: 98, child: cardBody(true)),
        ),
        childWhenDragging: Opacity(opacity: .3, child: cardBody(false)),
        child: item(c.isNotEmpty),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final n = selected;
    final linked = n == null ? sources : data.links(n).keys.toSet();
    final lit = <TreeItem>{...linked, ?n};
    return LayoutBuilder(
      builder: (c, b) {
        view = b.biggest;
        width = math.max(view.width, 320);
        final h = math.max(
          99.0,
          MediaQuery.textScalerOf(c).scale(13) * 5.8 + 24,
        );
        positions.clear();
        for (final (i, e) in sorted.indexed) {
          positions[e] = Offset(
            width * (i.isEven ? 0.245 : .755),
            126 + (i ~/ 2) * (h + 26) + (i.isEven ? 0 : 28),
          );
        }
        height = math.max(
          view.height,
          220 + ((sorted.length + 1) ~/ 2) * (h + 26),
        );
        if (!started) {
          started = true;
          if (sources.isNotEmpty) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) fly(positions[sources.first]!, 1.18);
            });
          }
        }
        return Stack(
          children: [
            Positioned.fill(
              child: InteractiveViewer(
                transformationController: camera,
                constrained: false,
                minScale: .42,
                maxScale: 2.6,
                boundaryMargin: const EdgeInsets.all(double.infinity),
                onInteractionStart: (_) => flight.stop(),
                child: SizedBox(
                  width: width,
                  height: height,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: RepaintBoundary(
                          child: CustomPaint(
                            painter: _Nerves(
                              positions,
                              lit,
                              widget.style,
                              pulse,
                              n,
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        top: 0,
                        left: width / 2 - 38,
                        child: GestureDetector(
                          onTap: () {
                            setState(() => selected = null);
                            fly(Offset(width / 2, view.height * .43), 1);
                          },
                          child: AnimatedScale(
                            duration: const Duration(milliseconds: 340),
                            curve: ease,
                            scale: n == null ? 1 : 1.17,
                            child: SizedBox.square(
                              dimension: 76,
                              child: Orb(
                                look: widget.look,
                                energy: n == null ? 0.12 : .95,
                              ),
                            ),
                          ),
                        ),
                      ),
                      for (final e in sorted)
                        Positioned(
                          left: positions[e]!.dx - card / 2,
                          top: positions[e]!.dy - h / 2,
                          width: card,
                          height: h,
                          child: AnimatedOpacity(
                            duration: const Duration(milliseconds: 260),
                            opacity: lit.isEmpty || lit.contains(e) ? 1 : .26,
                            child: tileFor(
                              e,
                              lit.contains(e),
                              e == n || sources.contains(e),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: 10,
              left: 12,
              right: 12,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: surfaceStyle(23),
                child: Row(
                  children: [
                    Press(
                      () {
                        setState(() => selected = null);
                        fly(Offset(width / 2, view.height * .43), 1);
                      },
                      Center(child: Mark(I.refresh, color: blue, size: 19)),
                      tip: 'Вернуть масштаб',
                    ),
                    Expanded(
                      child: Text(
                        n == null
                            ? (sources.isNotEmpty
                                  ? 'В контексте ответа · ${sources.length}'
                                  : widget.editable
                                  ? 'Удерживайте и перетащите запись на другую'
                                  : 'Выберите запись')
                            : 'Связей · ${linked.length}',
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13, color: ink),
                      ),
                    ),
                    if (sources.length > 1)
                      Press(
                        nextSource,
                        Center(child: Mark(I.forward, color: blue, size: 18)),
                        tip: 'Следующий источник',
                      ),
                    if (n != null)
                      Press(
                        () => widget.onSelect(n),
                        Center(
                          child: Text(
                            'Открыть',
                            style: TextStyle(
                              color: blue,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      )
                    else if (sources.isNotEmpty)
                      Press(
                        () => widget.onSelect(sources.elementAt(sourceIndex)),
                        Center(child: Mark(I.eye, color: blue, size: 18)),
                        tip: 'Показать источник',
                      ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _Nerves extends CustomPainter {
  _Nerves(this.points, this.lit, this.style, this.clock, this.selected)
    : super(repaint: clock);
  final Map<TreeItem, Offset> points;
  final Set<TreeItem> lit;
  final TreeStyle style;
  final Animation<double> clock;
  final TreeItem? selected;
  @override
  void paint(Canvas c, Size s) {
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.55
      ..strokeCap = StrokeCap.round;
    final mid = s.width / 2;
    c.drawLine(
      Offset(mid, 38),
      Offset(mid, s.height - 118),
      line..color = blue.withValues(alpha: .35),
    );
    for (final e in points.entries) {
      final pos = e.value;
      final focus = lit.isEmpty || lit.contains(e.key);
      final col = style
          .color(e.key.category)
          .withValues(alpha: focus ? 0.91 : .18);
      final path = style.path(Offset(mid, pos.dy - 46), pos);
      c.drawPath(path, line..color = col);
      final sel = points[selected];
      if (sel != null && focus && selected != e.key) {
        final a = Offset(mid, sel.dy - 46), b = Offset(mid, pos.dy - 46);
        c.drawLine(a, b, line..color = col);
      }
      if (focus) {
        final p = Offset(mid, pos.dy - 46);
        c.drawCircle(p, 3, Paint()..color = col);
        if (style.speed > 0) {
          final m = path.computeMetrics().first;
          final dot = m
              .getTangentForOffset(m.length * clock.value * .19)!
              .position;
          c.drawCircle(
            dot,
            6,
            Paint()..color = col.withValues(alpha: style.glow * .42),
          );
          c.drawCircle(dot, 2.2, Paint()..color = col);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_Nerves old) => true;
}

class TreeSeed extends StatefulWidget {
  const TreeSeed({super.key, required this.look, required this.onTap});
  final OrbLook look;
  final VoidCallback onTap;
  @override
  State<TreeSeed> createState() => _SeedState();
}

class _SeedState extends State<TreeSeed> {
  bool held = false;
  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: widget.onTap,
    onTapDown: (_) => setState(() => held = true),
    onTapUp: (_) => setState(() => held = false),
    onTapCancel: () => setState(() => held = false),
    child: AnimatedScale(
      duration: Duration(
        milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 340,
      ),
      curve: bounce,
      scale: held ? 1.25 : 1,
      child: Orb(look: widget.look, energy: held ? 1 : .2),
    ),
  );
}

class TreeSample extends StatelessWidget {
  const TreeSample({super.key, required this.style, required this.look});
  final TreeStyle style;
  final OrbLook look;
  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _Sky(style),
    child: LayoutBuilder(
      builder: (_, b) {
        final w = b.maxWidth, h = b.maxHeight;
        final pts = [
          Offset(w * .25, h * .30),
          Offset(w * .75, h * .30),
          Offset(w * .5, h * .20),
        ];
        return Stack(
          children: [
            Positioned.fill(
              child: PulseTrails(
                style: style,
                paths: [
                  for (final (i, pt) in pts.indexed)
                    (
                      style.path(Offset(w * .5, h * .8), pt),
                      style.color(i + 1),
                    ),
                ],
                lines: true,
              ),
            ),
            for (final (i, pt) in pts.indexed)
              Positioned(
                left: pt.dx - 16,
                top: pt.dy - 16,
                child: Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: tile,
                    border: Border.all(color: style.color(i + 1)),
                    boxShadow: [
                      BoxShadow(
                        blurRadius: style.glow * 18,
                        color: style.color(i + 1).withValues(alpha: .38),
                      ),
                    ],
                  ),
                  width: 32,
                  height: 32,
                  child: Center(
                    child: Mark(
                      _icons[i + 1],
                      color: style.color(i + 1),
                      size: 16,
                    ),
                  ),
                ),
              ),
            Positioned(
              left: w / 2 - 30,
              top: h * .8 - 30,
              width: 60,
              height: 60,
              child: Orb(look: look),
            ),
          ],
        );
      },
    ),
  );
}

class PulseTrails extends StatefulWidget {
  const PulseTrails({
    super.key,
    required this.paths,
    required this.style,
    this.lines = false,
  });
  final List<(Path, Color)> paths;
  final TreeStyle style;
  final bool lines;
  @override
  State<PulseTrails> createState() => _TrailsState();
}

class _TrailsState extends State<PulseTrails>
    with SingleTickerProviderStateMixin {
  late final t = AnimationController(vsync: this);
  void sync() {
    if (widget.style.speed == 0 ||
        MediaQuery.disableAnimationsOf(context) ||
        !TickerMode.valuesOf(context).enabled) {
      t.stop();
      return;
    }
    t.repeat(
      period: Duration(
        milliseconds: (5600 - 4300 * widget.style.speed).round(),
      ),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    sync();
  }

  @override
  void didUpdateWidget(PulseTrails old) {
    super.didUpdateWidget(old);
    if (old.style.speed != widget.style.speed) sync();
  }

  @override
  void dispose() {
    t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: RepaintBoundary(child: CustomPaint(painter: _PulsePaint(widget, t))),
  );
}

class _PulsePaint extends CustomPainter {
  _PulsePaint(this.w, this.t) : super(repaint: t);
  final PulseTrails w;
  final Animation<double> t;
  late final metrics = [for (final e in w.paths) e.$1.computeMetrics().first];
  @override
  void paint(Canvas c, Size s) {
    for (final (i, (path, col)) in w.paths.indexed) {
      if (w.lines) {
        c.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..color = col
            ..strokeWidth = 1.7,
        );
      }
      if (w.style.speed == 0) continue;
      final m = metrics[i], f = (t.value + i * .21) % 1;
      final pos = m.getTangentForOffset(m.length * f)!.position;
      c.drawCircle(
        pos,
        3 + w.style.glow * 7,
        Paint()..color = col.withValues(alpha: w.style.glow * .3),
      );
      c.drawCircle(pos, 2.2, Paint()..color = col);
    }
  }

  @override
  bool shouldRepaint(_PulsePaint old) => true;
}

class MemorySpark extends CustomPainter {
  final Offset from, to;
  final double t;
  final bool revised;
  final Color color;
  const MemorySpark(this.from, this.to, this.t, this.revised, this.color);
  @override
  void paint(Canvas c, Size size) {
    final center = Offset(from.dx + (to.dx - from.dx) * .85, from.dy - 60);
    for (int j = 0; j < (revised ? 2 : 1); j++) {
      for (int i = 10; i >= 0; i--) {
        final u = Curves.easeInOut.transform(
          ((t - i * .012) / .85).clamp(0, 1),
        );
        final p =
            from * ((1 - u) * (1 - u)) +
            center * (2 * u * (1 - u)) +
            to * (u * u) +
            Offset(
              (j == 0 ? 1 : -1) * math.sin(u * math.pi) * (revised ? 22 : 0),
              0,
            );
        final f = (1 - i / 11) * math.sin(u * math.pi);
        c.drawCircle(p, 4 * f, Paint()..color = color.withValues(alpha: f));
        c.drawCircle(
          p,
          10 * f,
          Paint()..color = color.withValues(alpha: .15 * f),
        );
      }
    }
    if (t > .72) {
      final k = (t - .72) / .28;
      c.drawCircle(
        to,
        14 + 18 * k,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = color.withValues(alpha: (1 - k).clamp(0, 1)),
      );
    }
  }

  @override
  bool shouldRepaint(MemorySpark old) => old.t != t;
}
