import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jarvis/system_links.dart';

void main() {
  testWidgets(
    'Only confirmed Android grants collapse and revocation restores rows',
    (t) async {
      var assistant = false, overlay = false;
      const channel = MethodChannel('jarvis/actions');
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        (c) async => switch (c.method) {
          'isAssistant' => assistant,
          'canDrawOverlays' => overlay,
          _ => true,
        },
      );
      addTearDown(
        () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );
      await t.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [SystemLinks(), Text('Сбросить настройки')],
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      final row = find.text('Ассистент по умолчанию');
      final reset = find.text('Сбросить настройки');
      await t.tap(row);
      await t.pumpAndSettle();
      expect(row, findsOneWidget);
      Future<void> resume() async {
        t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await t.pump();
        await t.pump();
      }

      final before = t.getTopLeft(reset).dy;
      assistant = true;
      await resume();
      await t.pump(const Duration(milliseconds: 140));
      final mid = t.getTopLeft(reset).dy;
      await t.pumpAndSettle();
      expect(mid, lessThan(before));
      expect(mid, greaterThan(t.getTopLeft(reset).dy));
      expect(row, findsNothing);
      expect(find.text('Подтверждения поверх приложений'), findsOneWidget);
      overlay = true;
      await resume();
      await t.pumpAndSettle();
      expect(find.text('Настройки Android'), findsNothing);
      assistant = false;
      await resume();
      await t.pumpAndSettle();
      expect(row, findsOneWidget);
    },
  );
}
