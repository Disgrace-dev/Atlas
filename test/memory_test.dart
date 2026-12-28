import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jarvis/main.dart';
import 'package:jarvis/memory.dart';
import 'package:jarvis/router.dart' as api;
import 'package:shared_preferences/shared_preferences.dart';

class Probe extends api.Router {
  Probe(Memory m) : super('', '', m);
  String sent = '';
  @override
  Future<api.Json> chat(
    String model,
    List<api.Json> messages,
    bool tools,
  ) async {
    sent = messages.first['content'];
    return {'content': 'ok'};
  }
}

void main() {
  test('Manual edits deduplicate and survive restart', () {
    final m = Memory.fromDraft(true, false, [
      ' Я люблю джаз ',
      '',
      'я люблю  джаз',
      'Мой кот Барс',
    ]);
    final restored = Memory.decode(m.encode());
    expect(restored.facts, ['Я люблю джаз', 'Мой кот Барс']);
    expect(restored.writable, false);
    expect(restored.context, contains('Мой кот Барс'));
    expect(
      Memory.fromDraft(
        true,
        true,
        List.generate(31, (i) => 'Факт $i'),
      ).writable,
      false,
    );
  });
  test('Only explicit source text is eligible', () {
    const m = Memory(facts: ['Я люблю джаз']);
    expect(m.check('мой кот Барс', 'Привет, мой кот Барс'), isNull);
    expect(m.check('Мой кот Том', 'Привет'), isNotNull);
    expect(m.check('я люблю джаз', 'Я люблю джаз'), isNotNull);
    expect(m.check('я из Москвы', 'Не запоминай, я из Москвы'), isNotNull);
    expect(m.check('пароль 123', 'пароль 123'), isNotNull);
  });
  test(
    'Read only and disabled modes prevent writes and control outgoing context',
    () async {
      for (final enabled in [false, true]) {
        final bot = Probe(
          Memory(enabled: enabled, learn: false, facts: ['Я люблю джаз']),
        );
        await bot.ask(
          [
            {'role': 'user', 'content': 'Что послушать?'},
          ],
          false,
          (_, _) async => fail('unexpected write'),
        );
        expect(bot.sent.contains('Я люблю джаз'), enabled);
        expect(bot.activeTools.toString(), isNot(contains('remember')));
      }
    },
  );
  testWidgets('Edit, add, save and delete a personal fact', (t) async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await t.pumpWidget(
      Atlas(
        keyValue: '',
        prefs: prefs,
        memory: const Memory(facts: ['Я люблю рок']),
      ),
    );
    Future<void> tap(Finder f) async {
      await t.tap(f);
      await t.pump();
      await t.pump(const Duration(milliseconds: 700));
    }

    Future<void> reveal(Finder f) async {
      await Scrollable.ensureVisible(t.element(f), alignment: 0.4);
      await t.pump();
    }

    await tap(find.bySemanticsLabel('Меню чата'));
    await tap(find.text('Память'));
    final add = find.text('Добавить факт');
    await reveal(add);
    await t.enterText(
      find.byWidgetPredicate(
        (w) => w is EditableText && w.controller.text == 'Я люблю рок',
      ),
      'Я люблю джаз',
    );
    await reveal(add);
    await tap(add);
    await t.enterText(
      find
          .byType(EditableText)
          .at(find.byType(EditableText).evaluate().length - 1),
      'Мой кот Барс',
    );
    await tap(find.bySemanticsLabel('Сохранить'));
    await t.pump();
    expect(Memory.decode((await vault.read(key: 'memory.v1'))!).facts, [
      'Я люблю джаз',
      'Мой кот Барс',
    ]);
    await tap(find.bySemanticsLabel('Меню чата'));
    await tap(find.text('Память'));
    final remove = find.bySemanticsLabel('Удалить факт').first;
    await reveal(remove);
    await tap(remove);
    await tap(find.bySemanticsLabel('Сохранить'));
    await t.pump();
    expect(Memory.decode((await vault.read(key: 'memory.v1'))!).facts, [
      'Мой кот Барс',
    ]);
  });
}
