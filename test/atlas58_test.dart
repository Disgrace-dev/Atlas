import 'package:flutter/services.dart';

import 'dart:convert';
import 'dart:io';
import 'dart:ui' show ImageByteFormat;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jarvis/hub.dart';
import 'package:jarvis/extras.dart';
import 'package:jarvis/main.dart';
import 'package:jarvis/panels.dart';
import 'package:jarvis/personal.dart';
import 'package:jarvis/router.dart' as ai;
import 'package:jarvis/stream_reply.dart';
import 'package:jarvis/studio.dart';
import 'package:jarvis/orb.dart';

class TrialKey extends ai.Router {
  TrialKey() : super('first');
  final used = <String>[];
  @override
  Future<Uint8List> attempt(
    String path,
    Map<String, dynamic> body,
    String token,
    String kind,
    String label,
  ) async {
    used.add(token);
    if (token == 'first') throw Hub.failure(label, 429);
    return Uint8List.fromList([1]);
  }
}

class FakeDesign extends ai.Router {
  FakeDesign() : super('demo');
  int calls = 0;
  bool cancelled = false;
  @override
  void cancel() {
    cancelled = true;
    super.cancel();
  }

  @override
  Future<Map<String, dynamic>> chat(
    String model,
    List<Map<String, dynamic>> messages,
    bool tools,
  ) async {
    expect(jsonEncode(messages), isNot(contains('PRIVATE')));
    expect(tools, isFalse);
    calls++;
    return {
      'content': calls == 1 ? '{"question":"Какой акцент выбрать?"}' : '{"message":"Добавил снег и стальной акцент.","style":{"material":3,"color":4,"season":2,"gain":0.45,"secret":"no"}}',
    };
  }
}

void main() {
  test('Only portable appearance fields survive a file or AI response', () {
    expect(
      styleFields({
        'rgb': '#112233',
        'blur': .43,
        'season': 9,
        'scene': 2,
        'backdrop': 'photo',
        'prompt': 'no',
        'length': 0,
        'gain': -1,
        'profile': '3',
        'cards': [0, 0, 1, 1],
      }),
      {'rgb': 0xff112233, 'blur': .45},
    );
    final saved = Personal('{"voiceRate":2,"color":3}')
      ..applyStudio(
        Personal('{"color":1,"voiceRate":1,"blur":0.4}'),
        accent: true,
      );
    expect(saved.data, {'voiceRate': 2, 'color': 1, 'blur': .4});
  });
  test(
    'Short replies use one segment and longer streamed text never repeats',
    () {
      final p = Phrases(group: true);
      const text =
          'Сегодня на улице тепло. Вечером пойдёт дождь. Возьмите зонт.';
      expect(p.take(text), isEmpty);
      expect(p.take(text, finalPart: true), text);
      final long = ('$text ' * 37);
      final out = StringBuffer();
      final q = Phrases(group: true);
      for (int i = 1; i <= long.length; i += 7) {
        out.write(q.take(long.substring(0, i)));
      }
      out.write(q.take(long, finalPart: true));
      expect(out.toString(), long);
    },
  );
  test(
    'Desktop phrases, explicit scope and all-or-nothing program selection',
    () {
      expect(pcCommand('Выключи ПК через 2 часа'), '@time:120');
      expect(pcCommand('Отмени выключение ПК'), '@cancelPower');
      expect(pcCommand('Громкость Firefox на ПК 35%'), '@mix:35:firefox');
      expect(pcCommand('Покажи экран ПК'), '@screen');
      expect(pcCommand('Покажи нагрузку на ПК'), '@performance');
      expect(pcCommand('Переключи окно на ПК'), '@switch');
      expect(pcCommand('Следующий слайд'), '@nextSlide');
      expect(pcCommand('Не выключай ПК через 5 минут'), isNull);
      expect(resolveApps('a и b', ['A', 'B']), ['A', 'B']);
      expect(() => resolveApps('a и c', ['A', 'B']), throwsA(isA<String>()));
    },
  );
  test('Key profiles, cooldown and separate UTC counters', () async {
    SharedPreferences.setMockInitialValues({});
    Hub.prefs = await SharedPreferences.getInstance();
    Hub.selected = 'one';
    Hub.keys = Profiles()
      ..include('one')
      ..include('two');
    expect(Hub.order('one'), ['one']);
    Hub.keys.automatic = true;
    expect(Hub.order('one'), ['one', 'two']);
    Hub.cool['one'] = DateTime.now().add(const Duration(minutes: 1));
    expect(Hub.order('one'), ['two']);
    expect(Hub.order('other'), ['other']);
    Hub.log('one', 'Fish Audio', chars: 15, attempt: true);
    Hub.log('one', 'Nemotron', attempt: true);
    await readReply(
      Stream.value(
        utf8.encode(
          'data: {"choices":[],"usage":{"prompt_tokens":12,"completion_tokens":6}}\ndata: [DONE]\n',
        ),
      ),
      (_) {},
      (u) => Hub.log('one', 'Nemotron', usage: u),
    );
    expect(Hub.stats('one')['in'], 12);
    expect(Hub.stats('one')['out'], 6);
    expect(Hub.stats('one')['requests'], 2);
    expect(Hub.stats('one')['chars'], 15);
    expect(Hub.stats('two')['requests'], isNull);
    expect(Hub.failure('Fish Audio', 429, 45), contains('45 с.'));
    expect(Profiles(Hub.keys.encode()).automatic, isTrue);
    Hub.cool.clear();
    Hub.keys = Profiles();
    Hub.selected = '';
  });
  test(
    'Automatic key rollover does not restart output that was already shown',
    () async {
      Hub.selected = 'first';
      Hub.keys = Profiles()
        ..include('first')
        ..include('second')
        ..automatic = true;
      final model = TrialKey();
      await model.speech('demo', '');
      expect(model.used, ['first', 'second']);
      await model.speech('more', '');
      expect(model.used, ['first', 'second', 'second']);
      Hub.cool.clear();
      final live = TrialKey()..emitted = true;
      await expectLater(
        live.post('chat/completions', {}),
        throwsA(contains('429')),
      );
      expect(live.used, ['first']);
      Hub.keys = Profiles();
      Hub.selected = '';
      Hub.cool.clear();
    },
  );
  testWidgets(
    'Temporary designer clarifies, previews and closes without history',
    (t) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final font = FontLoader('Inter')
        ..addFont(rootBundle.load('assets/Inter.ttf'));
      await t.runAsync(font.load);
      dark.value = true;
      SharedPreferences.setMockInitialValues({});
      Hub.prefs = await SharedPreferences.getInstance();
      final api = FakeDesign();
      final p = Personal('{"backdrop":"PRIVATE","prompt":"PRIVATE"}');
      final key = GlobalKey();
      Personal? got;
      final names = Profiles()..include('demo');
      await t.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            theme: ThemeData(fontFamily: 'Inter', brightness: Brightness.dark),
            debugShowCheckedModeBanner: false,
            home: Scaffold(
              backgroundColor: paper,
              body: Builder(
                builder: (c) => Column(
                  children: [
                    Expanded(child: Studio(p, allowSounds: false)),
                    chipAction('Дизайнер', () async {
                      got = await paperSheet<Personal>(
                        context: c,
                        isScrollControlled: true,
                        useSafeArea: true,
                        showDragHandle: true,
                        builder: (_) => DesignChat(p, router: api),
                      );
                    }),
                    chipAction(
                      'Голоса',
                      () =>
                          profilesSheet(c, names, 'demo', (_) {}, voice: true),
                    ),
                    chipAction('Данные', () => usageSheet(c, Profiles(), '')),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      Future<void> wait() async {
        await t.pump();
        await t.pump(const Duration(milliseconds: 620));
        await t.pump();
      }

      Future<void> tap(String s) async {
        await t.tap(find.text(s));
        await wait();
      }

      Future<void> shot(String name) async {
        if (!const bool.fromEnvironment('PREVIEW')) return;
        await t.runAsync(() async {
          final img =
              await (key.currentContext!.findRenderObject()
                      as RenderRepaintBoundary)
                  .toImage(pixelRatio: 2);
          final b = await img.toByteData(format: ImageByteFormat.png);
          await File('build/$name.png').writeAsBytes(b!.buffer.asUint8List());
          img.dispose();
        });
      }

      await tap('Дизайнер');
      await shot('welcome581');
      for (final q in ['Сделай зимнее оформление', 'Стальной']) {
        await t.enterText(find.byType(TextField), q);
        await t.testTextInput.receiveAction(TextInputAction.send);
        await wait();
        expect(find.text('Какой акцент выбрать?'), findsOneWidget);
      }
      expect(p.data['season'], isNull);
      await wait();
      await shot('designer581');
      expect(
        t
            .widget<Container>(find.byKey(const ValueKey('my-style-0')))
            .decoration,
        isA<BoxDecoration>().having((d) => d.color, 'bubble', quietAccent),
      );
      await tap('Посмотреть в Студии');
      expect(got!.data['season'], 2);
      expect(got!.data['secret'], isNull);
      expect(api.cancelled, isTrue);
      await tap('Дизайнер');
      expect(find.text('Стальной'), findsNothing);
      await t.binding.handlePopRoute();
      await wait();
      await tap('Голоса');
      await tap('Добавить профиль');
      await t.enterText(find.byType(TextFormField).first, 'Луна');
      await t.enterText(find.byType(TextFormField).last, 'voice-demo');
      await tap('Сохранить профиль');
      expect(names.items['Луна'], 'voice-demo');
      await t.binding.handlePopRoute();
      await wait();
      await tap('Данные');
      expect(find.text('Добавьте API-ключ.'), findsOneWidget);
      await t.binding.handlePopRoute();
      await wait();
      await t.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData(fontFamily: 'Inter', brightness: Brightness.dark),
            home: Studio(Personal(), allowSounds: false),
          ),
        ),
      );
      await wait();
      await shot('studio58');
      await tap('Сценарии Студии');
      expect(find.text('Импорт из файла'), findsNothing);
      await tap('Сохранить текущий вид');
      await t.enterText(find.byType(TextFormField).last, 'Север');
      await tap('Сохранить');
      expect(scenarios().containsKey('Север'), isTrue);
      expect(find.bySemanticsLabel('Экспорт'), findsNothing);
      await tap('Север');
      await wait();
      await t.pumpWidget(const SizedBox());
      await wait();
    },
  );
}
