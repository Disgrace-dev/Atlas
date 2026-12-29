import 'package:material_ui/material_ui.dart';
import 'package:flutter/gestures.dart';

part 'speech.dart';

final _inline = RegExp(
  r'(?<![\p{L}\p{N}_])(```|`|\*\*|__|~~|\|\||==|\*|_|~)(?!\s)(.+?)(?<!\s)\1(?![\p{L}\p{N}_])',
  unicode: true,
  dotAll: true,
);
final _block = RegExp(r'^(#{1,2}|>|[-*•]|\d{1,3}\.)[ \t]+(.+)$');

TextStyle _weight(int index) => TextStyle(
  fontWeight: FontWeight.values[index - 1],
  fontVariations: [FontVariation('wght', index * 100.0)],
);

TextSpan markup(String raw, [int depth = 0]) => _Format().parse(raw, depth);

class _Format {
  _Format({
    this.accent = Colors.blue,
    this.size = 17,
    this.reveal,
    this.speech = false,
  });
  final Color accent;
  final double size;
  final TapGestureRecognizer? Function(int)? reveal;
  final bool speech;
  int count = 0;

  TextSpan parse(String raw, int depth) {
    if (depth > 5) return TextSpan(text: raw);
    if (depth == 0 &&
        !raw.contains('```') &&
        RegExp(
          r'^(?:#{1,2}|>|[-*•]|\d{1,3}\.)\s',
          multiLine: true,
        ).hasMatch(raw)) {
      final lines = raw.split('\n');
      return TextSpan(
        children: [
          for (final (i, line) in lines.indexed) ...[
            if (i > 0) const TextSpan(text: '\n'),
            block(line),
          ],
        ],
      );
    }
    if (!raw.contains(RegExp(r'[*_`~=|]'))) return TextSpan(text: raw);
    final parts = <TextSpan>[];
    int pos = 0;
    for (final m in _inline.allMatches(raw)) {
      if (m.start > pos) parts.add(TextSpan(text: raw.substring(pos, m.start)));
      final mark = m[1]!, value = m[2]!;
      if (mark == '||') {
        final i = count++;
        if (!speech) {
          final tap = reveal?.call(i);
          if (tap != null) {
            parts.add(
              TextSpan(
                text: ' Показать ',
                semanticsLabel: 'Показать скрытый текст',
                recognizer: tap,
                style: TextStyle(
                  color: accent,
                  backgroundColor: accent.withValues(alpha: .16),
                ),
              ),
            );
          } else {
            parts.add(parse(value, depth + 1));
          }
        }
      } else {
        final code = mark.startsWith('`');
        final style = switch (mark) {
          '*' || '**' => _weight(7),
          '_' => const TextStyle(fontStyle: FontStyle.italic),
          '__' => const TextStyle(decoration: TextDecoration.underline),
          '~' ||
          '~~' => const TextStyle(decoration: TextDecoration.lineThrough),
          '==' => _weight(
            6,
          ).copyWith(backgroundColor: accent.withValues(alpha: .23)),
          _ => TextStyle(
            fontFamily: 'monospace',
            letterSpacing: 0,
            fontSize: size * .91,
            backgroundColor: accent.withValues(alpha: .11),
          ),
        };
        parts.add(
          TextSpan(
            style: style,
            children: [code ? TextSpan(text: value) : parse(value, depth + 1)],
          ),
        );
      }
      pos = m.end;
    }
    if (pos == 0) return TextSpan(text: raw);
    if (pos < raw.length) parts.add(TextSpan(text: raw.substring(pos)));
    return TextSpan(children: parts);
  }

  TextSpan block(String line) {
    final m = _block.firstMatch(line);
    if (m == null) return parse(line, 1);
    final key = m[1]!, body = parse(m[2]!, 1);
    if (key.startsWith('#')) {
      final large = key == '#';
      return TextSpan(
        style: _weight(large ? 9 : 7).copyWith(
          fontFamily: 'Nunito',
          fontSize: size * (large ? 1.38 : 1.16),
          height: 1.36,
        ),
        children: [body],
      );
    }
    if (key == '>') {
      return TextSpan(
        style: _weight(5).copyWith(fontStyle: FontStyle.italic),
        children: [
          if (!speech)
            TextSpan(
              text: '«',
              style: TextStyle(color: accent),
            ),
          body,
          if (!speech)
            TextSpan(
              text: '»',
              style: TextStyle(color: accent),
            ),
        ],
      );
    }
    return TextSpan(
      children: [
        TextSpan(
          text: key.endsWith('.')
              ? '$key '
              : speech
              ? ''
              : '• ',
          style: _weight(6).copyWith(color: accent),
        ),
        body,
      ],
    );
  }
}

Widget messageText(
  String source, {
  required TextStyle style,
  bool selectable = false,
}) => _Message(source, style, selectable);

class _Message extends StatefulWidget {
  const _Message(this.source, this.style, this.selectable);
  final String source;
  final TextStyle style;
  final bool selectable;
  @override
  State<_Message> createState() => _MessageState();
}

class _MessageState extends State<_Message> {
  final taps = <int, TapGestureRecognizer>{};
  final shown = <int>{};
  @override
  void didUpdateWidget(_Message old) {
    super.didUpdateWidget(old);
    if (!widget.source.startsWith(old.source)) shown.clear();
  }

  @override
  void dispose() {
    for (final tap in taps.values) {
      tap.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = widget.style;
    final parsed = _Format(
      size: style.fontSize ?? 17,
      accent: style.color == Colors.white
          ? Colors.white
          : Theme.of(context).colorScheme.primary,
      reveal: (i) => shown.contains(i)
          ? null
          : taps.putIfAbsent(
              i,
              () => TapGestureRecognizer()
                ..onTap = () {
                  setState(() => shown.add(i));
                },
            ),
    ).parse(widget.source, 0);
    if (parsed.children == null) {
      return widget.selectable
          ? SelectableText(widget.source, style: style)
          : Text(widget.source, style: style);
    }
    if (widget.source.contains('||')) {
      final rich = Text.rich(parsed, style: style);
      return widget.selectable ? SelectionArea(child: rich) : rich;
    }
    return widget.selectable
        ? SelectableText.rich(parsed, style: style)
        : Text.rich(parsed, style: style);
  }
}
