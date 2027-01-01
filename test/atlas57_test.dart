import 'dart:io';
import 'dart:ui' show ImageByteFormat;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:jarvis/main.dart';
import 'package:jarvis/live.dart';
import 'package:jarvis/answer.dart';
import 'package:jarvis/orb.dart';
import 'package:jarvis/research.dart';

void main() {
  test('Only explicit desktop instructions and allowlisted actions', () {
    expect(pcCommand('Забери файл с компьютера'), '@receive');
    expect(pcCommand('Отправь файл на ПК'), '@send');
    expect(pcCommand('Открой тачпад'), '@pad');
    expect(pcCommand('Открой Firefox на компьютере'), 'firefox');
    expect(pcCommand('Какие программы доступны на ПК?'), '@apps');
    expect(pcCommand('Следующий трек на ПК'), '@next');
    expect(pcCommand('Проверь, включён ли ПК'), isNull);
    expect(pcCommand('Не выключай компьютер'), isNull);
    expect(pcCommand('Открой на ПК @send'), isNull);
  });
  test('Search brief setting bounds the answer without changing long mode', () {
    const s = 'Первое. Второе! Третье? Четвёртое.';
    expect(searchLength(s, 0), 'Первое. Второе! Третье?');
    expect(searchLength(s, 2), s);
    expect(searchLength('пример ' * 600, 0).length, lessThanOrEqualTo(360));
  });
  testWidgets(
    'One reveal per row, links only after text, compact cards, desktop controls',
    (t) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      SharedPreferences.setMockInitialValues({
        'muted': true,
        'appearance': 'dark',
        'typing': 1,
      });
      FlutterSecureStorage.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final key = GlobalKey();
      final font = FontLoader('Inter')
        ..addFont(rootBundle.load('assets/Inter.ttf'));
      await t.runAsync(font.load);
      dark.value = true;
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        phone,
        (call) async => null,
      );
      await t.pumpWidget(
        RepaintBoundary(
          key: key,
          child: Atlas(
            keyValue: '',
            prefs: prefs,
            saved: '[{"role":"user","agent":true,"text":"Как подготовить велосипед к поездке?"},{"role":"assistant","agent":true,"text":"1. Проверь давление в шинах.\\n2. Проверь тормоза.\\n3. Возьми воду и насос."}]',
          ),
        ),
      );
      Future<void> wait([int ms = 550]) async {
        await t.pump();
        await t.pump(Duration(milliseconds: ms));
        await t.pump();
      }

      Future<void> shot(String name) async {
        if (!const bool.fromEnvironment('PREVIEW')) return;
        await t.runAsync(() async {
          final img =
              await (key.currentContext!.findRenderObject()
                      as RenderRepaintBoundary)
                  .toImage(pixelRatio: 2);
          final b = await img.toByteData(format: ImageByteFormat.png);
          await File('build/$name.png').writeAsBytes(b!.buffer.asUint8List());
          img.dispose();
        });
      }

      await wait();
      expect(find.byType(ListLine), findsNWidgets(3));
      final home = t.state(find.byType(Home)) as dynamic;
      home.add(<String, dynamic>{
        'role': 'user',
        'search': true,
        'text': 'Что говорят о шлемах?',
      });
      final row = <String, dynamic>{
        'role': 'assistant',
        'text': 'При выборе шлема проверь посадку и крепление. Шлем должен оставаться на месте, когда ты поворачиваешь голову.',
        'refs': <Map<String, dynamic>>[
          {'url': 'https://example.org/a', 'title': 'Выбор шлема'},
          {'url': 'https://example.org/b', 'title': 'Посадка и крепление'},
        ],
      };
      home.add(row);
      await wait(100);
      expect(find.byType(WordAnswer), findsOneWidget);
      expect(find.byType(SourceCards), findsNothing);
      await t.tap(find.byType(WordAnswer));
      await wait(80);
      expect(find.text('Выбор шлема'), findsOneWidget);
      expect(find.text('Посадка и крепление'), findsNothing);
      await wait(600);
      expect(find.text('Посадка и крепление'), findsOneWidget);
      await shot('chat57');
      home.changeMenu(true);
      await wait();
      final names = [
        'Устройства',
        'Память',
        'Планы',
        'Поиск и выбор',
        'Поиск в сети',
        'Составить план',
        'Включить звук',
        'Очистить чат',
      ];
      final positions = names
          .map((s) => t.getTopLeft(find.text(s).first).dy)
          .toList();
      expect(positions, orderedEquals(positions.toList()..sort()));
      home.changeMenu(false);
      await wait();
      home.rows.remove(row);
      home.changeMenu(false);
      await wait();
      home.rows.add(row);
      home.changeMenu(false);
      await wait(20);
      expect(find.byType(WordAnswer), findsNothing);
      expect(find.text('Посадка и крепление'), findsOneWidget);
      await t.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData.dark().copyWith(
              textTheme: ThemeData.dark().textTheme.apply(fontFamily: 'Inter'),
            ),
            home: Scaffold(
              backgroundColor: paper,
              body: Align(
                alignment: Alignment.bottomCenter,
                child: TouchPad(
                  AtlasPeer('192.168.10.2', 'a' * 64, 'b' * 64),
                  name: 'Studio PC',
                ),
              ),
            ),
          ),
        ),
      );
      await wait();
      t.view.physicalSize = const Size(390, 520);
      await wait();
      await shot('pad510');
      t.view.physicalSize = const Size(390, 844);
      await t.pumpWidget(const SizedBox());
    },
  );
}
