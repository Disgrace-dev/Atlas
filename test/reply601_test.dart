import 'dart:io';
import 'dart:convert';

import 'package:jarvis/branches.dart';
import 'package:jarvis/guard.dart';

import 'dart:ui' show ImageByteFormat;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jarvis/main.dart';
import 'package:jarvis/memory.dart';
import 'package:jarvis/personal.dart';
import 'package:jarvis/orb.dart';

void main() {
  testWidgets('Restored refusal has no misleading context button', (t) async {
    SharedPreferences.setMockInitialValues({});
    const fact = 'Я люблю чай';
    await t.pumpWidget(
      Atlas(
        keyValue: '',
        prefs: await SharedPreferences.getInstance(),
        memory: const Memory(facts: [fact]),
        saved: jsonEncode([
          {'role': 'user', 'text': 'Вопрос'},
          {
            'role': 'assistant',
            'text': blockedAction,
            'contextIds': [memoryId(fact)],
          },
        ]),
      ),
    );
    await t.pump(const Duration(milliseconds: 700));
    expect(find.text('В контексте · 1'), findsNothing);
  });
  test(
    'Explicit statements preserve the requested content and privacy checks',
    () {
      for (final phrase in [
        'запомни что я просил тебя открывать тачпад',
        'Атлас, запомни, что я просил тебя открывать тачпад.',
        'Сохрани в памяти: я просил тебя открывать тачпад',
      ]) {
        final fact = Memory.requestedFact(phrase)!;
        expect(fact, 'Я просил тебя открывать тачпад');
        expect(const Memory().check(fact, phrase), isNull);
      }
      expect(Memory.requestedFact('Открой тачпад'), isNull);
      const secret = 'Запомни, что мой пароль 12345';
      expect(
        const Memory().check(Memory.requestedFact(secret)!, secret),
        isNotNull,
      );
    },
  );

  testWidgets('Touchpad in a memory request only writes the requested fact', (
    t,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({'confirm.remember': false});
    await t.pumpWidget(
      Atlas(keyValue: '', prefs: await SharedPreferences.getInstance()),
    );
    await t.tap(find.byKey(const Key('composer-surface')));
    await t.pump();
    await t.pump();
    await t.enterText(
      find.byType(EditableText),
      'Запомни, что я просил тебя открывать тачпад.',
    );
    await t.pump();
    await t.tap(find.bySemanticsLabel('Отправить'));
    for (int i = 0; i < 25; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
    expect(Memory.decode((await vault.read(key: 'memory.v1'))!).facts, [
      'Я просил тебя открывать тачпад',
    ]);
    expect(find.textContaining('В контексте'), findsNothing);
    expect(find.textContaining('Действие не выполнено'), findsNothing);
  });
  for (final typing in [1, 2]) {
    testWidgets(
      'Footer waits for completed text and fades without replay $typing',
      (t) async {
        final row = <String, dynamic>{};
        Widget sequence() => MaterialApp(
          home: Material(
            child: ReplySequence(
              row,
              'Важная запись о том, что пользователь просил открывать тачпад.',
              onStep: () {},
              fresh: true,
              typing: typing,
              style: const TextStyle(fontSize: 16),
              prefs: Personal(),
              start: 0,
              footer: const Text('В контексте · 3'),
            ),
          ),
        );
        final footer = find.text('В контексте · 3');
        await t.pumpWidget(sequence());
        await t.pump(const Duration(milliseconds: 20));
        expect(footer, findsNothing);
        await t.pump(const Duration(seconds: 5));
        await t.pump(const Duration(milliseconds: 90));
        double opacity() => t
            .widgetList<Opacity>(
              find.ancestor(of: footer, matching: find.byType(Opacity)),
            )
            .first
            .opacity;
        expect(opacity(), inExclusiveRange(0, 1));
        await t.pump(const Duration(milliseconds: 450));
        expect(opacity(), 1);
        await t.pumpWidget(const SizedBox());
        await t.pumpWidget(sequence());
        expect(opacity(), 1);
      },
    );
  }
  testWidgets('Person editor supports keyboard, initials and a saved role', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 780);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetViewInsets);
    final key = GlobalKey();
    final loader = FontLoader('Inter')
      ..addFont(rootBundle.load('assets/Inter.ttf'));
    await t.runAsync(loader.load);
    String? result;
    await t.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Inter'),
          home: Builder(
            builder: (c) => Material(
              color: paper,
              child: Center(
                child: GestureDetector(
                  onTap: () async {
                    result = await personDialog(c);
                  },
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Open'));
    await t.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    await t.enterText(find.byType(TextField).at(0), 'Андрей');
    await t.enterText(find.byType(TextField).at(1), 'Друг');
    await t.enterText(
      find.byType(TextField).at(2),
      'Вместе катаемся на велосипеде',
    );
    FocusManager.instance.primaryFocus?.unfocus();
    await t.pumpAndSettle();
    expect(find.text('А'), findsOneWidget);
    if (const bool.fromEnvironment('PREVIEW')) {
      await t.runAsync(() async {
        final b =
            key.currentContext!.findRenderObject() as RenderRepaintBoundary;
        final img = await b.toImage(pixelRatio: 2);
        final png = await img.toByteData(format: ImageByteFormat.png);
        await File('build/Person601.png')
            .writeAsBytes(png!.buffer.asUint8List());
        img.dispose();
      });
    }
    t.view.viewInsets = const FakeViewPadding(bottom: 325);
    await t.pumpAndSettle();
    await t.tap(find.bySemanticsLabel('Добавить человека'));
    await t.pumpAndSettle();
    expect(result, 'Контакт Андрей · Друг · Вместе катаемся на велосипеде');
  });
}
