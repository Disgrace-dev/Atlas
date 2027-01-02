import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'memory.dart';

import 'dart:convert';

import 'branches.dart';
import 'guard.dart';
import 'personal.dart';
import 'router.dart' as ai;
import 'orb.dart';
import 'typography.dart';

part 'canopy.dart';
part 'tree_actions.dart';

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
  TreeData(Memory memory, this.related, {Map<String, String>? draft})
    : graph = draft ?? Map.of(memory.graph),
      pins = memory.pins {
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
  final Map<String, String> graph;
  late final ids = {for (final item in items) item: memoryId(item.text)};
  String pair(TreeItem a, TreeItem b) => pairId(ids[a]!, ids[b]!);
  String? topic(TreeItem n) => graph[ids[n]];
  bool merged(TreeItem a, TreeItem b) => graph[pair(a, b)] == 'combined';
  void setEdge(TreeItem a, TreeItem b, String kind) {
    if (a == b || !items.contains(a) || !items.contains(b)) return;
    graph[pair(a, b)] = kind;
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
      final state = graph[pair(node, other)];
      if (state == 'off') continue;
      if (state == 'combined') {
        results[other] = 'Объединено';
      } else if (state == 'manual') {
        results[other] = 'Вручную';
      } else if (node.category != 2 &&
          other.category != 2 &&
          Memory.conflict(a, b)) {
        results[other] = 'Возможное расхождение';
      } else if (related?.call(a, b) == true) {
        results[other] = 'Близко по смыслу';
      } else if (Memory.linked(a, b)) {
        results[other] = 'Общие слова';
      } else if (topic(node) != null && topic(node) == topic(other)) {
        results[other] = topic(node)!;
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
  Personal? style,
  Map<String, String>? draft,
  Set<String> sources = const {},
  String apiKey = "",
  bool allowCloud = false,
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
            child: MemoryTree(
              data: TreeData(memory, related, draft: draft),
              look: look,
              style: style,
              sources: sources,
              apiKey: apiKey,
              editable: draft != null,
              allowCloud: allowCloud,
            ),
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
    this.style,
    this.sources = const {},
    this.editable = false,
    this.apiKey = "",
    this.allowCloud = false,
    this.look = const OrbLook(),
  });
  final TreeData data;
  final Personal? style;
  final Set<String> sources;
  final bool editable, allowCloud;
  final String apiKey;
  final OrbLook look;
  @override
  State<MemoryTree> createState() => _TreeState();
}

class _TreeState extends State<MemoryTree> {
  late final prefs = widget.style ?? Personal();
  late final paintStyle = TreeStyle(prefs);
  late bool mapOpen = widget.sources.isNotEmpty;
  TreeItem? fading;
  final folded = <String>{};
  bool organizing = false;
  bool loading = false;
  String status = '';
  void redraw(VoidCallback update) => setState(update);
  @override
  void initState() {
    super.initState();
    if (widget.editable && widget.data.graph['auto'] == 'on') {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) organize(automatic: true);
      });
    }
  }

  int? category;
  final route = <TreeItem>[];
  void back() {
    if (category == null && (organizing || mapOpen && widget.sources.isEmpty)) {
      setState(() {
        if (organizing) {
          organizing = false;
        } else {
          mapOpen = false;
        }
      });
      return;
    }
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
    status = "";
    category ??= n.category;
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
    final title = organizing
        ? 'Управление'
        : id == null && widget.sources.isNotEmpty
        ? 'Контекст ответа'
        : focus != null
        ? 'Связи'
        : id == null
        ? 'Дерево памяти'
        : Memory.categories[id];
    final links = focus == null ? null : data.links(focus);
    return PopScope<TreeItem>(
      canPop:
          id == null && !organizing && (!mapOpen || widget.sources.isNotEmpty),
      onPopInvokedWithResult: (popped, _) {
        if (!popped) back();
      },
      child: CustomPaint(
        painter: _Sky(paintStyle),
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
                        if (id != null ||
                            organizing ||
                            mapOpen && widget.sources.isEmpty)
                          button(I.previous, 'Назад', back)
                        else if (widget.editable)
                          button(
                            I.slider_horizontal_3,
                            'Управление ветвями',
                            () => setState(() => organizing = true),
                          )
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
                      reverseDuration: Duration(
                        milliseconds: reduced ? 0 : 165,
                      ),
                      switchInCurve: ease,
                      transitionBuilder: (child, a) => FadeTransition(
                        opacity: a,
                        child: ScaleTransition(
                          scale: Tween(begin: .96, end: 1.0).animate(a),
                          child: child,
                        ),
                      ),
                      child: organizing
                          ? manage()
                          : id == null
                          ? mapOpen
                                ? Canopy(
                                    data: data,
                                    style: paintStyle,
                                    sources: widget.sources,
                                    editable: widget.editable,
                                    onSelect: visit,
                                    link: linkPair,
                                    look: widget.look,
                                  )
                                : _overview(data, reduced)
                          : _branch(id, focus, links),
                    ),
                  ),
                ],
              ),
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
        Press(
          () => setState(() => mapOpen = true),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 9),
            decoration: BoxDecoration(
              color: choiceTrack,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Mark(I.expand, color: blue, size: 16),
                const SizedBox(width: 8),
                Text(
                  'Карта связей',
                  style: TextStyle(color: blue, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, b) {
              final n = groups.length;
              final w = b.maxWidth;
              final rows = (n - 1) ~/ 2;
              final h = math.max(
                math.min(b.maxHeight, 410.0 + rows * 126),
                304.0 + rows * 112,
              );
              final root = Offset(w / 2, h - 86);
              final top = math.max(
                74.0,
                root.dy - math.min(540.0, 235 + ((n - 1) ~/ 2) * 119.0),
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
                              ((i - n % 2) ~/ 2 + (n.isOdd ? 0.72 : 0)) /
                              (n ~/ 2 + (n.isOdd ? 0.55 : 0)),
                    ),
              ];
              return Center(
                child: InteractiveViewer(
                  minScale: 1,
                  maxScale: 1.7,
                  panEnabled: false,
                  onInteractionUpdate: (d) {
                    if (d.pointerCount > 1 && d.scale > 1.13 && !mapOpen) {
                      setState(() => mapOpen = true);
                    }
                  },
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
                                  painter: _Boughs(
                                    root,
                                    points,
                                    groups,
                                    data,
                                    v,
                                    paintStyle,
                                  ),
                                ),
                              ),
                            ),
                            if (v == 1)
                              Positioned.fill(
                                child: PulseTrails(
                                  style: paintStyle,
                                  paths: [
                                    for (final (i, pt) in points.indexed)
                                      (
                                        paintStyle.path(
                                          Offset(
                                            root.dx,
                                            pt.dx == root.dx
                                                ? root.dy
                                                : pt.dy +
                                                      math.min(
                                                        (root.dy -
                                                                points
                                                                    .first
                                                                    .dy) *
                                                            .26,
                                                        (root.dy - pt.dy) * .65,
                                                      ),
                                          ),
                                          pt - const Offset(0, 8),
                                        ),
                                        paintStyle.color(groups[i]),
                                      ),
                                  ],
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
                                              paintStyle
                                                  .color(id)
                                                  .withValues(alpha: .12),
                                              paper,
                                            ),
                                            border: Border.all(
                                              color: paintStyle
                                                  .color(id)
                                                  .withValues(alpha: .48),
                                            ),
                                            boxShadow: [
                                              BoxShadow(
                                                color: paintStyle
                                                    .color(id)
                                                    .withValues(alpha: .16),
                                                blurRadius: 24,
                                              ),
                                            ],
                                          ),
                                          child: Center(
                                            child: Mark(
                                              _icons[id],
                                              color: paintStyle.color(id),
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
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                            ),
                                            child: Text.rich(
                                              TextSpan(
                                                text: Memory.categories[id],
                                                children: [
                                                  TextSpan(
                                                    text:
                                                        '  ${data.branches[id]!.length}',
                                                    style: TextStyle(
                                                      color: paintStyle.color(
                                                        id,
                                                      ),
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
                              child: TreeSeed(
                                look: widget.look,
                                onTap: () => setState(() => mapOpen = true),
                              ),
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
    final nodes = links?.keys.toList() ?? List.of(data.branches[id]!);
    if (focus == null) {
      nodes.sort(
        (a, b) => (data.topic(a) ?? '').compareTo(data.topic(b) ?? ''),
      );
    }
    final group = focus == null ? <TreeItem>[] : collection(data, focus);
    final topic = focus == null ? null : data.topic(focus);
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
                      paintStyle.color(focus.category).withValues(alpha: .12),
                    ),
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          topic ?? Memory.categories[focus.category],
                          style: TextStyle(
                            color: paintStyle.color(focus.category),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 9),
                        Text(
                          group.length > 1 ? digestCard(group) : focus.text,
                          style: const TextStyle(fontSize: 17, height: 1.45),
                        ),
                        const SizedBox(height: 14),
                        if (widget.editable) ...[
                          Row(
                            children: [
                              Expanded(
                                child: Press(
                                  () => choose(focus),
                                  Center(
                                    child: Text(
                                      'Связать',
                                      style: TextStyle(color: blue),
                                    ),
                                  ),
                                ),
                              ),
                              if (nodes.any(
                                    (e) =>
                                        !group.contains(e) &&
                                        e.category != 2 &&
                                        e.category != 3,
                                  ) &&
                                  focus.category != 2 &&
                                  focus.category != 3)
                                Expanded(
                                  child: Press(
                                    () => merge(
                                      focus,
                                      nodes
                                          .where(
                                            (n) =>
                                                n.category != 2 &&
                                                n.category != 3 &&
                                                !group.contains(n),
                                          )
                                          .take(3),
                                    ),
                                    Center(
                                      child: Text(
                                        'Объединить',
                                        style: TextStyle(color: blue),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          if (status.isNotEmpty)
                            Text(status, style: TextStyle(color: muted)),
                        ],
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
                for (final (i, node) in nodes.indexed) ...[
                  if (focus == null &&
                      data.topic(node) != null &&
                      (i == 0 || data.topic(nodes[i - 1]) != data.topic(node)))
                    Padding(
                      padding: const EdgeInsets.only(
                        left: 6,
                        bottom: 10,
                        top: 10,
                      ),
                      child: Press(
                        () => setState(() {
                          final name = data.topic(node)!;
                          if (!folded.add(name)) {
                            folded.remove(name);
                          }
                        }),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                data.topic(node)!,
                                style: AtlasType.section,
                              ),
                            ),
                            AnimatedRotation(
                              turns: folded.contains(data.topic(node))
                                  ? -.25
                                  : 0,
                              duration: const Duration(milliseconds: 220),
                              child: Mark(
                                I.chevron_down,
                                color: blue,
                                size: 18,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  AnimatedOpacity(
                    key: ValueKey(node),
                    opacity:
                        fading == node ||
                            focus == null && folded.contains(data.topic(node))
                        ? 0
                        : 1,
                    duration: const Duration(milliseconds: 215),
                    child: AnimatedSize(
                      duration: const Duration(milliseconds: 225),
                      curve: ease,
                      alignment: Alignment.topCenter,
                      child: Align(
                        heightFactor:
                            fading == node ||
                                focus == null &&
                                    folded.contains(data.topic(node))
                            ? 0
                            : 1,
                        child: CustomPaint(
                          painter: _Fork(
                            paintStyle.color(node.category),
                            i == nodes.length - 1,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.only(
                              left: 34,
                              bottom: 12,
                            ),
                            child: Press(
                              () => visit(node),
                              Container(
                                padding: const EdgeInsets.all(15),
                                decoration: surfaceStyle(20),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Row(
                                      children: [
                                        if (node.category != 2 &&
                                            data.pins.contains(node.text))
                                          Padding(
                                            padding: const EdgeInsets.only(
                                              right: 6,
                                            ),
                                            child: Mark(
                                              I.pin,
                                              color: blue,
                                              size: 14,
                                            ),
                                          ),
                                        Expanded(
                                          child: Text(
                                            links == null
                                                ? data.topic(node) ??
                                                      Memory.categories[node
                                                          .category]
                                                : '${Memory.categories[node.category]} · ${links[node]}',
                                            style: TextStyle(
                                              color: paintStyle.color(
                                                node.category,
                                              ),
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                        if (widget.editable && focus != null)
                                          button(
                                            I.unlink,
                                            'Убрать связь',
                                            () => linkPair(focus, node),
                                          )
                                        else
                                          Mark(
                                            I.forward,
                                            color: muted,
                                            size: 16,
                                          ),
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
                      ),
                    ),
                  ),
                ],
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

class _Sky extends CustomPainter {
  _Sky(this.style) : tint = muted, light = blue;
  final TreeStyle style;
  final Color tint, light;
  @override
  void paint(Canvas c, Size s) {
    final center = Offset(s.width / 2, s.height * .84);
    c.drawRect(
      Offset.zero & s,
      Paint()
        ..shader =
            RadialGradient(
              colors: [
                light.withValues(alpha: .11),
                light.withValues(alpha: 0),
              ],
            ).createShader(
              Rect.fromCircle(center: center, radius: s.longestSide * .64),
            ),
    );
    final dot = Paint()..color = tint.withValues(alpha: .21);
    if (style.density == 0) return;
    final gap = 34 - 26 * style.density;
    for (double x = (s.width / 2) % gap; x < s.width; x += gap) {
      for (double y = 9; y < s.height; y += gap) {
        c.drawCircle(Offset(x, y), .82, dot);
      }
    }
  }

  @override
  bool shouldRepaint(_Sky old) =>
      old.tint != tint || old.light != light || style != old.style;
}

class _Boughs extends CustomPainter {
  const _Boughs(
    this.root,
    this.points,
    this.groups,
    this.data,
    this.progress,
    this.style,
  );
  final TreeStyle style;
  final Offset root;
  final List<Offset> points;
  final List<int> groups;
  final TreeData data;
  final double progress;
  @override
  void paint(Canvas c, Size s) {
    final p = Paint()
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    void stroke(Path path, Color a, Color b, double width, double t) {
      if (t <= 0) return;
      final m = path.computeMetrics().first;
      final section = m.extractPath(0, m.length * t.clamp(0, 1));
      p.shader = LinearGradient(
        begin: Alignment.bottomCenter,
        end: Alignment.topCenter,
        colors: [a, b],
      ).createShader(path.getBounds().inflate(1));
      c.drawPath(section, p..strokeWidth = width);
    }

    void star(Offset at, Color col, double radius) {
      c.drawCircle(
        at,
        radius * (1 + style.glow * 2.5),
        Paint()..color = col.withValues(alpha: .29 * style.glow),
      );
      c.drawCircle(at, radius, Paint()..color = col);
    }

    final maxHeight = root.dy - points.first.dy;
    final top = points.first.dy + (points.length.isEven ? maxHeight * .26 : 0);
    final stem = Path()
      ..moveTo(root.dx, root.dy)
      ..lineTo(root.dx, top);
    stroke(
      stem,
      blue.withValues(alpha: .18),
      blue.withValues(alpha: .04),
      3 + style.glow * 16,
      progress * 1.5,
    );
    stroke(stem, blue, blue.withValues(alpha: .55), 2.5, progress * 1.5);
    for (final (i, point) in points.indexed) {
      final id = groups[i];
      final color = style.color(id);
      final tip = point - const Offset(0, 8);
      final side = tip.dx - root.dx;
      final joint = Offset(
        root.dx,
        point.dy + math.min(maxHeight * .26, (root.dy - point.dy) * .65),
      );
      final t = ((progress - (root.dy - joint.dy) / maxHeight * .64) * 3.1)
          .clamp(0.0, 1.0);
      if (side != 0) {
        final path = style.path(joint, tip);
        stroke(path, blue.withValues(alpha: .8), color, 1.85, t);
        if (t > 0 && (side < 0)) {
          star(joint, blue, 3 * t);
        }
      }
      final count = data.branches[id]!.length;
      // Each fan is an exact count, including dense categories (up to 30).
      final arc = math.min(math.pi * 1.16, (count - 1) * .38);
      for (int j = 0; j < count; j++) {
        final angle =
            -math.pi * .5 + (count == 1 ? 0 : arc * (j / (count - 1) - .5));
        final k = ((progress - .68 - .09 * j / count) * 4.5).clamp(0.0, 1.0);
        final dir = Offset(math.cos(angle), math.sin(angle));
        final len = count > 14 ? (j.isEven ? 12.0 : 21.0) : 16.0 + (j % 3) * 3;
        final end = tip + dir * (27 + len * k);
        c.drawLine(
          tip + dir * 27,
          end,
          Paint()
            ..color = color.withValues(alpha: .56)
            ..strokeWidth = 1.1,
        );
        star(end, color, (count > 14 ? 2.0 : 3.0) * k);
      }
    }
  }

  @override
  bool shouldRepaint(_Boughs old) =>
      old.progress != progress || old.points != points || old.data != data;
}
