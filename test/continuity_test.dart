import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jarvis/main.dart';
import 'package:jarvis/memory.dart';
import 'package:jarvis/orb.dart';

void main() {
  test('Legacy memory, continuity controls and relevance', () {
    var m = Memory.decode(
      '{"enabled":true,"learn":true,"facts":["Я люблю чай"]}',
    );
    for (final name in ['телескоп', 'автобус', 'музыка', 'велосипед']) {
      m = m.archive([
        {'role': 'user', 'content': 'Выберем $name'},
        {'role': 'assistant', 'content': 'Обсудим $name'},
      ]);
    }
    m = Memory.decode(m.withFacts(['чай']).encode());
    expect(m.recall('продолжим про телескоп'), contains('телескоп'));
    expect(m.recall('продолжим про телескоп'), contains('велосипед'));
    expect(m.recall('продолжим про телескоп'), isNot(contains('музыка')));
    expect(
      Memory(
        continuity: false,
        conversations: m.conversations,
      ).recall('продолжим'),
      '',
    );
    expect(
      m.archive([
        {'role': 'user', 'content': 'не запоминай'},
      ]),
      same(m),
    );
    for (int i = 0; i < 30; i++) {
      m = m.archive([
        {'role': 'user', 'content': 'план $i'},
      ]);
    }
    expect(m.conversations.length, 24);
    expect(m.conversations.first, contains('план 29'));
  });
  testWidgets(
    'Both menu directions animate and clear forgets chat, conversations and facts',
    (t) async {
      FlutterSecureStorage.setMockInitialValues({});
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await t.pumpWidget(
        Atlas(
          keyValue: '',
          prefs: prefs,
          memory: const Memory(
            facts: ['Я люблю чай'],
            conversations: ['Старый диалог'],
          ),
          saved: '[{"role":"user","text":"Собираем рюкзак"},{"role":"assistant","text":"Положи фонарь"}]',
        ),
      );
      await t.pump();
      final menu = find.bySemanticsLabel('Меню чата');
      final mark = find.descendant(of: menu, matching: find.byType(Mark));
      for (final target in [1.0, 0.0, 1.0]) {
        await t.tap(menu);
        await t.pump();
        await t.pump(const Duration(milliseconds: 160));
        expect(t.widget<Mark>(mark).progress, inExclusiveRange(0, 1));
        await t.pumpAndSettle();
        expect(t.widget<Mark>(mark).progress, target);
      }
      expect(find.text('Новый чат'), findsNothing);
      expect(
        t.getCenter(find.text('Память')).dy,
        lessThan(t.getCenter(find.text('Отключить звук')).dy),
      );
      await t.tap(find.text('Очистить чат'));
      await t.pumpAndSettle();
      await t.tap(find.text('Очистить'));
      for (int i = 0; i < 22; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
      expect(await vault.read(key: 'chat'), isNull);
      expect(
        Memory.decode((await vault.read(key: 'memory.v1'))!).facts,
        isEmpty,
      );
      expect(
        Memory.decode((await vault.read(key: 'memory.v1'))!).conversations,
        isEmpty,
      );
    },
  );
  testWidgets('Track ends underneath knob at minimum and maximum', (t) async {
    for (final value in [0.0, 1.0]) {
      await t.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: SizedBox(
              width: 240,
              child: Liquid(value, (_) {}, key: ValueKey(value)),
            ),
          ),
        ),
      );
      final parts = t
          .widgetList<Positioned>(
            find.descendant(
              of: find.byType(Liquid),
              matching: find.byType(Positioned),
            ),
          )
          .toList();
      final center = parts.last.left! + parts.last.width! / 2;
      expect(center, value == 0 ? parts.first.left : 240 - parts.first.right!);
    }
  });
}
