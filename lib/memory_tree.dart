import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'memory.dart';
import 'orb.dart';
import 'typography.dart';

typedef TreeItem = ({String text, int category});
typedef Similar = bool Function(String, String);
const _icons = [
  I.memory,
  I.memory,
  I.text_quote,
  I.timer,
  I.link,
  I.habit,
  I.apps,
  I.leaf,
];
Color _tint(int i) => [
  blue,
  blue,
  accentLights[1],
  accentLights[2],
  accentLights[3],
  const Color(0xff8f9efe),
  const Color(0xff55c3ac),
  const Color(0xffec976b),
][i].withValues(alpha: 1);
Color _tone(int i) => dark.value ? _tint(i) : Color.lerp(_tint(i), ink, .43)!;

class TreeData {
  TreeData(Memory memory, this.related) : pins = memory.pins {
    for (final t in memory.facts) {
      if (t.trim().isNotEmpty && Memory.current(t)) {
        items.add((text: t, category: Memory.category(t)));
      }
    }
    for (final t in memory.conversations) {
      if (t.trim().isNotEmpty && Memory.current(t)) {
        items.add((text: t, category: 2));
      }
    }
    for (final node in items) {
      branches.putIfAbsent(node.category, () => []).add(node);
    }
  }
  final Set<String> pins;
  final Similar? related;
  final items = <TreeItem>{};
  final branches = <int, List<TreeItem>>{};
  Map<TreeItem, String> links(TreeItem node) {
    final results = <TreeItem, String>{};
    for (final other in items) {
      if (other == node) continue;
      final a = node.text, b = other.text;
      if (node.category != 2 && other.category != 2 && Memory.conflict(a, b)) {
        results[other] = 'Возможное расхождение';
      } else if (related?.call(a, b) == true) {
        results[other] = 'Близко по смыслу';
      } else if (Memory.linked(a, b)) {
        results[other] = 'Общие слова';
      }
    }
    return results;
  }
}

Future<TreeItem?> openMemoryTree(
  BuildContext context, {
  required Memory memory,
  required Similar? related,
  required OrbLook look,
  required double fraction,
}) {
  final mini = fraction < 1;
  final noMotion = MediaQuery.disableAnimationsOf(context);
  return Navigator.of(context).push(
    PageRouteBuilder<TreeItem>(
      opaque: !mini,
      transitionDuration: Duration(milliseconds: noMotion ? 0 : 360),
      reverseTransitionDuration: Duration(milliseconds: noMotion ? 0 : 235),
      transitionsBuilder: (_, a, _, child) {
        final t = CurvedAnimation(parent: a, curve: ease);
        return FadeTransition(
          opacity: t,
          child: SlideTransition(
            position: Tween(
              begin: const Offset(0, .08),
              end: Offset.zero,
            ).animate(t),
            child: child,
          ),
        );
      },
      pageBuilder: (_, _, _) => Align(
        alignment: Alignment.bottomCenter,
        child: FractionallySizedBox(
          heightFactor: fraction,
          widthFactor: 1,
          child: Material(
            clipBehavior: Clip.antiAlias,
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(mini ? 30 : 0),
            ),
            color: paper,
            child: MemoryTree(data: TreeData(memory, related), look: look),
          ),
        ),
      ),
    ),
  );
}

class MemoryTree extends StatefulWidget {
  const MemoryTree({
    super.key,
    required this.data,
    this.look = const OrbLook(),
  });
  final TreeData data;
  final OrbLook look;
  @override
  State<MemoryTree> createState() => _TreeState();
}

class _TreeState extends State<MemoryTree> {
  int? category;
  final route = <TreeItem>[];
  void back() {
    if (category == null) {
      Navigator.pop(context);
      return;
    }
    setState(() {
      if (route.isEmpty) {
        category = null;
      } else {
        route.removeLast();
      }
    });
  }

  void visit(TreeItem n) => setState(() {
    final i = route.indexOf(n);
    if (i < 0) {
      route.add(n);
    } else {
      route.removeRange(i + 1, route.length);
    }
  });
  Widget button(String icon, String label, VoidCallback handler) => Press(
    handler,
    DecoratedBox(
      decoration: BoxDecoration(shape: BoxShape.circle, color: choiceTrack),
      child: SizedBox.square(
        dimension: 46,
        child: Center(child: Mark(icon, color: ink, size: 20)),
      ),
    ),
    tip: label,
  );
  @override
  Widget build(BuildContext context) {
    final data = widget.data, focus = route.lastOrNull, id = category;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final title = focus != null
        ? 'Связи'
        : id == null
        ? 'Дерево памяти'
        : Memory.categories[id];
    final links = focus == null ? null : data.links(focus);
    return PopScope<TreeItem>(
      canPop: id == null,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) back();
      },
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                  child: Row(
                    children: [
                      if (id != null)
                        button(I.previous, 'Назад', back)
                      else
                        const SizedBox(width: 46),
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(title, style: AtlasType.title),
                        ),
                      ),
                      button(
                        I.close,
                        'Закрыть дерево',
                        () => Navigator.pop(context),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: Duration(milliseconds: reduced ? 0 : 365),
                    reverseDuration: Duration(milliseconds: reduced ? 0 : 165),
                    switchInCurve: ease,
                    transitionBuilder: (child, a) => FadeTransition(
                      opacity: a,
                      child: ScaleTransition(
                        scale: Tween(begin: .96, end: 1.0).animate(a),
                        child: child,
                      ),
                    ),
                    child: id == null
                        ? _overview(data, reduced)
                        : _branch(id, focus, links),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _overview(TreeData data, bool reduced) {
    final groups = data.branches.keys.toList()..sort();
    final count = data.items.length;
    if (count == 0) {
      return Center(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox.square(dimension: 90, child: Orb(look: widget.look)),
                const SizedBox(height: 18),
                const Text('Пока нет ветвей', style: AtlasType.title),
                const SizedBox(height: 8),
                Text(
                  'Добавьте запись в память или скажите Атласу «Запомни…»',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: muted, height: 1.45),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return Column(
      children: [
        Text('Выберите ветвь', style: TextStyle(color: muted, fontSize: 14)),
        Expanded(
          child: LayoutBuilder(
            builder: (context, b) {
              final n = groups.length;
              final w = b.maxWidth;
              final rows = (n - 1) ~/ 2;
              final h = math.max(
                math.min(b.maxHeight, 380.0 + rows * 115),
                310.0 + rows * 108,
              );
              final root = Offset(w / 2, h - 86);
              final top = math.max(
                66.0,
                root.dy - math.min(540.0, 170 + ((n - 1) ~/ 2) * 146.0),
              );
              final points = <Offset>[
                for (var i = 0; i < n; i++)
                  if (n.isOdd && i == 0)
                    Offset(w / 2, top)
                  else
                    Offset(
                      w * ((i - n % 2).isEven ? 0.231 : .769),
                      top +
                          (root.dy - top) *
                              ((i - n % 2) ~/ 2 + (n.isOdd ? 0.58 : 0)) /
                              (n ~/ 2 + (n.isOdd ? 0.37 : 0)),
                    ),
              ];
              return Center(
                child: SingleChildScrollView(
                  child: SizedBox(
                    width: w,
                    height: h,
                    child: TweenAnimationBuilder<double>(
                      duration: Duration(milliseconds: reduced ? 0 : 900),
                      curve: Curves.easeOutCubic,
                      tween: Tween(begin: 0, end: 1),
                      builder: (_, v, _) => Stack(
                        children: [
                          Positioned.fill(
                            child: RepaintBoundary(
                              child: CustomPaint(
                                painter: _Boughs(root, points, groups, v),
                              ),
                            ),
                          ),
                          for (final (i, id) in groups.indexed)
                            Positioned(
                              left: points[i].dx - w * .219,
                              top: points[i].dy - 36,
                              width: w * .438,
                              child: Opacity(
                                opacity: ((v - .28 - (n - 1 - i) * .042) * 3)
                                    .clamp(0, 1),
                                child: Press(
                                  () => setState(() => category = id),
                                  Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        width: 55,
                                        height: 55,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: Color.alphaBlend(
                                            _tint(id).withValues(alpha: .12),
                                            paper,
                                          ),
                                          border: Border.all(
                                            color: _tone(id)
                                                .withValues(alpha: .48),
                                          ),
                                          boxShadow: [
                                            BoxShadow(
                                              color: _tint(id)
                                                  .withValues(alpha: .16),
                                              blurRadius: 24,
                                            ),
                                          ],
                                        ),
                                        child: Center(
                                          child: Mark(
                                            _icons[id],
                                            color: _tone(id),
                                            size: 25,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 5,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: paper,
                                            borderRadius: BorderRadius.circular(
                                              12,
                                            ),
                                          ),
                                          child: Text.rich(
                                            TextSpan(
                                              text: Memory.categories[id],
                                              children: [
                                                TextSpan(
                                                  text:
                                                      '  ${data.branches[id]!.length}',
                                                  style: TextStyle(
                                                    color: _tone(id),
                                                  ),
                                                ),
                                              ],
                                            ),
                                            style: TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w600,
                                              color: ink,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  tip: Memory.categories[id],
                                ),
                              ),
                            ),
                          Positioned(
                            left: root.dx - 46,
                            top: root.dy - 46,
                            width: 92,
                            height: 92,
                            child: Orb(look: widget.look),
                          ),
                          Positioned(
                            bottom: 12,
                            left: 12,
                            right: 12,
                            child: Center(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  '$count ${count % 100 >= 11 && count % 100 <= 14
                                      ? "записей"
                                      : count % 10 == 1
                                      ? "запись"
                                      : count % 10 >= 2 && count % 10 <= 4
                                      ? "записи"
                                      : "записей"}',
                                  style: AtlasType.section,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _branch(int id, TreeItem? focus, Map<TreeItem, String>? links) {
    final data = widget.data;
    final nodes = links?.keys.toList() ?? data.branches[id]!;
    return KeyedSubtree(
      key: ValueKey(focus ?? id),
      child: SizedBox.expand(
        child: EdgeFade(
          SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 35),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (focus != null) ...[
                  Container(
                    decoration: surfaceStyle(
                      24,
                      _tone(focus.category).withValues(alpha: .12),
                    ),
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          Memory.categories[focus.category],
                          style: TextStyle(
                            color: _tone(focus.category),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 9),
                        Text(
                          focus.text,
                          style: const TextStyle(fontSize: 17, height: 1.45),
                        ),
                        const SizedBox(height: 14),
                        Press(
                          () => Navigator.pop(context, focus),
                          Container(
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: choiceTrack,
                              borderRadius: BorderRadius.circular(28),
                            ),
                            child: Text(
                              'Открыть в памяти',
                              style: TextStyle(
                                color: blue,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(0, 24, 0, 10),
                    child: Text(
                      nodes.isEmpty ? 'Связей пока нет' : 'Связанные записи',
                      style: AtlasType.section,
                    ),
                  ),
                ],
                for (final (i, node) in nodes.indexed)
                  CustomPaint(
                    painter: _Fork(_tone(node.category), i == nodes.length - 1),
                    child: Padding(
                      padding: const EdgeInsets.only(left: 34, bottom: 12),
                      child: Press(
                        () => visit(node),
                        Container(
                          padding: const EdgeInsets.all(15),
                          decoration: surfaceStyle(20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  if (node.category != 2 &&
                                      data.pins.contains(node.text))
                                    Padding(
                                      padding: const EdgeInsets.only(right: 6),
                                      child: Mark(I.pin, color: blue, size: 14),
                                    ),
                                  Expanded(
                                    child: Text(
                                      links == null
                                          ? Memory.categories[node.category]
                                          : '${Memory.categories[node.category]} · ${links[node]}',
                                      style: TextStyle(
                                        color: _tone(node.category),
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  Mark(I.forward, color: muted, size: 16),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                node.text,
                                maxLines: 4,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: ink,
                                  fontSize: 15,
                                  height: 1.4,
                                ),
                              ),
                            ],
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
    );
  }
}

class _Fork extends CustomPainter {
  const _Fork(this.tint, this.last);
  final Color tint;
  final bool last;
  @override
  void paint(Canvas c, Size size) {
    final y = (size.height - 12) / 2;
    final p = Paint()
      ..color = tint.withValues(alpha: .5)
      ..strokeWidth = 1.4
      ..style = PaintingStyle.stroke;
    c.drawPath(
      Path()
        ..moveTo(9, 0)
        ..lineTo(9, y - 15)
        ..quadraticBezierTo(9, y, 24, y)
        ..lineTo(35, y),
      p,
    );
    if (!last) c.drawLine(Offset(9, y - 15), Offset(9, size.height), p);
    c.drawCircle(
      Offset(9, y - 15),
      4,
      p
        ..color = tint
        ..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(_Fork old) => old.tint != tint || old.last != last;
}

class _Boughs extends CustomPainter {
  const _Boughs(this.root, this.points, this.groups, this.progress);
  final Offset root;
  final List<Offset> points;
  final List<int> groups;
  final double progress;
  @override
  void paint(Canvas c, Size s) {
    final dot = Paint()..color = muted.withValues(alpha: .15);
    for (double x = root.dx % 22; x < s.width; x += 22) {
      for (double y = 14; y < s.height; y += 22) {
        c.drawCircle(Offset(x, y), .85, dot);
      }
    }
    for (final (i, end) in points.indexed) {
      final color = _tint(groups[i]);
      final dx = end.dx - root.dx, dy = root.dy - end.dy;
      final path = Path()
        ..moveTo(root.dx, root.dy)
        ..cubicTo(
          root.dx + dx * .13,
          root.dy - dy * .68,
          root.dx + dx * .04,
          end.dy + dy * .16,
          end.dx,
          end.dy - 8,
        );
      final metric = path.computeMetrics().first;
      final segment = metric.extractPath(0, metric.length * progress);
      final line = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..shader = LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [blue.withValues(alpha: .55), color.withValues(alpha: .86)],
        ).createShader(Rect.fromLTWH(0, end.dy, s.width, dy));
      c.drawPath(segment, line..strokeWidth = 1.8);
      for (final f in [.34, .6, .82]) {
        if (f > progress) continue;
        final pos = metric.getTangentForOffset(metric.length * f)!.position;
        c.drawCircle(pos, 5, Paint()..color = color.withValues(alpha: .16));
        c.drawCircle(pos, 2.3, Paint()..color = color);
      }
    }
  }

  @override
  bool shouldRepaint(_Boughs old) => true;
}
