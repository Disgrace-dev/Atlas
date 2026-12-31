import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jarvis/main.dart';
import 'package:jarvis/outgoing.dart';

void main() {
  test('Only explicit wording is sent immediately', () {
    const old = Delivery('Telegram', 'маме', 'Привет');
    for (final q in [
      'Расскажи ей о чём мы болтаем',
      'Напиши маме в телеграм: расскажи о чем мы болтаем',
      'Напиши маме что хочешь',
      'Напиши в Telegram маме от себя',
    ]) {
      final d = delivery(q, previous: old)!;
      expect(d.compose, true, reason: q);
      expect(d.person, 'маме');
      expect(d.app, 'Telegram');
    }
    expect(delivery('Расскажи ему о чём мы говорили'), isNull);
    expect(delivery('Напиши мне историю', choose: true), isNull);
    expect(
      delivery('Напиши маме в Telegram «Расскажи про поездку»')!.compose,
      false,
    );
    expect(
      delivery('Напиши SMS на +79000000000 «Буду в семь»')!.person,
      '+79000000000',
    );
    expect(delivery('Отправь маме смс привет')!.body, 'привет');
    expect(
      delivery('Напиши в WhatsApp маме: Встреча в 12:30')!.body,
      'Встреча в 12:30',
    );
  });
  for (final (text, method) in [
    ('Отправь SMS +79990000000 Привет', 'sms_draft'),
    ('Напиши маме в Telegram привет', 'messenger'),
    ('Напиши маме смс привет', 'sms_draft'),
    ('Позвони +79990000000', 'dial'),
    ('approval', 'messenger'),
  ]) {
    testWidgets('Direct or confirmed $text', (t) async {
      SharedPreferences.setMockInitialValues({'muted': true});
      FlutterSecureStorage.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final calls = <MethodCall>[];
      final messenger = t.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(phone, (call) async {
        if (call.method != method) return null;
        calls.add(call);
        return 'Ответ передан';
      });
      addTearDown(() => messenger.setMockMethodCallHandler(phone, null));
      await t.pumpWidget(Atlas(keyValue: '', prefs: prefs));
      final dynamic state = t.state(find.byType(Home));
      if (text == 'approval') {
        final args = const Delivery(
          'Telegram',
          'маме',
          'Мы обсуждали планы',
        ).command.$2;
        await state.run('messenger', args, 'Напиши маме в Telegram что хочешь');
        expect(state.pendingDelivery.body, args['text']);
        await state.decideDelivery(false);
        await state.decideDelivery(true);
        expect(calls, isEmpty);
        await state.run('messenger', args, 'Напиши маме в Telegram что хочешь');
        await state.decideDelivery(true);
        await state.decideDelivery(true);
        expect(calls.single.arguments, args);
      } else {
        await t.tap(find.byKey(const Key('composer-surface')));
        await t.pump();
        await t.pump();
        await t.enterText(find.byType(EditableText), text);
        await t.pump();
        await t.tap(find.bySemanticsLabel('Отправить'));
      }
      for (int i = 0; i < 15; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
      expect(calls.length, 1, reason: state.rows.toString());
    });
  }
}
