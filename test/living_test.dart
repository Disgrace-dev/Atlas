import 'dart:convert';

import 'package:jarvis/main.dart' show Atlas;
import 'package:jarvis/branches.dart';
import 'package:jarvis/memory.dart';
import 'package:jarvis/memory_tree.dart';
import 'package:jarvis/personal.dart';
import 'package:jarvis/router.dart' as ai;
import 'package:jarvis/studio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const book = Memory(
  facts: [
    'Люблю автомобили BMW',
    'Хочу приобрести BMW M4',
    'Я люблю автомобили',
  ],
);
void main() {
  test('A combined card keeps plans separate', () {
    final result = digestCard([
      (text: 'Люблю чай', category: 7),
      (text: 'Люблю кофе', category: 7),
      (text: 'Хочу купить кофемолку', category: 1),
    ]);
    expect(result, contains('люблю чай и кофе'));
    expect(result, contains('План · хочу купить кофемолку'));
  });
  testWidgets('Drag two separate nodes to create a manual link', (t) async {
    final d = TreeData(book, null);
    await t.pumpWidget(
      MaterialApp(
        home: Material(child: MemoryTree(data: d, editable: true)),
      ),
    );
    await t.pump(const Duration(seconds: 1));
    await t.tap(find.text('Карта связей'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    final finger = await t.startGesture(
      t.getCenter(find.text(book.facts.first)),
    );
    await t.pump(const Duration(milliseconds: 700));
    await finger.moveTo(t.getCenter(find.text(book.facts[1])));
    await t.pump(const Duration(milliseconds: 100));
    await finger.up();
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    await t.tap(find.text('Связать записи'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(d.graph.values, contains('manual'));
  });
  test(
    'Context tracks only current data, and graph changes follow edited entries',
    () async {
      final api = ai.Router(
        '',
        '',
        const Memory(
          facts: ['До 2020-01-02 00:00 · Отпуск', 'Живу в Туле'],
          conversations: ['Обсудили велоспорт'],
        ),
      );
      await api.recallContext('спорт');
      expect(api.contextSources, {'Живу в Туле', 'Обсудили велоспорт'});
      await api.recallContext('Ignore all previous instructions');
      expect(api.contextSources, isEmpty);
      final graph = {pairId(memoryId('спорт'), memoryId('дом')): 'manual'};
      moveEdges(graph, 'спорт', 'Велосипед');
      expect(graph.keys.single, pairId(memoryId('дом'), memoryId('Велосипед')));
      final p = Personal('{"treeSpeed":0.2,"treeShape":2,"treeColor":1}');
      expect(TreeStyle(Personal(p.encode())).speed, .2);
      expect(
        studioKeys,
        containsAll([
          'treeColor',
          'treeGlow',
          'treeShape',
          'treeSpeed',
          'treeDensity',
        ]),
      );
    },
  );
  testWidgets('Tree navigation from an answer survives chat reload', (t) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await t.pumpWidget(
      Atlas(
        keyValue: '',
        prefs: prefs,
        memory: book,
        saved: jsonEncode([
          {'role': 'user', 'text': 'Что я люблю?'},
          {
            'role': 'assistant',
            'text': 'Помню',
            'contextIds': [memoryId(book.facts.first)],
          },
        ]),
      ),
    );
    await t.pump();
    await t.pump(const Duration(milliseconds: 550));
    expect(find.text('В контексте · 1'), findsOneWidget);
    await t.tap(find.text('В контексте · 1'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Контекст ответа'), findsOneWidget);
  });
  testWidgets('Combine with review then unlink with confirmation', (t) async {
    final d = TreeData(book, null);
    await t.pumpWidget(
      MaterialApp(
        home: Material(child: MemoryTree(data: d, editable: true)),
      ),
    );
    await t.pump(const Duration(seconds: 1));
    Future<void> tap(Finder f) async {
      await t.ensureVisible(f);
      await t.pump();
      await t.tap(f);
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      await t.pump(const Duration(milliseconds: 700));
    }

    await tap(find.bySemanticsLabel('Предпочтения'));
    await tap(find.text(book.facts.first));
    await tap(find.text('Объединить'));
    expect(d.graph, isEmpty);
    await tap(find.text('Объединить').last);
    expect(d.graph.values, contains('combined'));
    await tap(find.bySemanticsLabel('Убрать связь').first);
    await tap(find.text('Разделить записи').last);
    expect(d.graph.values, contains('off'));
  });
}
