import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jarvis/main.dart';
import 'package:jarvis/studio.dart';
import 'package:jarvis/personal.dart';
import 'package:jarvis/live.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:jarvis/orb.dart';
import 'package:jarvis/panels.dart';

void main() {
  testWidgets(
    'No vertical jump or replay between streaming and the final reply',
    (t) async {
      SharedPreferences.setMockInitialValues({'muted': true, 'typing': 1});
      FlutterSecureStorage.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        phone,
        (call) async => null,
      );
      await t.pumpWidget(
        Atlas(
          keyValue: '',
          prefs: prefs,
          saved: '[{"role":"user","text":"Тест"}]',
        ),
      );
      await t.pump();
      await t.pump(const Duration(milliseconds: 600));
      final home = t.state(find.byType(Home)) as dynamic;
      home.busy = true;
      home.partial.value = 'Плавный';
      home.changeMenu(false);
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      final start = t.getTopLeft(find.text('Плавный'));
      final row = <String, dynamic>{
        'role': 'assistant',
        'text': 'Плавный переход между сообщениями',
      };
      home.add(row);
      home.streamedRows[row] = true;
      home.revealedPrefix = 'Плавный'.length;
      home.busy = false;
      home.finishStream();
      await t.pump();
      expect(t.getTopLeft(find.text('Плавный')), start);
      await t.pump(const Duration(seconds: 2));
      expect(find.text(row['text']), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    },
  );
  test(
    'A theme changes multiple surfaces and an edit leaves other options intact',
    () {
      final initial = Personal('{"voiceRate":2,"gain":0.65,"profile":3}');
      final ocean = designPatch(
        {
          'intent': 'theme',
          'mood': 'sea',
          'style': {'profile': 6, 'gain': 0},
        },
        'Морское оформление',
        initial,
      );
      final winter = designPatch(
        {
          'style': {'season': 2},
        },
        'Зимнее оформление',
        initial,
      );
      expect(ocean['sky'], isNot(winter['sky']));
      expect(ocean['rgb'], isNot(winter['rgb']));
      expect(ocean['material'], isNot(winter['material']));
      expect(ocean.containsKey('gain'), false);
      expect(ocean.containsKey('profile'), false);
      final edit = designPatch(
        {
          'intent': 'edit',
          'style': {'glow': .15},
        },
        'Только свечение',
        initial,
      );
      expect(edit, {'glow': .15});
    },
  );
  testWidgets('Partial word is retained on the first frame of final typing', (
    t,
  ) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WordAnswer(
            'Сегодня тепло и ясно',
            const TextStyle(),
            start: 4,
            byWord: true,
            onStep: () {},
          ),
        ),
      ),
    );
    expect(find.text('Сего'), findsOneWidget);
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Сегодня тепло и ясно'), findsOneWidget);
  });
  testWidgets(
    'Return button appears far from the bottom and follows varying heights',
    (t) async {
      final c = ScrollController();
      addTearDown(c.dispose);
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ChatViewport(
              c,
              child: ListView.builder(
                controller: c,
                itemCount: 95,
                itemBuilder: (_, i) => SizedBox(
                  height: i % 3 == 0 ? 218 : 74,
                  child: Text('message $i'),
                ),
              ),
            ),
          ),
        ),
      );
      final button = find.bySemanticsLabel('К последнему сообщению');
      await t.pumpAndSettle();
      expect(button, findsOneWidget);
      await t.tap(button);
      await t.pump();
      await t.pump(const Duration(milliseconds: 220));
      expect(c.offset, greaterThan(0));
      expect(c.position.extentAfter, greaterThan(60));
      await t.pumpAndSettle();
      expect(c.position.extentAfter, lessThan(1));
      expect(button, findsNothing);
      await t.drag(find.byType(ListView), const Offset(0, 420));
      await t.pumpAndSettle();
      expect(button, findsOneWidget);
      await t.tap(button);
      await t.pump();
      await t.pump(const Duration(milliseconds: 80));
      await t.drag(find.byType(ListView), const Offset(0, 320));
      await t.pumpAndSettle();
      expect(c.position.extentAfter, greaterThan(100));
      expect(button, findsOneWidget);
    },
  );
  testWidgets('Soft profile contrast and smooth quota in either theme', (
    t,
  ) async {
    for (final theme in [true, false]) {
      dark.value = theme;
      await t.pumpWidget(
        MaterialApp(
          key: ValueKey(theme),
          home: Scaffold(
            backgroundColor: paper,
            body: Column(
              children: [
                chipAction('Профиль', () {}, filled: true),
                const QuotaReadout(23, 50),
              ],
            ),
          ),
        ),
      );
      final lum1 = quietAccent.computeLuminance(),
          lum2 = ink.computeLuminance();
      expect(
        ((theme ? lum2 : lum1) + .05) / ((theme ? lum1 : lum2) + .05),
        greaterThan(4.5),
      );
      final bar = find.byType(LinearProgressIndicator);
      expect(t.widget<LinearProgressIndicator>(bar).value, 0);
      await t.pump(const Duration(milliseconds: 160));
      expect(
        t.widget<LinearProgressIndicator>(bar).value,
        inExclusiveRange(0, .46),
      );
      await t.pumpAndSettle();
      expect(t.widget<LinearProgressIndicator>(bar).value, .46);
    }
  });
}
