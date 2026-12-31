import 'package:jarvis/studio.dart';
import 'package:jarvis/orb.dart' show StyleChoices;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'dart:convert';
import 'dart:io';
import 'dart:ui' show ImageByteFormat;

import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jarvis/main.dart' show Atlas, Home;
import 'package:jarvis/outgoing.dart';
import 'package:jarvis/chat41.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jarvis/memory.dart';
import 'package:jarvis/quick.dart';
import 'package:jarvis/extras.dart';
import 'package:jarvis/plans.dart' show grants;

void main() {
  test('Corrections replace home city without changing other facts', () {
    const book = Memory(facts: ['Меня зовут Андрей', 'Я люблю чай']);
    final one = book.remember(book.statement('Я живу в городе Брянцеве')!);
    const fix = 'Ой, перепутал, в городе Брянск';
    final fact = one.statement(fix)!;
    expect(one.check(fact, fix), isNull);
    final changed = one.remember(fact);
    expect(changed.facts, [
      'Меня зовут Андрей',
      'Я люблю чай',
      'Я живу в городе Брянск',
    ]);
    expect(changed.statement('Я сейчас в Москве'), isNull);
    expect(changed.statement('ой перепутал, в Самаре'), isNull);
    expect(
      changed.statement('ой перепутал, в Самаре', cityContext: true),
      isNotNull,
    );
    expect(changed.firstName, 'Андрей');
  });
  test('Quick contact, weather and reminder intents', () {
    expect(quickCommand('Позвони маме')?.$2, {'name': 'маме'});
    expect(
      quickCommand('Напомни через 2 часа проверить почту')?.$2['minutes'],
      120,
    );
    expect(quickCommand('Что мне написали?')?.$1, 'notifications');
    expect(quickCommand('Не включи фонарик'), isNull);
  });
  testWidgets('Desk controls, test notification and list entry', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    final key = GlobalKey();
    final data = <String, dynamic>{
      'active': true,
      'allowed': true,
      'ai': true,
      'rows': <dynamic>[],
    };
    final calls = <String>[];
    const phone = MethodChannel('jarvis/actions');
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(phone, (
      call,
    ) async {
      if (call.method == 'isAssistant' || call.method == 'canDrawOverlays') {
        return data['system'] == true;
      }
      if (call.method != 'desk') return null;
      final args = call.arguments as Map;
      calls.add(args['op']);
      if (args['op'] == 'add') {
        data['rows'].add({...args, 'id': 'r1'});
      }
      if (args['op'] == 'edit') {
        data['rows'][0] = args;
      }
      return jsonEncode(data);
    });
    final font = FontLoader('Inter')
      ..addFont(rootBundle.load('assets/Inter.ttf'));
    await t.runAsync(font.load);
    final fixed = FontLoader('monospace')
      ..addFont(rootBundle.load('assets/Inter.ttf'));
    await t.runAsync(fixed.load);
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({'muted': true});
    final prefs = await SharedPreferences.getInstance();
    await t.pumpWidget(
      RepaintBoundary(
        key: key,
        child: Atlas(keyValue: 'test', prefs: prefs),
      ),
    );
    Future<void> settle() async {
      for (int i = 0; i < 16; i++) {
        await t.pump(const Duration(milliseconds: 45));
      }
    }

    Future<void> tap(String label) async {
      final f = find.text(label);
      await t.ensureVisible(f);
      await settle();
      await t.tap(f);
      await settle();
    }

    Future<void> snap(String name) async {
      if (!const bool.fromEnvironment('PREVIEW')) return;
      await t.runAsync(() async {
        final img =
            await (key.currentContext!.findRenderObject()
                    as RenderRepaintBoundary)
                .toImage(pixelRatio: 2);
        final bytes = await img.toByteData(format: ImageByteFormat.png);
        await File('build/$name.png').writeAsBytes(bytes!.buffer.asUint8List());
        img.dispose();
      });
    }

    await settle();
    await t.tap(find.bySemanticsLabel('Меню чата'));
    await settle();
    await tap('Планы');
    await snap('Silent');
    await tap('Отправить пробное сообщение');
    expect(calls, contains('sample'));
    expect(find.text('Проверьте шторку уведомлений.'), findsNothing);
    expect(find.text('Доступы'), findsNothing);
    Future<void> back() async {
      await t.tap(find.bySemanticsLabel('Назад к спискам'));
      await settle();
    }

    await tap('Правила');
    expect(find.text('Новое правило'), findsOneWidget);
    await snap('Rules');
    await tap('Каждый день');
    await tap('Заряд ниже порога');
    expect(find.text('15%'), findsOneWidget);
    await snap('RulesBattery');
    await tap('Списки');
    await snap('Lists');
    await t.tap(find.text('Задачи'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 90));
    final title = find.byWidgetPredicate(
      (w) => w is Text && w.data == 'Задачи' && w.textAlign == TextAlign.center,
    );
    final moving = t.getCenter(title).dx;
    final fieldY = t.getCenter(find.byType(EditableText).last).dy;
    await settle();
    expect(t.getCenter(find.byType(EditableText).last).dy, closeTo(fieldY, 1));
    expect(moving, greaterThan(t.getCenter(title).dx + 10));
    await t.enterText(find.byType(EditableText).at(1), 'Проверить почту');
    await t.enterText(
      find.byType(EditableText).last,
      'Разобрать входящие\nОтветить коллегам',
    );
    await tap('Добавить');
    expect(find.text('Проверить почту'), findsOneWidget);
    await snap('Tasks');
    expect(find.text('Разобрать входящие'), findsOneWidget);
    await tap('Проверить почту');
    await t.enterText(find.byType(EditableText).at(1), 'Ответить на письмо');
    await tap('Сохранить');
    expect(find.text('Ответить на письмо'), findsOneWidget);
    expect(find.text('Проверить почту'), findsNothing);
    await back();
    await tap('Напоминания');
    await tap('+15 мин');
    await snap('Reminder');
    await back();
    await tap('Сценарии');
    await tap('Добавить шаг');
    await snap('Scenario');
    await t.binding.handlePopRoute();
    await settle();
    await t.tap(find.bySemanticsLabel('Настройки'));
    await settle();
    expect(find.text('Слушать «Атлас»'), findsOneWidget);
    await Scrollable.ensureVisible(
      t.element(find.text('Слушать «Атлас»')),
      alignment: .42,
    );
    await settle();
    await snap('WakeSetting');
    await tap('Доступы');
    await snap('Grants');
    expect(find.text('Разрешения Android'), findsOneWidget);
    await t.drag(find.byType(ListView).last, const Offset(0, -1100));
    await settle();
    await Scrollable.ensureVisible(
      t.element(find.text('Отправка в чат')),
      alignment: .65,
    );
    await settle();
    await snap('ChatAccess');
    data.addAll({
      for (final k in grants.keys) 'has_$k': true,
      'write': true,
      'policy': true,
      'listener': true,
      'chatSend': true,
      'system': true,
    });
    await t.binding.handlePopRoute();
    await settle();
    expect(find.text('Доступы'), findsOneWidget);
    data['has_mic'] = false;
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settle();
    expect(find.text('Доступы'), findsOneWidget);
    await t.pumpWidget(
      RepaintBoundary(
        key: key,
        child: Atlas(
          key: UniqueKey(),
          keyValue: 'test',
          prefs: prefs,
          saved: jsonEncode([
            {'role': 'user', 'text': 'Какая погода в *Брянске*?'},
            {
              'role': 'assistant',
              'text': '# Сегодня в Брянске\nТемпература ==−1…0 °C==.\n- Ветер до *12 км/ч*\n- Влажность __85%__\n\n## По дороге\n> На дорогах возможна гололедица.\n\n_Выходи пораньше._',
            },
            {'role': 'user', 'text': 'Выйду ~в восемь~ в *девять*.'},
          ]),
        ),
      ),
    );
    await settle();
    await snap('Formatting');
    final dynamic home = t.state(find.byType(Home));
    home.add(<String, dynamic>{
      'role': 'user',
      'text': 'Расскажи маме в Telegram, когда я выйду и какая погода.',
    });
    final row = <String, dynamic>{
      'role': 'assistant',
      'text': home.propose(
        const Delivery(
          'Telegram',
          'Мама',
          'Мам, выйду в девять. На улице около нуля, по дороге может быть скользко. Пойду осторожно.',
        ),
      ),
    };
    home.add(row);
    home.previewRow = row;
    home.latest = null;
    await settle();
    await snap('Draft');
    home.rows.clear();
    home.pendingDelivery = null;
    home.previewRow = null;
    home.add(<String, dynamic>{
      'role': 'user',
      'text': 'Подготовь меня к поездке в Москву. Посмотри погоду, проверь встречи и добавь задачу скачать билет.',
    });
    home.add(<String, dynamic>{
      'role': 'plan',
      'text': 'План действий',
      'steps': [
        {
          'name': 'forecast',
          'args': {'city': 'Москва'},
          'state': 'ok',
          'note': 'Утром +4 °C, возможен дождь.',
        },
        {
          'name': 'next_event',
          'args': {},
          'state': 'ok',
          'note': 'В ближайший час нет встреч.',
        },
        {
          'name': 'save_item',
          'args': {'kind': 'Задача', 'text': 'Скачать билет'},
          'state': 'ok',
          'note': 'Задача добавлена.',
        },
      ],
    });
    home.add(<String, dynamic>{
      'role': 'assistant',
      'text': 'Выполнено 3 из 3. Возьми зонт и сохрани билет на телефон, чтобы открыть его без интернета.',
    });
    home.latest = null;
    await settle();
    await snap('Agent');
    home.openShelf();
    await settle();
    await snap('Shelf');
    await t.tap(find.byTooltip('Закрыть').last);
    await settle();
    await t.drag(find.byType(QuoteSwipe).last, const Offset(-130, 0));
    await settle();
    expect(find.byType(QuoteStrip), findsOneWidget);
    await snap('Quote');
    home.quote = null;
    home.add(<String, dynamic>{
      'role': 'user',
      'text': 'Проверь список',
      'file': 'Поездка.txt',
      'document': <String, String>{
        'name': 'Поездка.txt',
        'text': 'Москва · 12 мая\n\n07:30   Выехать из дома\n08:15   Встретиться у вокзала\n08:45   Отправление поезда\n\nЧто взять с собой\n\n• Паспорт и билет\n• Зарядка для телефона\n• Зонт\n• Наушники',
      },
    });
    await settle();
    await t.tap(find.text('Поездка.txt'));
    await settle();
    expect(find.text('Готово'), findsOneWidget);
    await snap('Document');
    await tap('Готово');
    final nav = t.state<NavigatorState>(find.byType(Navigator).last);
    final decision = nav.push<bool>(
      MaterialPageRoute(
        builder: (_) => const ReleaseView('3.3.0', [
          'Собирайте правила из событий, условий и действий.',
          'Слушайте начало ответа, пока Атлас дописывает продолжение.',
          'Открывайте помощника через виджет или плитку в шторке.',
        ], false),
      ),
    );
    await settle();
    await snap('Update');
    expect(find.text('Что нового'), findsOneWidget);
    await tap('Позже');
    expect(await decision, isFalse);
    await settle();
    home.personal.data['backdrop'] = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=';
    nav.push(MaterialPageRoute(builder: (_) => Studio(home.personal)));
    await settle();
    expect(find.text('Студия'), findsOneWidget);
    await t.tap(find.text('Ядро'));
    await settle();
    await snap('Studio50');
    await t.tap(find.text('Нейроны'));
    await settle();
    await snap('Neural50');
    await tap('Металл');
    await settle();
    Future<void> jump(Finder f, {double alignment = .25}) async {
      await Scrollable.ensureVisible(t.element(f), alignment: alignment);
      await settle();
    }

    await tap('Свой цвет');
    await settle();
    final spectrum = find.byType(Spectrum);
    await jump(spectrum);
    await t.dragFrom(
      t.getTopLeft(spectrum) + const Offset(24, 50),
      const Offset(164, 14),
    );
    await settle();
    await snap('Color52');
    await jump(find.text('Снимок'));
    await tap('Снимок');
    await settle();
    expect(find.text('Выбрать снимок'), findsOneWidget);
    expect(find.text('Удалить'), findsOneWidget);
    await tap('В движении');
    await settle();
    expect(find.text('Выбрать снимок'), findsNothing);
    expect(find.text('Удалить'), findsNothing);
    expect(find.text('Фон чата'), findsNothing);
    final plain = find.descendant(
      of: find.byType(StyleChoices),
      matching: find.text('Обычный'),
    );
    await jump(plain);
    await t.tap(plain);
    await settle();
    expect(find.text('Фон чата'), findsOneWidget);
    await jump(find.text('Календарные темы'), alignment: .37);
    await tap('Осень');
    await settle();
    await jump(find.text('Календарные темы'), alignment: .23);
    await snap('Season52');
    await jump(find.text('Сбросить настройки студии'));
    await tap('Сбросить настройки студии');
    await settle();
    nav.pop();
    await settle();
    home.rows.clear();
    home.add(<String, dynamic>{
      'role': 'user',
      'text': 'Сравни две поездки на машине',
    });
    home.add(<String, dynamic>{
      'role': 'assistant',
      'text': '## Расходы на топливо\nПри расходе 7 л на 100 км и цене 65 ₽ за литр получается\n\nМаршрут | Литры | Стоимость\n---|---|---\n120 км | 8,4 | 546 ₽\n200 км | 14 | 910 ₽\n\n**Разница — 364 ₽.**\n\n```dart\nfinal cost = km * 7 * 65 / 100;\n```',
    });
    home.latest = null;
    await settle();
    await snap('Tables50');
  });
}
