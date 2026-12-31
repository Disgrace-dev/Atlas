import 'package:flutter_test/flutter_test.dart';
import 'package:jarvis/quick.dart';
import 'package:jarvis/memory.dart';
import 'package:jarvis/personal.dart';
import 'package:jarvis/router.dart';
import 'package:jarvis/answer.dart';
import 'package:material_ui/material_ui.dart' hide Router;

void main() {
  test('Direct commands and preserved characters', () {
    for (final q in [
      'где моя машина',
      'режим кино',
      'следи за зарядкой',
      'покажи экранное время',
      'покажи расход интернета',
      'разбуди меня через два часа',
      'создай QR-код https://example.com/A',
      'вычисли стоимость поездки 180 км 7 л 65 руб',
      'когда мне выходить к 09:20 дорога 40 минут запас 15 минут',
      'напомни дома купить чай',
      'покажи последний пропущенный звонок',
      'сделай коллаж',
      'очисти старые скриншоты',
    ]) {
      final c = quickCommand(q);
      expect(c, isNotNull, reason: q);
      expect(valid(c!.$1, c.$2), isTrue, reason: q);
    }
    expect(
      quickCommand('создай QR-код https://example.com/A')!.$2['text'],
      endsWith('/A'),
    );
    expect(quickCommand('не делай коллаж'), isNull);
    expect(
      leaveAt({'arrival': '00:15', 'ride': 30, 'reserve': 10}),
      contains('23:35'),
    );
  });
  test('Profiles, protected preferences and equivalent statements', () {
    final p = Personal()
      ..data.addAll({
        'profile': 4,
        'tone.reply': 2,
        'material': 6,
        'secondary': 0xff112233,
      });
    expect(p.tone('reply'), 2);
    expect(Personal(p.encode()).look.material, 6);
    expect(p.enabled('listen'), isFalse);
    p.data['profile'] = 6;
    expect(p.enabled('reply'), isFalse);
    expect(Memory.category('Я люблю чай'), 7);
    expect(
      Memory.fromDraft(true, true, ['Я люблю чай.', 'люблю чай']).facts.length,
      1,
    );
  });
  testWidgets('Structured answer and folding', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Answer(
              'A | B\n---|---\n1|2\n```dart\nprint(42);\n```\n'
              r'$$x^2$$'
              '\n${"пример " * 250}',
              style: const TextStyle(fontSize: 16),
            ),
          ),
        ),
      ),
    );
    expect(find.byType(Table), findsOneWidget);
    expect(find.byTooltip('Скопировать код'), findsOneWidget);
    expect(find.text('Читать полностью'), findsOneWidget);
  });
}
