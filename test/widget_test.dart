import 'dart:ui' show Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jarvis/main.dart';
import 'package:jarvis/router.dart';

class FakeRouter extends Router {
  FakeRouter() : super('');
  final models = <String>[];
  @override
  Future<Json> chat(String model, List<Json> messages, bool tools) async {
    models.add(model);
    if (models.length == 1) {
      return {
        'tool_calls': [
          {
            'id': 'one',
            'function': {'name': 'timer', 'arguments': '{"seconds":60}'},
          },
        ],
      };
    }
    expect(messages.last, {
      'role': 'tool',
      'tool_call_id': 'one',
      'content': 'Отменено',
    });
    return {'content': 'Таймер отменён'};
  }
}

void main() {
  test('Every command has a schema, title and description', () {
    expect(labels.keys.toSet(), specs.keys.toSet());
    expect(descriptions.keys.toSet(), specs.keys.toSet());
    expect(functions.length, 39);
    for (final name in [
      'storage',
      'get_volume',
      'show_alarms',
      'sound_settings',
    ]) {
      expect(valid(name, {}), true);
      expect(valid(name, {'extra': true}), false);
    }
  });
  test('Drafts and launch commands validate user input', () {
    expect(
      valid('sms_draft', {'number': '+79000000000', 'text': 'Привет'}),
      true,
    );
    expect(valid('sms_draft', {'number': '*123#', 'text': 'Привет'}), false);
    expect(valid('share_text', {'text': '  '}), false);
    expect(valid('open_app', {'app': 'Telegram'}), true);
    expect(valid('open_app', {'app': ' '}), false);
  });
  test('No silent date rollover in calendar', () {
    bool event(String start, int minutes) => valid('create_event', {
      'title': 'Сбор',
      'start': start,
      'minutes': minutes,
    });
    expect(event('2028-02-29T17:00', 60), true);
    expect(event('2027-02-29T17:00', 60), false);
    expect(event('2027-01-01T24:00', 60), false);
    expect(event('2027-01-01T14:00', 0), false);
  });
  test('Volume and random number limits', () {
    for (final n in [-1, 0, 45, 100, 101]) {
      expect(valid('set_volume', {'percent': n}), n >= 0 && n <= 100);
    }
    expect(valid('random_number', {'min': -10, 'max': 0}), true);
    expect(valid('random_number', {'min': 1, 'max': 0}), false);
  });
  test('Only explicit actions and valid arguments', () {
    expect(valid('timer', {'seconds': 0}), false);
    expect(valid('dial', {'number': '*123#'}), false);
    expect(valid('alarm', {'hour': 24, 'minute': 0}), false);
    expect(valid('alarm', {'hour': 23, 'minute': 59}), true);
    expect(valid('shell', {}), false);
    expect(calc({'a': 6, 'op': '*', 'b': 7}), '42');
  });
  test('Lightning chooses action then Super VL answers', () async {
    final api = FakeRouter();
    final result = await api.ask(
      [
        {'role': 'user', 'content': 'Таймер на минуту'},
      ],
      true,
      (name, args) async {
        expect(name, 'timer');
        expect(args['seconds'], 60);
        return 'Отменено';
      },
    );
    expect(result, 'Таймер отменён');
    expect(api.models, [fast, vl]);
  });
  testWidgets('Compact phone and settings', (tester) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(Atlas(keyValue: '', prefs: prefs));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Чем помочь?'), findsOneWidget);
    await tester.tap(find.text('Таймер'));
    await tester.pump();
    expect(find.text('Поставь таймер на 10 минут'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Отправить'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('API-ключ OpenRouter'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
