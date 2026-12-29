import 'dart:io';
import 'dart:ui' show ImageByteFormat;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jarvis/main.dart';
import 'package:jarvis/intro.dart';
import 'package:jarvis/orb.dart';

void main() {
  testWidgets('Intro only on first full launch and transitions to home', (
    t,
  ) async {
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel("atlas/tilt"),
      (call) async => null,
    );
    final messenger = t.binding.defaultBinaryMessenger;
    for (final suffix in ['.global', '.global/events', '']) {
      messenger.setMockMethodCallHandler(
        MethodChannel('xyz.luan/audioplayers$suffix'),
        (call) async {
          if (call.method == 'create') {
            final id = call.arguments['playerId'];
            messenger.setMockMethodCallHandler(
              MethodChannel('xyz.luan/audioplayers/events/$id'),
              (_) async => null,
            );
          }
          return null;
        },
      );
    }
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    var launches = 0;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(phone, (
      call,
    ) async {
      if (call.method == 'assistant') launches++;
      return false;
    });
    final key = GlobalKey();
    final font = FontLoader('Inter')
      ..addFont(rootBundle.load('assets/Inter.ttf'));
    await t.runAsync(font.load);
    dark.value = true;
    Widget app() =>
        Atlas(showIntro: true, key: UniqueKey(), keyValue: '', prefs: prefs);
    await t.pumpWidget(RepaintBoundary(key: key, child: app()));
    expect(find.byType(AtlasIntro), findsOneWidget);
    const movie = bool.fromEnvironment('MOVIE');
    Future<void> snap(String name, double scale) async {
      await t.runAsync(() async {
        final image =
            await (key.currentContext!.findRenderObject()
                    as RenderRepaintBoundary)
                .toImage(pixelRatio: scale);
        final data = await image.toByteData(format: ImageByteFormat.png);
        final file = File('build/intro/$name.png');
        await file.parent.create(recursive: true);
        await file.writeAsBytes(data!.buffer.asUint8List());
        image.dispose();
      });
    }

    if (movie) {
      for (int i = 0; i < 144; i++) {
        await t.pump(const Duration(microseconds: 41667));
        if (i == 90) {
          await t.tap(find.text('Начать'));
          await t.pump();
        }
        await snap('frame$i', 1.5);
      }
    } else {
      await t.pump(const Duration(seconds: 3));
      if (const bool.fromEnvironment('INTRO')) await snap('night', 1);
      dark.value = false;
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      if (const bool.fromEnvironment('INTRO')) await snap('day', 1);
      await t.tap(find.text('Начать'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 650));
    }
    await t.pump();
    expect(prefs.getBool(introFlag), true);
    if (!movie) {
      await t.pump(const Duration(milliseconds: 500));
    }
    expect(find.text('Чем помочь?'), findsOneWidget);
    expect(find.text('Настроить Атлас?'), findsNothing);
    await t.pump(const Duration(seconds: 2));
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    if (const bool.fromEnvironment('INTRO')) await snap('invite', 1);
    await t.tap(find.text('Настроить'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 330));
    await t.pump();
    await t.pump(const Duration(milliseconds: 660));
    await t.pump();
    expect(find.text('Пропустить'), findsOneWidget);
    if (const bool.fromEnvironment('INTRO')) await snap('setup', 2);
    await t.pump(const Duration(milliseconds: 800));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('Доступы'), findsOneWidget);
    expect(find.text('Разрешения Android'), findsNothing);
    await t.ensureVisible(find.text('Доступы'));
    await t.tap(find.text('Доступы'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('Разрешения Android'), findsOneWidget);
    expect(find.text('Списки'), findsNothing);
    expect(find.text('Слушать «Атлас»'), findsNothing);
    await t.binding.handlePopRoute();
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    await t.tap(find.text('Помощник по умолчанию'));
    await t.pump();
    expect(launches, 1);
    await t.tap(find.text('Подключить OpenRouter').last);
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
    expect(find.text('API-ключ OpenRouter'), findsOneWidget);
    expect(find.text('Громкость голоса'), findsNothing);
    if (const bool.fromEnvironment('INTRO')) await snap('key', 2);
    await t.tap(find.text('Отмена'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    await t.tap(find.text('Пропустить'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 700));
    await t.pump();
    expect(find.byType(AtlasIntro), findsNothing);
    await t.pumpWidget(app());
    await t.pump();
    expect(find.byType(AtlasIntro), findsNothing);
    expect(find.text('Чем помочь?'), findsOneWidget);
    expect(find.text('Пропустить'), findsNothing);
  });
  testWidgets('Assistant overlay bypasses intro without consuming it', (
    t,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await t.pumpWidget(
      Atlas(showIntro: true, keyValue: '', prefs: prefs, assist: true),
    );
    await t.pump(const Duration(milliseconds: 600));
    expect(find.byType(AtlasIntro), findsNothing);
    expect(prefs.containsKey(introFlag), false);
  });
}
