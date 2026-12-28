import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/widgets.dart' hide Router;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jarvis/main.dart';
import 'package:jarvis/orb.dart';
import 'package:jarvis/router.dart';

class PhotoProbe extends Router {
  PhotoProbe() : super('');
  final reply = Completer<Json>();
  @override
  Future<Json> chat(String model, List<Json> messages, bool tools) {
    expect(model, vl);
    expect(tools, isFalse);
    final content = messages.last['content'];
    expect(content[0]['text'], 'Что здесь?');
    expect(content[1]['image_url']['url'], 'data:image/jpeg;base64,/9j/2Q==');
    return reply.future;
  }

  Future<String> photo() =>
      describe([], 'Что здесь?', Uint8List.fromList([255, 216, 255, 217]));
}

void main() {
  test('Photo uses vision without tool routing', () async {
    final probe = PhotoProbe();
    probe.reply.complete({'content': 'Город'});
    expect(await probe.photo(), 'Город');
  });
  test('Stop resolves even if the request hangs', () async {
    final probe = PhotoProbe();
    final result = probe.photo();
    probe.cancel();
    await expectLater(result, throwsA(contains('остановлен')));
  });
  testWidgets('Photo request has a hard deadline', (tester) async {
    final probe = PhotoProbe();
    final result = expectLater(probe.photo(), throwsA(contains('истекло')));
    await tester.pump(const Duration(seconds: 56));
    await result;
  });
  testWidgets('New conversation rotates shortcuts and paints behind IME', (
    t,
  ) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await t.pumpWidget(
      Atlas(
        keyValue: '',
        prefs: prefs,
        saved: '[{"role":"user","text":"Тест"}]',
      ),
    );
    await t.pump();
    await t.tap(find.bySemanticsLabel('Меню чата'));
    await t.pumpAndSettle();
    await t.tap(find.text('Очистить чат'));
    await t.pumpAndSettle();
    await t.tap(find.text('Очистить'));
    for (int i = 0; i < 32; i++) {
      await t.pump(const Duration(milliseconds: 40));
    }
    expect(find.text('Хранилище'), findsOneWidget);
    expect(find.text('Таймер'), findsNothing);
    expect(prefs.getInt('suggestions'), 1);
    await t.tap(find.text('Хранилище'));
    await t.pump();
    expect(find.text('Сколько места осталось на телефоне?'), findsOneWidget);
    t.view.viewInsets = const FakeViewPadding(bottom: 300);
    await t.pump();
    final base = find.byKey(const Key('keyboard-base'));
    expect(t.getSize(base).height, 300);
    expect(t.widget<ColoredBox>(base).color, paper);
    expect(t.takeException(), isNull);
  });
}
