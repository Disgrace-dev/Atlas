import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:jarvis/orb.dart';
import 'package:jarvis/personal.dart';
import 'package:jarvis/studio.dart';

void main() {
  test(
    'Legacy custom colors apply only to the orb, both survive switching back',
    () {
      final style = Personal(
        '{"rgb":4279312947,"secondary":4281558681,"color":2}',
      );
      expect(style.ownColors, true);
      expect(style.look.primary, const Color(0xff112233));
      style.data['ownColors'] = false;
      expect(style.look.primary, isNull);
      expect(style.look.secondary, isNull);
      style.data['color'] = 1;
      final saved = Personal()..applyStudio(style);
      expect(saved.look.tint, 0);
      saved.data['ownColors'] = true;
      expect(saved.look.primary, const Color(0xff112233));
      expect(saved.look.secondary, isNotNull);
    },
  );
  testWidgets('Drag across tiles and down a row without lifting', (t) async {
    final selections = <int>[];
    await t.pumpWidget(
      MaterialApp(home: Scaffold(body: StyleChoices(modes, 0, selections.add))),
    );
    final g = await t.startGesture(t.getCenter(find.text('Классика')));
    await g.moveBy(const Offset(40, 0));
    await t.pump();
    await g.moveTo(t.getCenter(find.text('Плазма')));
    await t.pump();
    await g.moveTo(t.getCenter(find.text('Нейроны')));
    await t.pump();
    await g.up();
    expect(selections, [1, 4]);
  });
  testWidgets('Particle layer finishes on theme disable', (t) async {
    final p = Personal()..data['season'] = 2;
    Future<void> draw() => t.pumpWidget(
      Directionality(textDirection: TextDirection.ltr, child: Festive(p)),
    );
    await draw();
    final particles = find.descendant(
      of: find.byType(Festive),
      matching: find.byType(CustomPaint),
    );
    expect(particles, findsOneWidget);
    p.data['season'] = 4;
    await draw();
    expect(particles, findsNWidgets(2));
    await t.pump(const Duration(milliseconds: 1700));
    expect(particles, findsOneWidget);
    p.data['season'] = 0;
    await draw();
    expect(particles, findsOneWidget);
    await t.pump(const Duration(milliseconds: 1700));
    expect(particles, findsNothing);
  });
}
