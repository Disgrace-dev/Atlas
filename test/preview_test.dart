import 'dart:io';
import 'dart:ui' show ImageByteFormat;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jarvis/main.dart';
import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoSlider, CupertinoSwitch;

void main() {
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
        await File('$name.png').writeAsBytes(png!.buffer.asUint8List());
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
    expect(find.byType(CupertinoSwitch), findsNWidgets(2));
    await tester.tap(find.byTooltip('Тише'));
    await tester.pump();
    expect(find.text('75%'), findsOneWidget);
    final center = tester.getCenter(find.byType(CupertinoSlider));
    await tester.dragFrom(center + const Offset(47, 0), const Offset(-70, 0));
    await tester.pump();
    expect(find.text('75%'), findsNothing);
    await tester.tap(find.byType(CupertinoSwitch).first);
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      tester.widget<CupertinoSwitch>(find.byType(CupertinoSwitch).first).value,
      isTrue,
    );
    await tester.tap(find.text('Отмена'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(prefs.getDouble('volume'), isNull);
    expect(tester.takeException(), isNull);
  });
}
