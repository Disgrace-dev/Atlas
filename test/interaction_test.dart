import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:jarvis/actions.dart';
import 'package:jarvis/live.dart';
import 'package:jarvis/orb.dart';

void main() {
  test('Four offline tools', () {
    expect(
      runLocal('fuel_cost', {
        'km': 250,
        'litersPer100km': 8,
        'pricePerLiter': 60,
      }),
      '20 л · стоимость 1200',
    );
    expect(runLocal('running_pace', {'km': 5, 'minutes': 27.5}), '5:30 мин/км');
    expect(
      runLocal('download_time', {'megabytes': 750, 'megabitsPerSecond': 10}),
      startsWith('0 ч 10 мин'),
    );
    expect(
      runLocal('scale_recipe', {
        'amount': 300,
        'oldServings': 4,
        'newServings': 6,
      }),
      '450',
    );
  });
  testWidgets('Graphemes and tap to reveal', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WordAnswer('Я👩‍🚀здесь', const TextStyle(), onStep: () {}),
        ),
      ),
    );
    expect(find.text('Я'), findsOneWidget);
    await t.pump(const Duration(milliseconds: 25));
    expect(find.text('Я👩‍🚀'), findsOneWidget);
    await t.tap(find.text('Я👩‍🚀'));
    await t.pump();
    expect(find.text('Я👩‍🚀здесь'), findsOneWidget);
  });
  testWidgets('Photo opens, zooms and closes', (t) async {
    final bytes = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAAC0lEQVQYV2NgAAIAAAUAAarVyFEAAAAASUVORK5CYII=',
    );
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(body: Center(child: ChatPhoto(bytes))),
      ),
    );
    await t.runAsync(
      () =>
          precacheImage(MemoryImage(bytes), t.element(find.byType(ChatPhoto))),
    );
    await t.pump();
    await t.tap(find.byType(ChatPhoto));
    await t.pumpAndSettle();
    final view = find.byType(InteractiveViewer);
    expect(view, findsOneWidget);
    await t.tap(view);
    await t.pump(const Duration(milliseconds: 80));
    await t.tap(view);
    await t.pumpAndSettle();
    expect(
      t
          .widget<InteractiveViewer>(view)
          .transformationController!
          .value
          .getMaxScaleOnAxis(),
      greaterThan(2),
    );
    await t.tap(find.bySemanticsLabel('Закрыть фото'));
    await t.pumpAndSettle();
    expect(view, findsNothing);
  });
  testWidgets('Access row bounces without stretching', (t) async {
    bool ask = false;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: SizedBox(
              width: 250,
              child: StatefulBuilder(
                builder: (_, update) =>
                    AccessChoice('Таймер', ask, (v) => update(() => ask = v)),
              ),
            ),
          ),
        ),
      ),
    );
    final row = find.byType(AccessChoice);
    await t.tap(row);
    await t.pump();
    await t.pump(const Duration(milliseconds: 180));
    final peak = t.getSize(row);
    await t.pumpAndSettle();
    expect(peak.height, greaterThan(t.getSize(row).height));
    expect(peak.width, t.getSize(row).width);
    await t.tap(find.text('С подтверждением'));
    await t.pumpAndSettle();
    expect(ask, true);
  });
}
