import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Router;
import 'package:jarvis/live.dart';
import 'package:jarvis/orb.dart';
import 'package:jarvis/router.dart';

class Probe extends Router {
  Probe() : super('');
  final models = <String>[];
  @override
  Future<Json> chat(String model, List<Json> messages, bool tools) async {
    expect(tools, messages.last['content'] != 'Объясни, почему небо голубое');
    models.add(model);
    if (model == fast) {
      throw 'busy';
    }
    return {'content': 'ok'};
  }
}

void main() {
  test(
    'One request for conversation, one VL fallback if Lightning fails',
    () async {
      final api = Probe();
      Future<String> reply(String q) => api.ask(
        [
          {'role': 'user', 'content': q},
        ],
        true,
        (_, _) async => '',
      );
      expect(await reply('Объясни, почему небо голубое'), 'ok');
      expect(api.models, [vl]);
      api.models.clear();
      expect(await reply('Поставь таймер'), 'ok');
      expect(api.models, [fast, vl]);
    },
  );
  testWidgets('Filter animates both ways and can reverse', (t) async {
    Widget row(bool show) => MaterialApp(
      home: Center(
        child: FilterRow(
          visible: show,
          child: const SizedBox(height: 100, width: 50),
        ),
      ),
    );
    await t.pumpWidget(row(true));
    final finder = find.byType(FilterRow);
    expect(t.getSize(finder).height, 100);
    await t.pumpWidget(row(false));
    await t.pump(const Duration(milliseconds: 160));
    final h = t.getSize(finder).height;
    expect(h, inExclusiveRange(0, 100));
    await t.pumpWidget(row(true));
    await t.pumpAndSettle();
    expect(t.getSize(finder).height, 100);
    await t.pumpWidget(row(false));
    await t.pumpAndSettle();
    expect(t.getSize(finder).height, 0);
  });
  testWidgets('Word mode preserves spaces and line breaks', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WordAnswer(
            'Привет,  мир!\nКак дела?',
            const TextStyle(),
            byWord: true,
            interval: 64,
            onStep: () {},
          ),
        ),
      ),
    );
    expect(find.text('Привет,'), findsOneWidget);
    await t.pump(const Duration(milliseconds: 64));
    expect(find.text('Привет,  мир!'), findsOneWidget);
    await t.pump(const Duration(milliseconds: 200));
    expect(find.text('Привет,  мир!\nКак дела?'), findsOneWidget);
  });
  testWidgets('Volume follows quick changes and settles', (t) async {
    Widget number(int v) => MaterialApp(home: Center(child: VolumeNumber(v)));
    for (final n in [0, 20, 90, 10, 100]) {
      await t.pumpWidget(number(n));
      await t.pump(const Duration(milliseconds: 30));
    }
    await t.pumpAndSettle();
    expect(find.text('100%'), findsOneWidget);
    expect(find.byType(FractionalTranslation), findsWidgets);
  });
}
