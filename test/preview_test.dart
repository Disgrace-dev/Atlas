import 'package:jarvis/router.dart' show labels;

import 'dart:io';
import 'dart:ui' show ImageByteFormat;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jarvis/main.dart';
import 'package:jarvis/orb.dart';

void main() {
  testWidgets(
    'Restored chat keeps sound and confirmation blocks outside taps',
    (tester) async {
      SharedPreferences.setMockInitialValues({'muted': true});
      final prefs = await SharedPreferences.getInstance();
      await tester.pumpWidget(
        Atlas(
          keyValue: '',
          prefs: prefs,
          saved: '[{"role":"user","text":"Привет"}]',
        ),
      );
      await tester.pump();
      expect(find.text('Привет'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Меню чата'));
      await tester.pumpAndSettle();
      expect(find.text('Включить звук'), findsOneWidget);
      await tester.tap(find.text('Очистить чат'));
      await tester.pumpAndSettle();
      expect(find.text('Очистить'), findsOneWidget);
      await tester.tapAt(const Offset(6, 6));
      await tester.pumpAndSettle();
      expect(find.text('Очистить'), findsOneWidget);
      await tester.tap(find.text('Отмена'));
      await tester.pumpAndSettle();
      expect(find.text('Привет'), findsOneWidget);
    },
  );
  testWidgets('Assistant enters, bounds settings, expands and dismisses', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    bool dismissed = false;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(phone, (
      call,
    ) async {
      if (call.method == 'dismiss') dismissed = true;
      return null;
    });
    await tester.pumpWidget(
      Atlas(assist: true, keyValue: 'test', prefs: prefs),
    );
    expect(find.textContaining('Коснитесь сферы'), findsNothing);
    await tester.pump();
    final bar = find.byKey(const Key('handle'));
    await tester.pump(const Duration(milliseconds: 90));
    expect(tester.getTopLeft(bar).dy, greaterThan(287));
    await tester.pump(const Duration(milliseconds: 650));
    expect(tester.getTopLeft(bar).dy, closeTo(287, 1));
    await tester.tap(find.bySemanticsLabel('Настройки'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 650));
    expect(
      tester.getTopLeft(find.byKey(const Key('settings-panel'))).dy,
      closeTo(287, 1),
    );
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      tester.getSize(find.byKey(const Key('settings-panel'))).height,
      closeTo(544 * .66, 1),
    );
    tester.view.resetViewInsets();
    await tester.pump();
    await tester.drag(find.text('Настройки'), const Offset(0, 600));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 650));
    await tester.drag(bar, const Offset(0, -155));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 650));
    expect(bar, findsNothing);
    expect(dismissed, false);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(Atlas(assist: true, keyValue: '', prefs: prefs));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 650));
    await tester.drag(bar, const Offset(0, 170));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 650));
    expect(dismissed, true);
    expect(tester.takeException(), isNull);
  });
  testWidgets('Follows platform brightness in system mode', (tester) async {
    SharedPreferences.setMockInitialValues({'appearance': 'system'});
    final prefs = await SharedPreferences.getInstance();
    final platform = tester.binding.platformDispatcher;
    addTearDown(platform.clearPlatformBrightnessTestValue);
    await tester.pumpWidget(Atlas(keyValue: '', prefs: prefs));
    platform.platformBrightnessTestValue = Brightness.light;
    await tester.pump();
    expect(dark.value, false);
    platform.platformBrightnessTestValue = Brightness.dark;
    await tester.pump();
    expect(dark.value, true);
  });
  testWidgets('Settings, volume, cancel and compact display', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final key = GlobalKey();
    for (final e in {
      'Inter': 'assets/Inter.ttf',
      'monospace': 'assets/Inter.ttf',
    }.entries) {
      final font = FontLoader(e.key)..addFont(rootBundle.load(e.value));
      await tester.runAsync(font.load);
    }
    Future<void> capture(String name) async {
      if (!const bool.fromEnvironment('PREVIEW')) return;
      await tester.runAsync(() async {
        final b =
            key.currentContext!.findRenderObject() as RenderRepaintBoundary;
        final image = await b.toImage(pixelRatio: 2);
        final png = await image.toByteData(format: ImageByteFormat.png);
        await File('v21$name.png').writeAsBytes(png!.buffer.asUint8List());
        image.dispose();
      });
    }

    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: Atlas(keyValue: '', prefs: prefs),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    for (int i = 0; i < 19; i++) {
      await tester.pump(const Duration(milliseconds: 45));
    }
    await capture('Home');
    await tester.tap(find.bySemanticsLabel('Вложения'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    await capture('Attachments');
    await tester.tapAt(const Offset(250, 160));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.bySemanticsLabel('Меню чата'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Очистить чат'), findsNothing);
    expect(find.text('Отключить звук'), findsOneWidget);
    await capture('StartMenu');
    await tester.tap(find.text('Память'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await capture('Memory');
    await tester.tap(find.bySemanticsLabel('Сохранить'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      phone,
      (call) async => null,
    );
    await tester.tap(find.byType(Orb));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Подключаю микрофон…'), findsOneWidget);
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      phone.name,
      phone.codec.encodeMethodCall(
        const MethodCall('failure', 'Не расслышал. Попробуйте ещё раз'),
      ),
      (_) {},
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Повторить'), findsOneWidget);
    await capture('Voice');
    await tester.tap(find.text('Повторить'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.bySemanticsLabel('Отменить запись'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.bySemanticsLabel('Настройки'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 650));
    await capture('Preferences');
    await Scrollable.ensureVisible(
      tester.element(find.text('Оформление')),
      alignment: .12,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    await capture('Theme');
    await Scrollable.ensureVisible(
      tester.element(find.text('API-ключ OpenRouter')),
      alignment: 0,
    );
    await tester.pump();
    expect(find.text('Имя ассистента'), findsNothing);
    expect(
      find.byWidgetPredicate((w) => w is Liquid && w.toggle),
      findsNWidgets(12),
    );
    expect(find.byType(AccessChoice), findsNothing);
    await tester.tap(find.bySemanticsLabel('Тише'));
    await tester.pump();
    expect(find.text('80%'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 220));
    await capture('Volume');
    final center = tester.getCenter(
      find.byWidgetPredicate((w) => w is Liquid && !w.toggle),
    );
    await tester.dragFrom(center + const Offset(47, 0), const Offset(-70, 0));
    await tester.pump();
    expect(find.text('80%'), findsNothing);
    await tester.tap(
      find.byWidgetPredicate((w) => w is Liquid && w.toggle).first,
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      tester
          .widget<Liquid>(
            find.byWidgetPredicate((w) => w is Liquid && w.toggle).first,
          )
          .value,
      1.0,
    );
    await tester.drag(find.text('Настройки'), const Offset(0, 600));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 650));
    expect(prefs.getDouble('volume'), isNull);
    await tester.tap(find.bySemanticsLabel('Настройки'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 650));
    await tester.tap(find.bySemanticsLabel('Тише'));
    await tester.pump();
    final firstSwitch = find
        .byWidgetPredicate((w) => w is Liquid && w.toggle)
        .first;
    await Scrollable.ensureVisible(tester.element(firstSwitch), alignment: .66);
    await tester.pump();
    await tester.drag(firstSwitch, const Offset(30, 0));
    await tester.pump();
    await tester.drag(find.text('Громкость голоса'), const Offset(0, -360));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await Scrollable.ensureVisible(
      tester.element(find.text('Системный промт')),
      alignment: .31,
    );
    await tester.pump();
    await capture('Prompt');
    await tester.tap(find.text('Системный промт'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 420));
    await capture('Expanded');
    final entry = find.textContaining('Доступ к функциям');
    await Scrollable.ensureVisible(tester.element(entry), alignment: .5);
    await tester.pump();
    await tester.tap(entry);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(AccessChoice), findsNWidgets(labels.length));
    await Scrollable.ensureVisible(
      tester.element(find.byType(AccessChoice).at(4)),
      alignment: .4,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.byType(AccessChoice).at(4));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 540));
    await capture('Access');
    await tester.tap(find.bySemanticsLabel('Готово'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await Scrollable.ensureVisible(
      tester.element(find.text('Светлая')),
      alignment: .35,
    );
    await tester.pump();
    await tester.dragFrom(
      tester.getCenter(find.text('Система')),
      const Offset(98, 0),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.bySemanticsLabel('Сохранить'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 650));
    await tester.pump();
    expect(prefs.getDouble('volume'), closeTo(.8, .001));
    expect(find.text('Выбор функций'), findsNothing);
    expect(prefs.getString('appearance'), 'light');
    expect(dark.value, false);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: Atlas(
          assist: true,
          keyValue: '',
          prefs: prefs,
          saved: '[{"role":"user","text":"Сколько заряда осталось?"},{"role":"tool","text":"","status":"Заряд 78%","name":"battery"},{"role":"assistant","text":"Осталось 78% заряда."}]',
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 650));
    await tester.tap(find.bySemanticsLabel('Меню чата'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await capture('Menu');
    expect(tester.takeException(), isNull);
  });
}
