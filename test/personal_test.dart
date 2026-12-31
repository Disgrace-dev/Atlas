import 'dart:io';
import 'dart:ui' show ImageByteFormat;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:jarvis/main.dart';
import 'package:jarvis/personal.dart';
import 'package:jarvis/orb.dart';
import 'package:jarvis/suggestions.dart';

void main() {
  test('Manual cards and sound choices survive round trip', () {
    final p = Personal();
    p.data.addAll({
      'fixed': 1,
      'cards': [5, 8, 2, 4],
      'on.send': false,
      'length': 2,
      'pace': 2,
      'profile': 2,
      'gain': .25,
      'color': 3,
    });
    final copy = Personal(p.encode());
    expect(copy.home(1).first, Personal.options[5]);
    expect(copy.home(2), copy.home(0));
    expect(copy.enabled('send'), false);
    expect(copy.volume, .25);
    expect(copy.look.tint, 3);
    expect(copy.length, contains('подробно'));
    expect(copy.budget(false), lessThan(Personal().budget(false)));
  });
  testWidgets('Drag picks a segment, vertical scrolling leaves it alone', (
    t,
  ) async {
    int current = 0;
    await t.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: const MediaQueryData(),
          child: Center(
            child: SizedBox(
              width: 330,
              child: StatefulBuilder(
                builder: (_, set) => OptionStrip(
                  'Показать',
                  const ['Все', 'Сразу', 'С запросом'],
                  current,
                  (i) => set(() => current = i),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await t.drag(find.text('Все'), const Offset(218, 0));
    await t.pumpAndSettle();
    expect(current, 2);
    await t.drag(find.text('Сразу'), const Offset(0, 100));
    await t.pumpAndSettle();
    expect(current, 2);
    await t.drag(find.text('С запросом'), const Offset(-110, 0));
    await t.pumpAndSettle();
    expect(current, 1);
  });
  testWidgets('Personalization in settings, preview, discard and persist', (
    t,
  ) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    SharedPreferences.setMockInitialValues({
      'muted': true,
      'appearance': 'dark',
    });
    FlutterSecureStorage.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final key = GlobalKey();
    final font = FontLoader('Inter')
      ..addFont(rootBundle.load('assets/Inter.ttf'));
    await t.runAsync(font.load);
    dark.value = true;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(phone, (
      call,
    ) async {
      return null;
    });
    await t.pumpWidget(
      RepaintBoundary(
        key: key,
        child: Atlas(keyValue: '', prefs: prefs),
      ),
    );
    Future<void> wait() async {
      await t.pump();
      await t.pump(const Duration(milliseconds: 620));
      await t.pump();
    }

    Future<void> move(Finder f, [double align = .35]) async {
      await Scrollable.ensureVisible(t.element(f), alignment: align);
      await wait();
    }

    Future<void> tap(Finder f) async {
      await move(f);
      await t.tap(f);
      await wait();
    }

    Future<void> snap(String name) async {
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
    await tap(find.bySemanticsLabel('Настройки'));
    await tap(find.bySemanticsLabel('Янтарный'));
    await move(find.text('Оформление'), .06);
    await snap('Accent');
    expect(accentIndex.value, 2);
    await tap(find.text('Студия'));
    await tap(find.text('Орбиты'));
    await move(find.text('Сфера'), .04);
    await snap('Sphere');
    await tap(find.text('Свой цвет'));
    await move(find.text('Цвет сферы'), .04);
    await snap('Tint54');
    await tap(find.text('Как в приложении'));
    await move(find.text('Звуки'), .08);
    await tap(find.text('Crystal').first);
    await move(find.text('Звуки'), .05);
    await snap('Sounds');
    expect(
      find.bySemanticsLabel('Свой звук · Отправка сообщения'),
      findsNothing,
    );
    await move(find.text('Карточки'), .08);
    await tap(find.text('Мой набор'));
    await tap(
      find.descendant(
        of: find.byType(PersonalPanel),
        matching: find.text('Камера'),
      ),
    );
    await move(find.text('Карточки'), .05);
    await snap('Deck');
    await move(find.text('Чат'), .05);
    await tap(find.text('Океан'));
    await move(find.text('Чат'), .05);
    await snap('Style');
    await tap(find.bySemanticsLabel('Применить студию'));
    await wait();
    final applied = Personal(prefs.getString(Personal.key));
    expect(applied.tone('send'), 1);
    expect(applied.home(0).first.$2, 'Камера');
    expect(applied.look.shape, 2);
    await tap(find.text('Подробно'));
    await move(find.text('Системный промт'), .13);
    await snap('Length');

    await move(find.text('Доступы'), .25);
    await snap('AndroidLinks');
    await tap(find.bySemanticsLabel('Сохранить'));
    final v = Personal(prefs.getString(Personal.key));
    expect(v.index('profile'), 1);
    expect(v.data.containsKey('file.send'), false);
    expect(v.look.tint, 2);
    expect(v.look.shape, 2);
    expect(v.index('length'), 2);
    expect(v.home(0).first.$2, 'Камера');
    expect(
      t.widget<SuggestionCard>(find.byType(SuggestionCard).first).entry.$2,
      'Камера',
    );
    await snap('CustomHome');
    await t.tap(find.byKey(const Key('composer-surface')));
    await t.pump();
    await t.pump();
    await t.enterText(
      find.byType(EditableText),
      'Агент, Подготовь меня к поездке',
    );
    await wait();
    await snap('Agent54');
    await t.tap(find.text('Агент'));
    await wait();
    expect(
      t.widget<EditableText>(find.byType(EditableText)).controller.text,
      'Подготовь меня к поездке',
    );
    await tap(find.bySemanticsLabel('Настройки'));
    await tap(find.text('Кратко'));
    await t.drag(find.text('Настройки'), const Offset(0, 600));
    await wait();
    expect(Personal(prefs.getString(Personal.key)).index('length'), 2);
  });
}
