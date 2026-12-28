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
      SharedPreferences.setMockInitialValues({'speak': false});
      final prefs = await SharedPreferences.getInstance();
      await tester.pumpWidget(
        Jarvis(
          keyValue: '',
          prefs: prefs,
          saved: '[{"role":"user","text":"Привет"}]',
        ),
      );
      await tester.pump();
      expect(find.text('Привет'), findsOneWidget);
      expect(find.byTooltip('Включить озвучку'), findsOneWidget);
      await tester.tap(find.byTooltip('Новый чат'));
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
  testWidgets('Settings, volume, cancel and compact display', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final key = GlobalKey();
    for (final e in {
      'Inter': 'assets/Inter.ttf',
      'packages/iconsax_plus/IconsaxPlusLinear':
          'packages/iconsax_plus/fonts/IconsaxPlusLinear.ttf',
    }.entries) {
      final font = FontLoader(e.key)..addFont(rootBundle.load(e.value));
      await font.load();
    }
    Future<void> capture(String name) async {
      if (!const bool.fromEnvironment('PREVIEW')) return;
      await tester.runAsync(() async {
        final b =
            key.currentContext!.findRenderObject() as RenderRepaintBoundary;
        final image = await b.toImage(pixelRatio: 2);
        final png = await image.toByteData(format: ImageByteFormat.png);
        await File('v12$name.png').writeAsBytes(png!.buffer.asUint8List());
        image.dispose();
      });
    }

    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: Jarvis(keyValue: '', prefs: prefs),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await capture('Home');
    await tester.tap(find.byTooltip('Настройки'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await capture('Preferences');
    expect(
      find.byWidgetPredicate((w) => w is Liquid && w.toggle),
      findsNWidgets(16),
    );
    await tester.tap(find.byTooltip('Тише'));
    await tester.pump();
    expect(find.text('75%'), findsOneWidget);
    final center = tester.getCenter(
      find.byWidgetPredicate((w) => w is Liquid && !w.toggle),
    );
    await tester.dragFrom(center + const Offset(47, 0), const Offset(-70, 0));
    await tester.pump();
    expect(find.text('75%'), findsNothing);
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
    await tester.tap(find.text('Отмена'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(prefs.getDouble('volume'), isNull);
    await tester.tap(find.byTooltip('Настройки'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.byTooltip('Тише'));
    await tester.pump();
    await tester.drag(
      find.byWidgetPredicate((w) => w is Liquid && w.toggle).first,
      const Offset(30, 0),
    );
    await tester.pump();
    await tester.tap(find.text('Готово'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(prefs.getDouble('volume'), closeTo(.75, .001));
    expect(prefs.getBool('fast'), true);
    expect(tester.takeException(), isNull);
  });
}
