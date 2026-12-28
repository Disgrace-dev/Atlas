import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter/widgets.dart' hide Router;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jarvis/main.dart';
import 'package:jarvis/orb.dart';
import 'package:jarvis/memory.dart';
import 'package:jarvis/router.dart';

class Probe extends Router {
  Probe() : super('', '', const Memory(), 'Вега');
  @override
  Future<Json> chat(String model, List<Json> messages, bool tools) async {
    expect(tools, isFalse);
    expect(messages.first['content'], contains('Вега'));
    expect(messages.last['content'][1]['text'], contains('Заметка'));
    return {'content': 'Ок'};
  }
}

void main() {
  testWidgets('Save the full name on explicit request', (t) async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({'confirm.remember': false});
    final prefs = await SharedPreferences.getInstance();
    await t.pumpWidget(Jarvis(keyValue: '', prefs: prefs));
    await t.enterText(
      find.byType(EditableText),
      'запомни что меня зовут андрей',
    );
    await t.pump();
    await t.tap(find.byTooltip('Отправить'));
    for (int i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
    expect(Memory.decode((await vault.read(key: 'memory.v1'))!).facts, [
      'Меня зовут Андрей',
    ]);
  });

  test('Complete name fact and update', () {
    const q = 'Запомни, что меня зовут андрей.';
    final f = Memory.contextualFact('Андрей', q);
    expect(f, 'Меня зовут Андрей');
    expect(Memory.requestedName(q), f);
    const book = Memory(facts: ['Меня зовут Илья', 'Люблю бег']);
    expect(book.check(f, q), isNull);
    expect(book.remember(f).facts, ['Люблю бег', f]);
    expect(book.check(Memory.contextualFact('Вася', q), q), isNotNull);
  });
  test('Document request excludes tools and uses assistant name', () async {
    expect(
      await Probe().describe([], 'Что написано?', null, document: 'Заметка'),
      'Ок',
    );
  });
  testWidgets('File selection and dictation remain available together', (
    t,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    t.view.physicalSize = const Size(360, 740);
    t.view.devicePixelRatio = 1;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      phone,
      (call) async => call.method == 'document'
          ? {'name': 'пример.md', 'text': 'Привет'}
          : null,
    );
    await t.pumpWidget(Jarvis(keyValue: '', prefs: prefs));
    await t.pump();
    await t.tap(find.byTooltip('Вложения'));
    for (int i = 0; i < 15; i++) {
      await t.pump(const Duration(milliseconds: 45));
    }
    expect(find.text('Галерея'), findsOneWidget);
    expect(find.text('Камера'), findsOneWidget);
    await t.tap(find.text('Файл'));
    for (int i = 0; i < 15; i++) {
      await t.pump(const Duration(milliseconds: 45));
    }
    expect(find.text('пример.md'), findsOneWidget);
    expect(find.byTooltip('Отправить'), findsOneWidget);
    await t.tap(find.byTooltip('Диктовать'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 550));
    expect(find.text('Подключаю микрофон…'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  testWidgets('Muted controls and name selection', (t) async {
    SharedPreferences.setMockInitialValues({'muted': true});
    final prefs = await SharedPreferences.getInstance();
    await t.pumpWidget(Jarvis(keyValue: '', prefs: prefs));
    await t.pump();
    await t.tap(find.byTooltip('Настройки'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
    final slider = find.byWidgetPredicate((w) => w is Liquid && !w.toggle);
    expect(t.widget<Liquid>(slider).value, 0);
    expect(
      t
          .widget<IgnorePointer>(
            find
                .ancestor(of: slider, matching: find.byType(IgnorePointer))
                .first,
          )
          .ignoring,
      isTrue,
    );
    final name = find.text('Имя ассистента');
    await Scrollable.ensureVisible(t.element(name), alignment: .1);
    await t.pump();
    await t.tap(name);
    await t.pump();
    await t.pump(const Duration(milliseconds: 700));
    await t.tap(find.text('Вега'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 700));
    await t.tap(find.byTooltip('Сохранить'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
    expect(prefs.getString('assistantName'), 'Вега');
    expect(prefs.getDouble('volume'), .85);
  });
  testWidgets('Copy marks only the chosen answer and reverts', (t) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => null,
    );
    await t.pumpWidget(
      Jarvis(
        keyValue: '',
        prefs: prefs,
        saved:
            '[{"role":"assistant","text":"А"},{"role":"assistant","text":"Б"}]',
      ),
    );
    await t.pump();
    final buttons = find.byTooltip('Копировать');
    await t.tap(buttons.first);
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('Скопировано'), findsNothing);
    String glyph(Finder f) => t
        .widget<MotionIcon>(
          find.descendant(of: f, matching: find.byType(MotionIcon)),
        )
        .icon;
    expect(glyph(buttons.first), I.done);
    expect(glyph(buttons.last), I.doc_on_doc);
    await t.pump(const Duration(seconds: 2));
    await t.pump();
    expect(glyph(buttons.first), I.doc_on_doc);
  });
}
