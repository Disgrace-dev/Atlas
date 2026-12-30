import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jarvis/main.dart' show Atlas, Home, phone;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Router;
import 'package:jarvis/agent.dart';
import 'package:jarvis/chat41.dart';
import 'package:jarvis/router.dart';
import 'package:jarvis/quick.dart';
import 'package:jarvis/live.dart';

void main() {
  testWidgets('Attached QR stays local, guards block unsolicited actions', (
    t,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({'muted': true});
    final prefs = await SharedPreferences.getInstance();
    final hits = <MethodCall>[];
    final messenger = t.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(phone, (call) async {
      if (call.method == 'read_qr') {
        hits.add(call);
        return 'QR получен локально';
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(phone, null));
    await t.pumpWidget(Atlas(keyValue: '', prefs: prefs));
    final dynamic home = t.state(find.byType(Home));
    final png = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
    );
    home.photo = png;
    home.input.text = 'Прочитай QR-код';
    await home.send();
    for (int i = 0; i < 15; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
    expect(hits.single.arguments['bytes'], png);
    expect(home.rows.last['text'], 'QR получен локально');
    expect(home.history, isEmpty);
    expect(
      await home.run('reject_call', <String, dynamic>{}, 'Расскажи о звонках'),
      contains('прямая команда'),
    );
  });
  test('Departure respects overnight travel and stated buffer', () {
    expect(
      departure({'arrival': '00:20', 'travel': 30, 'buffer': 10}),
      'Выйти накануне в 23:40.',
    );
    expect(
      validDeparture({'arrival': '25:03', 'travel': 30, 'buffer': 10}),
      false,
    );
    expect(
      parsePlan(
        '{"steps":[{"name":"departure","args":{"arrival":"09:20","travel":30,"buffer":10}}]}',
      ).length,
      1,
    );
  });
  test('Only validated, unique, bounded steps can be approved', () {
    expect(wantsPlan('Подготовь меня к завтрашней поездке'), true);
    expect(wantsPlan('Агент, проверь задачи'), true);
    expect(wantsPlan('Поставь таймер'), false);
    final check = {'name': 'clock', 'args': {}};
    final alarm = {
      'name': 'alarm',
      'args': {'hour': 7, 'minute': 4},
    };
    String encode(List steps) => jsonEncode({'steps': steps});
    final plan = parsePlan(encode([check, alarm, alarm]));
    expect(plan.length, 2);
    expect(stepTitle(plan.last), contains('07:04'));
    for (final bad in [
      [],
      List.filled(8, check),
      [
        {
          'name': 'dial',
          'args': {'number': '123'},
        },
      ],
      [
        {
          'name': 'alarm',
          'args': {'minute': 66, 'hour': 4},
        },
      ],
      [
        {
          'name': 'save_item',
          'args': {'kind': 'Задача', 'text': 'one\ntwo'},
        },
      ],
    ]) {
      expect(() => parsePlan(encode(bad)), throwsFormatException);
    }
  });
  test('Phone commands resolve locally with valid arguments', () {
    for (final (phrase, name) in [
      ('Отклони звонок', 'reject_call'),
      ('Найди фотографии с машиной', 'photo_match'),
      ('Убери уведомления Telegram', 'dismiss_messages'),
      ('Где мои наушники?', 'headphones'),
      ('Покажи последние скачанные файлы', 'downloads'),
      ('Вытащи звук из этого видео', 'extract_audio'),
      ('Сделай из фотографий PDF', 'make_pdf'),
      ('Прочитай этот QR-код', 'read_qr'),
      ('Переведи скопированный текст', 'translate_clip'),
      ('Не выключай экран 10 минут', 'keep_screen'),
      ('Останови музыку через полчаса', 'sleep_timer'),
      ('Какие разрешения запрашивает это приложение?', 'apk_info'),
    ]) {
      final cmd = quickCommand(phrase);
      expect(cmd?.$1, name, reason: phrase);
      expect(valid(name, cmd!.$2), true);
    }
    expect(quickCommand('Останови музыку через полчаса')!.$2['minutes'], 30);
    expect(quickCommand('Не выключай экран 999 минут'), isNull);
    expect(quickCommand('Не отклони звонок'), isNull);
  });
  testWidgets('Swipe works both ways, small motion ignored', (t) async {
    int count = 0;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: QuoteSwipe(
            quote: () => count++,
            child: const SizedBox(width: 280, height: 80),
          ),
        ),
      ),
    );
    for (final dx in [15.0, 100.0, -100.0]) {
      await t.drag(find.byType(QuoteSwipe), Offset(dx, 0));
      await t.pumpAndSettle();
    }
    expect(count, 2);
  });
  testWidgets('Document viewer closes without leaving chat', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (c) => TextButton(
              onPressed: () =>
                  showDocument(c, {'name': 'План.txt', 'text': 'Купить билет'}),
              child: const Text('Открыть'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Открыть'));
    await t.pumpAndSettle();
    expect(find.text('Купить билет'), findsOneWidget);
    await t.tap(find.text('Готово'));
    await t.pumpAndSettle();
    expect(find.text('Купить билет'), findsNothing);
  });
  testWidgets('Image viewer zoom and dismiss', (t) async {
    final bytes = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
    );
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(body: Center(child: ChatPhoto(bytes))),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.byType(ChatPhoto));
    await t.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);
    await t.tapAt(const Offset(400, 300));
    await t.pump(const Duration(milliseconds: 90));
    await t.tapAt(const Offset(400, 300));
    await t.pumpAndSettle();
    expect(find.text('250 %'), findsOneWidget);
    await t.tap(find.text('250 %'));
    await t.pumpAndSettle();
    await t.drag(find.byType(InteractiveViewer), const Offset(0, 200));
    await t.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsNothing);
  });
}
