import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jarvis/main.dart';

void main() {
  for (final (text, name, args) in [
    ('Позвони +7 (999) 123-45-67', 'dial', {'number': '+79991234567'}),
    ('Поставь таймер на 10 минут', 'timer', {'seconds': 600}),
    ('Поставь будильник на 07:30', 'alarm', {'hour': 7, 'minute': 30}),
    ('Громкость на 55%', 'set_volume', {'percent': 55}),
  ]) {
    testWidgets('Offline $name waits for approval and runs once', (t) async {
      SharedPreferences.setMockInitialValues({
        'muted': true,
        'confirm.$name': true,
      });
      FlutterSecureStorage.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final calls = <MethodCall>[];
      final messenger = t.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(phone, (call) async {
        if (call.method != name) return null;
        calls.add(call);
        return 'Запрос принят';
      });
      addTearDown(() => messenger.setMockMethodCallHandler(phone, null));
      await t.pumpWidget(Atlas(keyValue: '', prefs: prefs));
      await t.tap(find.byKey(const Key('composer-surface')));
      await t.pump();
      await t.pump();
      await t.enterText(find.byType(EditableText), text);
      await t.pump();
      await t.tap(find.bySemanticsLabel('Отправить'));
      Future<void> wait() async {
        for (int i = 0; i < 12; i++) {
          await t.pump(const Duration(milliseconds: 50));
        }
      }

      await wait();
      expect(calls, isEmpty);
      await t.tap(find.text('Разрешить'));
      await wait();
      expect(calls.single.arguments, args);
      expect(find.text('API-ключ OpenRouter'), findsNothing);
    });
  }
}
