import 'dart:io';
import 'dart:ui' show ImageByteFormat;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:jarvis/memory.dart';
import 'package:jarvis/memory_tree.dart';
import 'package:jarvis/orb.dart';

const sample = Memory(
  facts: [
    'Меня зовут Андрей',
    'Живу в Брянске',
    'Люблю кататься на велосипеде',
    'Каждое утро катаюсь на велосипеде',
    'Мой друг Илья',
    'Проект Атлас',
    'До 2099-01-12 20:00 · На встрече',
    'До 2001-01-12 20:00 · Старая запись',
    ' ',
  ],
  conversations: ['Как починить тормоза на велосипеде?', 'Маршрут до дома'],
);
void main() {
  test('Only current records and genuine links', () {
    final data = TreeData(sample, null);
    expect(data.items, hasLength(9));
    expect(data.branches, hasLength(7));
    expect(data.links(data.branches[7]!.first), hasLength(2));
    final changes = TreeData(
      const Memory(
        facts: ['Живу в Москве', 'Живу в Брянске', 'Люблю пешие прогулки'],
      ),
      (_, _) => true,
    );
    expect(
      changes.links(changes.items.first).values,
      containsAll(['Возможное расхождение', 'Близко по смыслу']),
    );
  });
  testWidgets('Explore branches, follow links, return to the chosen record', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 780);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.view.resetPhysicalSize);
    final key = GlobalKey();
    final font = FontLoader('Inter')
      ..addFont(rootBundle.load('assets/Inter.ttf'));
    await t.runAsync(font.load);
    Future<void> capture(String name) async {
      if (!const bool.fromEnvironment('PREVIEW')) return;
      await t.runAsync(() async {
        final boundary =
            key.currentContext!.findRenderObject() as RenderRepaintBoundary;
        final img = await boundary.toImage(pixelRatio: 2);
        final png = await img.toByteData(format: ImageByteFormat.png);
        await File('build/$name.png').writeAsBytes(png!.buffer.asUint8List());
        img.dispose();
      });
    }

    TreeItem? result;
    await t.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Inter'),
          home: Builder(
            builder: (c) => Material(
              child: GestureDetector(
                onTap: () async {
                  result = await openMemoryTree(
                    c,
                    memory: sample,
                    related: null,
                    look: const OrbLook(),
                    fraction: 1,
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    Future<void> tap(Finder f) async {
      await t.tap(f);
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      await t.pump(const Duration(seconds: 1));
    }

    await tap(find.text('Open'));
    await capture('Tree');
    await tap(find.bySemanticsLabel('Предпочтения'));
    await tap(find.text(sample.facts[2]));
    await capture('Links');
    expect(find.textContaining('Общие слова'), findsNWidgets(2));
    await tap(find.text(sample.conversations.first));
    await tap(find.bySemanticsLabel('Назад'));
    await tap(find.text('Открыть в памяти'));
    expect(result?.text, sample.facts[2]);
  });
  testWidgets('Empty and compact trees', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 380);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.view.resetPhysicalSize);
    for (final memory in [const Memory(), sample]) {
      await t.pumpWidget(
        MaterialApp(
          home: Material(child: MemoryTree(data: TreeData(memory, null))),
        ),
      );
      await t.pump(const Duration(seconds: 1));
      expect(t.takeException(), isNull);
      if (memory.facts.isEmpty) {
        expect(find.text('Пока нет ветвей'), findsOneWidget);
      }
    }
  });
}
