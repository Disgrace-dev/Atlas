import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'orb.dart';
import 'message_text.dart';

final listMarker = RegExp(
  r'^([ \t]*)(?:(\d{1,3})[.)]|[-+*•–])\s+(?:\[([ xX])\]\s+)?(.+)$',
  multiLine: true,
);

String previewText(String text) =>
    text.length > 1400 ? '${text.characters.take(850)}…' : text;

class ListLine extends StatelessWidget {
  const ListLine(this.match, this.body, {super.key});
  final RegExpMatch match;
  final Widget body;
  @override
  Widget build(BuildContext context) {
    final n = match[2],
        check = match[3],
        done = check != null && check.trim().isNotEmpty;
    final inset = match[1]!.replaceAll('\t', '  ').length.clamp(0, 6) * 6.0;
    return Padding(
      padding: EdgeInsets.only(left: inset, top: 6, bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            alignment: Alignment.center,
            margin: const EdgeInsets.only(top: 1),
            width: n != null && n.length == 3 ? 32 : 23,
            height: 23,
            decoration: n != null || check != null
                ? BoxDecoration(
                    color: blue.withValues(alpha: .14),
                    borderRadius: BorderRadius.circular(check == null ? 12 : 7),
                  )
                : null,
            child: check != null
                ? (done ? Mark(I.done, color: blue, size: 16) : null)
                : n != null
                ? Text(
                    n,
                    style: TextStyle(
                      color: blue,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  )
                : Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: blue,
                    ),
                  ),
          ),
          const SizedBox(width: 9),
          Expanded(child: body),
        ],
      ),
    );
  }
}

class Answer extends StatefulWidget {
  const Answer(
    this.text, {
    required this.style,
    super.key,
    this.selectable = true,
    this.visible,
  });
  final String text;
  final TextStyle style;
  final bool selectable;
  final int? visible;
  @override
  State<Answer> createState() => _Answer();
}

class _Answer extends State<Answer> {
  bool open = false;
  final copied = <int>{};
  Future<void> copy(int index, String code) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (!mounted) return;
    setState(() => copied.add(index));
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    if (mounted) setState(() => copied.remove(index));
  }

  Widget plain(String s) =>
      messageText(s, style: widget.style, selectable: widget.selectable);
  Widget horizontal(Widget child) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    physics: const BouncingScrollPhysics(),
    child: child,
  );
  Widget math(String text) {
    var v = text
        .replaceAll(r'\times', '×')
        .replaceAll(r'\cdot', '·')
        .replaceAll(r'\pi', 'π')
        .replaceAll(r'\leq', '≤')
        .replaceAll(r'\geq', '≥')
        .replaceAll(r'\infty', '∞')
        .replaceAll(r'\sum', 'Σ')
        .replaceAll(r'\alpha', 'α')
        .replaceAll(r'\beta', 'β');
    v = v.replaceAllMapped(RegExp(r'\\sqrt\{([^{}]+)\}'), (m) => '√(${m[1]})');
    v = v.replaceAllMapped(
      RegExp(r'\^\{?(\d+)\}?'),
      (m) => m[1]!.split('').map((d) => '⁰¹²³⁴⁵⁶⁷⁸⁹'[int.parse(d)]).join(),
    );
    final fraction = RegExp(r'\\frac\{([^{}]+)\}\{([^{}]+)\}');
    final style = widget.style.copyWith(
      fontFamily: 'serif',
      fontStyle: FontStyle.italic,
    );
    final parts = <Widget>[];
    int last = 0;
    for (final m in fraction.allMatches(v)) {
      parts.add(Text(v.substring(last, m.start), style: style));
      parts.add(
        IntrinsicWidth(
          child: Column(
            children: [
              Text(m[1]!, style: style),
              Container(height: 1, color: ink),
              Text(m[2]!, style: style),
            ],
          ),
        ),
      );
      last = m.end;
    }
    parts.add(Text(v.substring(last), style: style));
    return horizontal(SelectionArea(child: Row(children: parts)));
  }

  List<Widget> render(String source) {
    final lines = source.split('\n');
    final result = <Widget>[];
    final paragraph = <String>[];
    void flush() {
      final t = paragraph.join('\n').trim();
      paragraph.clear();
      if (t.isNotEmpty) result.add(plain(t));
    }

    List<String> cells(String s) => s
        .trim()
        .replaceFirst(RegExp(r'^\|'), '')
        .replaceFirst(RegExp(r'\|$'), '')
        .split('|')
        .map((e) => e.trim())
        .toList();
    int seen = 0;
    for (int i = 0; i < lines.length; i++) {
      final match = listMarker.firstMatch(lines[i]);
      final remaining = widget.visible == null ? null : widget.visible! - seen;
      seen += lines[i].length + 1;
      if (remaining != null && remaining <= 0) break;
      if (match != null) {
        flush();
        final content = match[4]!;
        final available = remaining == null
            ? content.length
            : remaining - (lines[i].length - content.length);
        if (available > 0) {
          result.add(
            ListLine(
              match,
              plain(content.substring(0, available.clamp(0, content.length))),
            ),
          );
        }
        continue;
      }
      final line =
          (remaining != null && remaining < lines[i].length
                  ? lines[i].substring(0, remaining)
                  : lines[i])
              .trim();
      if (line.startsWith('```')) {
        flush();
        final start = i;
        final code = <String>[];
        while (++i < lines.length && !lines[i].trim().startsWith('```')) {
          code.add(lines[i]);
        }
        final value = code.join('\n');
        result.add(
          Container(
            padding: const EdgeInsets.fromLTRB(14, 3, 6, 14),
            margin: const EdgeInsets.symmetric(vertical: 8),
            decoration: surfaceStyle(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        line.substring(3).isEmpty ? 'Код' : line.substring(3),
                        style: TextStyle(color: muted, fontSize: 13),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Скопировать код',
                      onPressed: () => copy(start, value),
                      icon: MotionIcon(
                        copied.contains(start) ? I.done : I.doc_on_doc,
                        color: blue,
                        size: 18,
                      ),
                    ),
                  ],
                ),
                horizontal(
                  SelectableText(
                    value,
                    style: widget.style.copyWith(
                      fontFamily: 'monospace',
                      fontSize: 14,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      } else if (line.contains('|') &&
          i + 1 < lines.length &&
          lines[i + 1].contains('---') &&
          RegExp(r'^[:\s|\-]+$').hasMatch(lines[i + 1])) {
        flush();
        final rows = [cells(line)];
        i++;
        while (i + 1 < lines.length && lines[i + 1].contains('|')) {
          rows.add(cells(lines[++i]));
        }
        result.add(
          Container(
            margin: const EdgeInsets.symmetric(vertical: 10),
            decoration: surfaceStyle(16),
            child: horizontal(
              Table(
                defaultColumnWidth: const IntrinsicColumnWidth(),
                children: [
                  for (final (n, row) in rows.indexed)
                    TableRow(
                      decoration: BoxDecoration(
                        color: n == 0
                            ? blue.withValues(alpha: .11)
                            : Colors.transparent,
                      ),
                      children: [
                        for (int j = 0; j < rows.first.length; j++)
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 240),
                            child: Padding(
                              padding: const EdgeInsets.all(10),
                              child: plain(j < row.length ? row[j] : ''),
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        );
      } else if (line.startsWith(r'$$') ||
          line.startsWith(r'\[') ||
          (line.startsWith(r'$') && line.endsWith(r'$') && line.length > 2)) {
        flush();
        final close = line.startsWith(r'\[')
            ? r'\]'
            : line.startsWith(r'$$')
            ? r'$$'
            : r'$';
        var text = line.substring(close.length);
        while (!text.endsWith(close) && i + 1 < lines.length) {
          text += ' ${lines[++i].trim()}';
        }
        result.add(
          math(
            text.endsWith(close)
                ? text.substring(0, text.length - close.length).trim()
                : text,
          ),
        );
      } else {
        paragraph.add(lines[i]);
      }
    }
    flush();
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final long = widget.text.length > 1400;
    final raw = open ? widget.text : previewText(widget.text);
    final complex =
        raw.contains('```') ||
        raw.contains('|') ||
        raw.contains(r'$') ||
        raw.contains(r'\[');
    if (widget.visible != null && !complex) {
      if (!listMarker.hasMatch(raw)) {
        return plain(raw.substring(0, widget.visible!.clamp(0, raw.length)));
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: render(raw),
      );
    }
    if (!long && !complex && !listMarker.hasMatch(raw)) return plain(raw);
    return AnimatedSize(
      duration: Duration(
        milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 340,
      ),
      alignment: Alignment.topLeft,
      curve: Curves.easeOutCubic,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ...render(raw),
          if (long)
            TextButton(
              onPressed: () => setState(() => open = !open),
              child: Text(open ? 'Свернуть' : 'Читать полностью'),
            ),
        ],
      ),
    );
  }
}
