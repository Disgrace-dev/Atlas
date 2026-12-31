import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jarvis/main.dart';
import 'package:jarvis/memory.dart';
import 'package:jarvis/orb.dart';

void main() {
  testWidgets('A slider reports only multiples of five and reaches both ends', (
    t,
  ) async {
    final values = <double>[];
    await t.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox(width: 256, child: Liquid(.4, values.add)),
        ),
      ),
    );
    final start = t.getTopLeft(find.byType(Liquid)) + const Offset(5, 24);
    final g = await t.startGesture(start);
    for (int i = 1; i <= 86; i++) {
      await g.moveTo(start + Offset(i * 3, 0));
      await t.pump(const Duration(milliseconds: 10));
    }
    await g.up();
    await t.pump();
    expect(values, contains(0));
    expect(values.last, 1);
    expect(values.every((v) => v == step5(v)), isTrue);
  });
  test('Surface alpha changes without fading text or icons', () {
    final before = ink;
    expect(panelColor(tile, 0), tile);
    expect(panelColor(tile, 1).a, closeTo(.48, .001));
    expect(ink, before);
  });
  testWidgets(
    'Narrow memory panel keeps the edited pin and clears filter on add',
    (t) async {
      t.view.physicalSize = const Size(340, 740);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      FlutterSecureStorage.setMockInitialValues({});
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await t.pumpWidget(
        Atlas(
          keyValue: '',
          prefs: prefs,
          memory: const Memory(
            facts: ['Я люблю чай', 'Я учусь в Москве'],
            pins: {'Я люблю чай'},
          ),
        ),
      );
      Future<void> wait() async {
        await t.pump();
        await t.pump(const Duration(milliseconds: 700));
        await t.pump();
      }

      Future<void> tap(Finder f) async {
        await t.ensureVisible(f);
        await wait();
        await t.tap(f);
        await wait();
      }

      await wait();
      await tap(find.bySemanticsLabel('Меню чата'));
      await tap(find.text('Память'));
      final query = find
          .descendant(
            of: find.byKey(const Key('settings-panel')),
            matching: find.byType(EditableText),
          )
          .first;
      await t.enterText(query, 'чай');
      await wait();
      expect(find.byType(MemoryLine), findsOneWidget);
      await t.enterText(
        find.descendant(
          of: find.byType(MemoryLine),
          matching: find.byType(EditableText),
        ),
        'Я люблю чай с мятой',
      );
      await wait();
      await tap(find.text('Добавить факт'));
      expect(t.widget<EditableText>(query).controller.text, isEmpty);
      expect(find.byType(MemoryLine), findsNWidgets(3));
      await tap(find.bySemanticsLabel('Сохранить'));
      const vault = FlutterSecureStorage();
      final saved = Memory.decode((await vault.read(key: 'memory.v1'))!);
      expect(saved.pins, contains('Я люблю чай с мятой'));
      expect(saved.facts, hasLength(2));
    },
  );
}
