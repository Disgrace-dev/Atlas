import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:jarvis/main.dart';
import 'package:jarvis/studio.dart';
import 'package:jarvis/personal.dart';

import 'package:flutter/services.dart';
import 'package:jarvis/orb.dart';
import 'package:jarvis/router.dart' as ai;

class UnstructuredDesign extends ai.Router {
  UnstructuredDesign() : super('fake');
  @override
  Future<Map<String, dynamic>> chat(
    String model,
    List<Map<String, dynamic>> messages,
    bool tools,
  ) async => {'content': 'Готово! {"style":{invalid}'};
}

void main() {
  test('Pad backspace deletes selected text or one complete character', () {
    final field = TextEditingController(text: 'Тест👨‍👧');
    erasePadSelection(field);
    expect(field.text, 'Тест');
    field.selection = const TextSelection(baseOffset: 1, extentOffset: 3);
    erasePadSelection(field);
    expect(field.text, 'Тт');
    field.dispose();
  });
  testWidgets(
    'Studio accepts dictation and previews winter when model JSON is broken',
    (t) async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final calls = <String>[];
      messenger.setMockMethodCallHandler(phone, (call) async {
        calls.add(call.method);
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(phone, null));
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DesignChat(Personal(), router: UnstructuredDesign()),
          ),
        ),
      );
      await t.tap(
        find.byWidgetPredicate((w) => w is Press && w.tip == 'Диктовка'),
      );
      await t.pump();
      expect(calls, contains('dictate'));
      const winter =
          'Сделай зимнее оформление со стальным акцентом, лёгким снегом и ледяной сферой.';
      expect(studioSpeech?.call(const MethodCall('final', winter)), true);
      await t.pump();
      expect(studioSpeech, isNull);
      expect(
        t.widget<TextField>(find.byType(TextField)).controller!.text,
        winter,
      );
      await t.tap(
        find.byWidgetPredicate((w) => w is Press && w.tip == 'Отправить'),
      );
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      expect(find.text('Посмотреть в Студии'), findsOneWidget);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets('Program search works with a long list on small screens', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(340, 620);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (c) => TextButton(
              onPressed: () => remotePanel(
                c,
                AtlasPeer('192.168.10.2', 'demo', 'demo'),
                List.generate(300, (i) => 'Program $i'),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Open'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'program 299');
    await t.pump();
    expect(find.text('Program 299'), findsOneWidget);
    await t.tap(find.text('Program 299'));
    await t.pump();
    expect(find.text('Применить громкость'), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
  });

  test('Winter prompt survives malformed or wrapped output', () {
    const text =
        'Сделай зимнее оформление со стальным акцентом, лёгким снегом и ледяной сферой.';
    for (final raw in [
      'Тема готова',
      '<think>{}</think> пример {} ответ {"mood":"custom","style":{"blur":"75%","secret":true,}} готово',
    ]) {
      final obj = readDesign(raw);
      final p = designPatch(obj, text, Personal());
      expect(p['season'], 2);
      expect(p['density'], .25);
      expect(p['color'], 4);
      expect(p['rgb'], isNotNull);
      expect(p.containsKey('secret'), false);
      if (raw.startsWith('<')) expect(p['blur'], .75);
    }
    expect(readDesign('Какой цвет?')['question'], 'Какой цвет?');
  });
  testWidgets('Single, double, drag and scroll are mutually exclusive', (
    t,
  ) async {
    final actions = <String>[];
    final scroll = <double>[];
    final point = ValueNotifier<Offset?>(null);
    await t.pumpWidget(
      MaterialApp(
        home: PadSurface(
          point: point,
          onAction: (k, v) {
            actions.add(k);
            if (k == "scroll") scroll.add(v.dy);
            if (k == "scrollX") scroll.add(v.dx);
          },
        ),
      ),
    );
    final pad = find.byType(PadSurface);
    await t.tap(pad);
    await t.pump(const Duration(milliseconds: 300));
    await t.tap(pad);
    await t.pump(const Duration(milliseconds: 80));
    await t.tap(pad);
    await t.pump(const Duration(milliseconds: 300));
    expect(actions, ['left', 'right']);
    actions.clear();
    final first = await t.startGesture(const Offset(100, 100), pointer: 12);
    final second = await t.startGesture(const Offset(180, 100), pointer: 13);
    await first.moveBy(const Offset(0, 20));
    await second.moveBy(const Offset(0, 20));
    await first.moveBy(const Offset(0, -22));
    await second.moveBy(const Offset(0, -22));
    await second.up();
    await first.up();
    await t.pump(const Duration(milliseconds: 300));
    expect(actions.toSet(), {'scroll'});
    expect(scroll.first, 120);
    expect(scroll.last, -120);
    actions.clear();
    scroll.clear();
    final a = await t.startGesture(const Offset(140, 90), pointer: 14);
    final b = await t.startGesture(const Offset(170, 90), pointer: 15);
    for (final x in [20.0, -22.0]) {
      await a.moveBy(Offset(x, 2));
      await b.moveBy(Offset(x, 1));
    }
    await a.up();
    await b.up();
    await t.pump(const Duration(milliseconds: 300));
    expect(actions.toSet(), {'scrollX'});
    expect(scroll.first, 120);
    expect(scroll.last, -120);
    actions.clear();
    await t.drag(pad, const Offset(90, 0));
    await t.pump(const Duration(milliseconds: 300));
    expect(actions, isNotEmpty);
    expect(actions.toSet(), {'move'});
  });
}
