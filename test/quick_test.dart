import 'dart:convert';
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:jarvis/quick.dart';
import 'package:jarvis/stream_reply.dart';
import 'package:jarvis/personal.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('Only explicit complete commands bypass OpenRouter', () {
    expect(quickCommand('Поставь будильник на 07:30')?.$2, {
      'hour': 7,
      'minute': 30,
    });
    expect(quickCommand('Поставь таймер на 10 минут')?.$2, {'seconds': 600});
    expect(quickCommand('Позвони по номеру +7 (999) 123-45-67')?.$2, {
      'number': '+79991234567',
    });
    expect(quickCommand('Громкость на 55%')?.$2, {'percent': 55});
    for (final bad in [
      'Поставь будильник на 25:00',
      'Таймер на 0 минут',
      'Не позвони 12345',
      'Позвони 123#',
      'Позвони 123 и 345',
      'Что значит позвони 123?',
      'таймер на 24 часа',
      'Громкость 110%',
    ]) {
      expect(quickCommand(bad), isNull, reason: bad);
    }
  });
  String data(Map delta) =>
      'data: ${jsonEncode({
        'choices': [
          {'delta': delta},
        ],
      })}\r\n\r\n';
  test('First text arrives before finish across UTF-8 boundaries', () async {
    final events = StreamController<List<int>>();
    final first = Completer<String>();
    final result = readReply(events.stream, (v) {
      if (!first.isCompleted) first.complete(v);
    });
    for (final byte in utf8.encode(
      ': keep-alive\n\n${data({'content': 'Привет'})}',
    )) {
      events.add([byte]);
    }
    expect(await first.future, 'Привет');
    events.add(utf8.encode('${data({'content': ' 🌎'})}data: [DONE]\n'));
    await events.close();
    expect((await result)['content'], 'Привет 🌎');
  });
  test('Tool fragments are assembled only after completion', () async {
    final raw =
        data({
          'tool_calls': [
            {
              'index': 0,
              'id': 'tool1',
              'function': {'name': 'timer', 'arguments': '{"sec'},
            },
          ],
        }) +
        data({
          'tool_calls': [
            {
              'index': 0,
              'function': {'arguments': 'onds":15}'},
            },
          ],
        });
    await expectLater(
      readReply(Stream.value(utf8.encode(raw)), (_) {}),
      throwsA(isA<String>()),
    );
    final result = await readReply(
      Stream.value(utf8.encode('${raw}data: [DONE]\n')),
      (_) {},
    );
    expect(result['tool_calls'][0]['function']['arguments'], '{"seconds":15}');
  });
  testWidgets('Drag previews and commits once beneath the reveal', (t) async {
    final selections = <int>[];
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(width: 300, child: AccentPicker(0, selections.add)),
          ),
        ),
      ),
    );
    final finger = await t.startGesture(
      t.getCenter(find.bySemanticsLabel('Синий').last),
    );
    await finger.moveBy(const Offset(70, 0));
    await t.pump();
    await finger.moveBy(const Offset(110, 0));
    await t.pump(const Duration(milliseconds: 230));
    expect(find.text('Розовый'), findsOneWidget);
    expect(selections, isEmpty);
    await finger.up();
    await t.pump();
    await t.pump(const Duration(milliseconds: 90));
    expect(selections, isEmpty);
    await t.pumpAndSettle();
    expect(selections, [3]);
  });
}
