import 'hub.dart';
import 'system_links.dart';
import 'quick.dart';

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'orb.dart';
import 'agent.dart' show wantsPlan;

final wakeEnabled = ValueNotifier(false);
const _phone = MethodChannel('jarvis/actions');
typedef DeskMap = Map<String, dynamic>;
Future<DeskMap> desk(String op, [DeskMap params = const {}]) async {
  final raw = await _phone.invokeMethod<String>('desk', {
    'op': op,
    ...params,
    if (params['key'] == Hub.selected &&
        Hub.selected.isNotEmpty &&
        Hub.keys.automatic)
      'reserves': Hub.keys.items.values
          .where((e) => e != Hub.selected)
          .toList(),
  });
  return jsonDecode(raw ?? '{}') as DeskMap;
}

Future<void> syncDesk(String key, String name, [String op = 'sync']) async {
  try {
    await desk(op, {'key': key, 'name': name});
  } catch (_) {}
}

Future<void> followUp(String day, String category) async {
  try {
    await desk('topic', {'day': day, 'category': category});
  } catch (_) {}
}

const groups = [
  'Задача',
  'Покупка',
  'Заметка',
  'Напоминание',
  'Привычка',
  'Сценарий',
];
const grants = {
  'alerts': ('Уведомления', 'Для напоминаний и тихого диалога'),
  'contacts': ('Контакты', 'Поиск номера по имени на телефоне'),
  'history': (
    'Пропущенные звонки',
    'Последние пять, если доступ разрешён Android',
  ),
  'calls': ('Телефон', 'Звонки по команде'),
  'sms': (
    'Отправка SMS',
    'Отправлять через SIM-карту. Возможна плата по тарифу оператора.',
  ),
  'city': ('Местоположение', 'Только примерный город при запросе'),
  'agenda': ('Календарь', 'Просмотр встреч и добавление событий'),
  'mic': ('Микрофон', 'Диктовка и голосовой диалог'),
  'torch': ('Камера', 'Фонарик и съёмка'),
};
Future<bool> requestWakeMic() async {
  try {
    if ((await desk('state'))['has_mic'] != true) {
      await _phone.invokeMethod('grant', 'mic');
    }
    return (await desk('state'))['has_mic'] == true;
  } catch (_) {
    return false;
  }
}

class AccessEntry extends StatefulWidget {
  const AccessEntry({super.key, required this.mini, required this.child});
  final bool mini;
  final Widget child;
  @override
  State<AccessEntry> createState() => _AccessEntryState();
}

class _AccessEntryState extends State<AccessEntry> with WidgetsBindingObserver {
  int revision = 0;
  String count = '';
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) refresh();
  }

  Future<void> refresh() async {
    final id = ++revision;
    try {
      final data = await desk('state');
      final checks = [
        for (final k in grants.keys) data['has_$k'] == true,
        for (final k in ['write', 'policy', 'listener', 'chatSend'])
          data[k] == true,
        await _phone.invokeMethod<bool>('isAssistant') == true,
        await _phone.invokeMethod<bool>('canDrawOverlays') == true,
      ];
      if (mounted && revision == id) {
        setState(
          () => count = '${checks.where((v) => v).length} из ${checks.length}',
        );
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) => Press(
    () async {
      await accessSheet(context, mini: widget.mini);
      if (mounted) await refresh();
    },
    Stack(
      children: [
        widget.child,
        Positioned(
          right: 48,
          top: 17,
          child: Text(count, style: TextStyle(fontSize: 13, color: muted)),
        ),
      ],
    ),
  );
}

Future<void> accessSheet(BuildContext context, {bool mini = false}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _Desk('', '', (_) {}, true, mini),
    );
Future<void> plans(
  BuildContext context,
  String key,
  String name,
  ValueChanged<String> run, {
  bool mini = false,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  backgroundColor: Colors.transparent,
  builder: (_) => _Desk(key, name, run, false, mini),
);

class _Desk extends StatefulWidget {
  const _Desk(this.token, this.name, this.run, this.accessOnly, this.mini);
  final String token, name;
  final ValueChanged<String> run;
  final bool accessOnly;
  final bool mini;
  @override
  State<_Desk> createState() => _DeskState();
}

class _DeskState extends State<_Desk> with WidgetsBindingObserver {
  int tab = 0;
  DeskMap data = {};
  String? notice;
  final text = TextEditingController();

  bool granting = false;
  int revision = 0;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (final c in steps) {
      c.dispose();
    }
    subtasks.dispose();
    stepNote.dispose();
    note.dispose();
    list.dispose();
    text.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) refresh();
  }

  void info(String? message) {
    if (mounted) setState(() => notice = message);
  }

  Future<bool> refresh([String op = 'state', DeskMap args = const {}]) async {
    final r = ++revision;
    try {
      final next = await desk(op, args);
      if (mounted && r == revision) {
        setState(() {
          data = next;
          if (op != 'state') notice = null;
        });
      }
      return true;
    } catch (_) {
      info('Не удалось выполнить действие. Проверьте доступы Android.');
      return false;
    }
  }

  Future<void> config(String k, dynamic v) async {
    if (k == 'active' && v == true && data['allowed'] != true) {
      await grant(['alerts']);
      if (!mounted) return;
      if (data['allowed'] != true) {
        info('Разрешите уведомления в Android.');
        return;
      }
    }
    if (k == 'agenda' && v == true && data['has_agenda'] != true) {
      await grant(['agenda']);
      if (!mounted || data['has_agenda'] != true) return;
    }
    if (k == 'key' && v != '') {
      if (await confirm(
                context,
                'Диалог с ИИ',
                'Только после вашего ответа текст этой ветки, включая вопрос Атласа, будет отправлен в OpenRouter. Ключ для фоновых ответов хранится в зашифрованном виде.',
                'Включить',
              ) !=
              true ||
          !mounted) {
        return;
      }
    }
    await refresh('config', {k: v, 'name': widget.name});
  }

  Future<void> grant(Iterable<String> keys) async {
    if (granting) return;
    setState(() => granting = true);
    try {
      for (final k in keys) {
        if (!mounted) return;
        if (data['has_$k'] == true) continue;
        await _phone.invokeMethod('grant', k);
        await refresh();
      }
    } catch (_) {
      info('Проверьте доступ в настройках Android.');
    } finally {
      if (mounted) setState(() => granting = false);
    }
  }

  Widget line(String title, String hint, Widget trailing) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: ink,
                  fontWeight: FontWeight.w600,
                  fontSize: 16,
                ),
              ),
              if (hint.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    hint,
                    style: TextStyle(color: muted, height: 1.32, fontSize: 13),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        trailing,
      ],
    ),
  );
  Widget button(String title, VoidCallback? action, {bool main = false}) =>
      Press(
        action,
        Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),

          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(26),
            color: main ? cobalt : blue.withValues(alpha: .12),
          ),
          child: Center(
            widthFactor: 1,
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: main ? Colors.white : blue,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      );
  Widget toggle(String title, String hint, String k, {bool fallback = false}) =>
      line(
        title,
        hint,
        Semantics(
          label: title,
          child: Liquid(
            (data[k] ?? fallback) ? 1 : 0,
            (v) => config(k, v > .5),
            toggle: true,
          ),
        ),
      );
  Widget block(List<Widget> children) => Container(
    margin: const EdgeInsets.only(top: 14),
    padding: const EdgeInsets.all(14),
    decoration: surfaceStyle(23),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
  static const triggers = [
    'Каждый день',
    'Заряд ниже порога',
    'На зарядке',
    'Подключены наушники',
    'В этом районе',
    'Bluetooth по имени',
    'Подключён Wi-Fi',
    'Заряд достиг порога',
    'Запущена игра',
  ];
  static const conditions = [
    'Без условий',
    'С 8 до 22 часов',
    'Без зарядки',
    'Есть покупки',
    'Подключён Wi-Fi',
    'В наушниках',
    'С 23 до 7 часов',
    'На зарядке',
  ];
  static const effects = [
    'Написать мне',
    'Включить музыку',
    'Поставить на паузу',
    'Включить звонок',
    'Напомнить о покупках',
    'Сводка и погода',
    'Предложить маршрут',
    'Показать заряд',
    'Встречи в течение часа',
    'Громкость мультимедиа',
    'Тишина на 30 минут',
    'Предложить открыть Spotify',
    'Предложить включить Wi-Fi',
  ];
  int volumeLevel = 20;
  int second = 0, except = 0, later = 0, delay = 0;
  bool any = false;
  int trigger = 0, condition = 0, effect = 0, minute = 450, level = 15;
  final stepNote = TextEditingController();
  final note = TextEditingController();
  String clockLabel(int time) =>
      TimeOfDay(hour: time ~/ 60, minute: time % 60).format(context);
  String describeRule(Map r) {
    final t = r['trigger'], a = r['effect'];
    return [
      triggers[t],
      if (t == 0) clockLabel(r['minute']),
      if (a == 9 || r['later'] == 10) 'Громкость ${r["volume"] ?? 20}%',
      if (t == 7 || t == 1) "${r['level']}%",
      if (t == 5) r['text'],
      if (r['condition'] != 0) conditions[r['condition']],
      if ((r['second'] ?? 0) > 0)
        '${r['any'] == true ? "ИЛИ" : "И"} ${conditions[r['second']]}',
      if ((r['except'] ?? 0) > 0) 'Кроме · ${conditions[r['except']]}',
      '→ ${effects[a]}',
      if ((r['later'] ?? 0) > 0)
        'Через ${r["delay"]} мин → ${effects[r["later"] - 1]}',
      if (t != 5 && r['text'] != '') r['text'],
      if ((r['nextText'] ?? '') != '') r['nextText'],
    ].join(' · ');
  }

  Widget choice(
    String title,
    List<String> options,
    int selected,
    ValueChanged<int> change,
  ) => Press(
    () async {
      final index = await paperSheet<int>(
        context: context,
        mini: widget.mini,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
        ),
        builder: (c) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(18),
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w700,
                  color: ink,
                ),
              ),
              const SizedBox(height: 10),
              for (final (i, label) in options.indexed)
                Press(
                  () => Navigator.pop(c, i),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            label,
                            style: TextStyle(
                              fontSize: 17,
                              color: i == selected ? blue : ink,
                            ),
                          ),
                        ),
                        if (i == selected)
                          MotionIcon(I.done, color: blue, size: 19),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
      if (index != null && mounted) setState(() => change(index));
    },
    Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Text(title, style: TextStyle(color: muted)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              options[selected],
              textAlign: TextAlign.end,
              style: TextStyle(
                color: blue,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 6),
          MotionIcon(I.chevron_down, color: blue, size: 16),
        ],
      ),
    ),
  );
  Future<void> createRule() async {
    if (trigger == 4 && data['has_city'] != true) {
      await grant(['city']);
      if (!mounted || data['has_city'] != true) return;
    }
    final value = note.text.trim();
    if ((later == 1 || later == 6) && stepNote.text.trim().isEmpty) {
      info('Заполните поле второго действия.');
      return;
    }
    if ((trigger == 5 || effect == 0 || effect == 5) && value.isEmpty) {
      info('Заполните поле под действием.');
      return;
    }
    final rule = {
      'nextText': later == 1 || later == 6 ? stepNote.text.trim() : '',
      'second': condition == 0 ? 0 : second,
      'except': except,
      'later': later,
      'delay': delay,
      'any': any,
      'trigger': trigger,
      'condition': condition,
      'effect': effect,
      'level': level,
      'volume': volumeLevel,
      'minute': minute,
      'text': trigger == 5 || effect == 0 || effect == 5 ? value : '',
    };
    if (await confirm(
              context,
              'Включить правило?',
              '${describeRule(rule)}\n\nАтлас будет выполнять его автоматически, пока включены тихие сообщения.',
              'Включить',
            ) !=
            true ||
        !mounted) {
      return;
    }
    if (await refresh('rule', rule)) {
      note.clear();
      stepNote.clear();
    } else if (trigger == 4) {
      info('Нужна свежая геопозиция. Откройте карты и повторите.');
    }
  }

  List<Widget> get rules => [
    if (data['active'] != true)
      block([
        Text(
          'Включите «Тихие сообщения» во вкладке сообщений, чтобы запускать правила в фоне.',
          style: TextStyle(color: ink),
        ),
      ]),
    if ((data['historyRules'] as List? ?? []).isNotEmpty)
      block([
        ExpansionTile(
          trailing: const ExpansionArrow(),
          title: const Text('Журнал правил'),
          children: [
            for (final v in (data['historyRules'] as List).reversed)
              ListTile(
                title: Text(triggers[v['trigger']]),
                subtitle: Text(
                  '${v["status"]} · ${DateTime.fromMillisecondsSinceEpoch(v["time"]).toString().substring(0, 16)}',
                ),
              ),
          ],
        ),
      ]),
    for (final r in data['rules'] ?? [])
      block([
        line(
          effects[r['effect']],
          describeRule(r),
          Liquid(
            r['enabled'] == true ? 1 : 0,
            (v) => refresh('rule', {'id': r['id'], 'enabled': v > .5}),
            toggle: true,
          ),
        ),
        Row(
          children: [
            Expanded(
              child: Text(
                r['problem'] == true
                    ? 'Android не разрешил действие'
                    : r['last'] == null
                    ? 'Ещё не запускалось'
                    : 'Последний запуск · ${stamp(DateTime.fromMillisecondsSinceEpoch(r['last']))}',
                style: TextStyle(color: muted, fontSize: 13),
              ),
            ),
            iconTap('Удалить правило', I.trash, () async {
              if (await confirm(
                        context,
                        'Удалить правило?',
                        describeRule(r),
                        'Удалить',
                      ) ==
                      true &&
                  mounted) {
                await refresh('rule', {'id': r['id']});
              }
            }),
          ],
        ),
      ]),
    block([
      Text(
        'Новое правило',
        style: TextStyle(color: ink, fontSize: 20, fontWeight: FontWeight.w700),
      ),
      choice('Когда', triggers, trigger, (i) {
        trigger = i;
        note.clear();
        if (i == 5 && effect == 5) effect = 6;
        if (i == 7) level = 80;
        if (i == 1) level = 15;
      }),
      if (trigger == 0)
        button(clockLabel(minute), () async {
          final t = await showTimePicker(
            context: context,
            initialTime: TimeOfDay(hour: minute ~/ 60, minute: minute % 60),
          );
          if (mounted && t != null) {
            setState(() => minute = t.hour * 60 + t.minute);
          }
        }),
      if (trigger == 8)
        Text(
          'Нужен доступ к статистике. Реагирует на игры, которые Android пометил как игры, при очередной фоновой проверке.',
          style: TextStyle(color: muted),
        ),
      if (trigger == 7)
        Column(
          children: [
            Text('Уровень · $level%'),
            Liquid(
              level / 100,
              (v) => setState(() => level = (v * 100).round()),
            ),
          ],
        ),
      if (effect == 9 || later == 10)
        Column(
          children: [
            Text('Громкость · $volumeLevel%'),
            Liquid(
              volumeLevel / 100,
              (v) => setState(() => volumeLevel = (v * 100).round()),
            ),
          ],
        ),
      if (trigger == 1)
        OptionStrip(
          'Порог',
          ['10%', '15%', '20%'],
          (level ~/ 5 - 2).clamp(0, 2),
          (i) => setState(() => level = 10 + 5 * i),
        ),
      if (trigger == 4)
        Text(
          'Сохранится примерный район текущего места. Срабатывает при наличии свежей позиции Android. Фоновое отслеживание не включается.',
          style: TextStyle(color: muted, fontSize: 13),
        ),
      const Divider(),
      choice('Если', conditions, condition, (i) => condition = i),
      if (condition > 0) ...[
        OptionStrip(
          'Связь',
          ['И', 'ИЛИ'],
          any ? 1 : 0,
          (v) => setState(() => any = v == 1),
        ),
        choice('Второе условие', conditions, second, (i) => second = i),
      ],
      choice('Исключение', conditions, except, (i) => except = i),
      const Divider(),
      choice('Тогда', effects, effect, (i) {
        effect = i;
        if (i == 5 && trigger == 5) trigger = 0;
        note.clear();
      }),
      choice(
        'Следом',
        ['Без второго действия', ...effects],
        later,
        (i) => later = i,
      ),
      if (later > 0)
        choice(
          'Пауза',
          ['Сразу', '5 минут', '15 минут', '30 минут', '1 час', '3 часа'],
          [0, 5, 15, 30, 60, 180].indexOf(delay),
          (i) => delay = [0, 5, 15, 30, 60, 180][i],
        ),
      if (later == 1 || later == 6)
        TextField(
          controller: stepNote,
          maxLength: 140,
          decoration: InputDecoration(
            labelText: later == 1
                ? 'Второе сообщение'
                : 'Город для второй сводки',
          ),
        ),
      if (trigger == 5 || effect == 0 || effect == 5)
        TextField(
          controller: note,
          maxLength: 140,
          decoration: InputDecoration(
            hintText: trigger == 5
                ? 'Имя Bluetooth-устройства'
                : effect == 5
                ? 'Город для Open-Meteo'
                : 'Текст напоминания',
            border: InputBorder.none,
          ),
        ),
      const SizedBox(height: 12),
      button(
        'Добавить правило',
        data['active'] == true ? createRule : null,
        main: true,
      ),
    ]),
    const SizedBox(height: 12),
    Text(
      'Проверки в фоне зависят от Android и могут запаздывать. Правила срабатывают при первом совпадении и повторно после смены состояния.',
      style: TextStyle(color: muted, fontSize: 13),
    ),
  ];
  List<Widget> get alerts => [
    block([
      toggle(
        'Тихие сообщения',
        'Получайте напоминания без звука и отвечайте прямо в уведомлении.',
        'active',
      ),
      if (data['active'] == true) ...[
        const Divider(),
        line(
          'Ответы ИИ',
          widget.token.isEmpty ? 'Подключите OpenRouter в настройках.' : 'Атлас ответит на ваш вопрос в той же шторке. «Готово» и «Через 15 минут» работают и без ИИ.',
          IgnorePointer(
            ignoring: widget.token.isEmpty,
            child: Liquid(
              data['ai'] == true ? 1 : 0,
              (v) => config('key', v > .5 ? widget.token : ''),
              toggle: true,
            ),
          ),
        ),
        const SizedBox(height: 8),
        button('Отправить пробное сообщение', () async {
          await refresh('sample');
        }, main: true),

        toggle(
          'Атлас пишет первым',
          'Атлас спросит, как идут дела из списков, или напомнит о зарядке при 15% и ниже.',
          'proactive',
          fallback: true,
        ),
        if (data['proactive'] != false) ...[
          OptionStrip(
            'Не больше в день',
            ['1', '2', '3', '5', '8'],
            [1, 2, 3, 5, 8].indexOf(data['dailyLimit'] ?? 3),
            (i) => config('dailyLimit', [1, 2, 3, 5, 8][i]),
          ),
          toggle(
            'Ранние встречи',
            'Вечером напомнить проверить будильник, если завтра есть событие с 5 до 9 утра. Нужен календарь.',
            'earlyAlarm',
          ),
          toggle(
            'Зависшие задачи',
            'Через неделю предложить разбить дело на шаги.',
            'focusTasks',
          ),
          toggle(
            'Осадки',
            'Раз в день проверять город через Open-Meteo. Предупреждать при вероятности от 50%.',
            'rainAlerts',
          ),
          if (data['rainAlerts'] == true)
            TextFormField(
              initialValue: data['rainCity'] ?? '',
              decoration: const InputDecoration(
                labelText: 'Город · нажмите ввод для сохранения',
              ),
              onFieldSubmitted: (v) => config('rainCity', v.trim()),
            ),
          toggle(
            'По задачам',
            'Уточнять прогресс и напоминать о давних делах.',
            'taskPing',
            fallback: true,
          ),
          toggle(
            'Низкий заряд',
            'Предупредить, если осталось 15% или меньше.',
            'batteryPing',
            fallback: true,
          ),
          toggle(
            'Итоги недели',
            'В воскресенье вечером показать выполненные и открытые задачи.',
            'weekly',
          ),
          toggle(
            'Спросить, как прошло',
            'Напишите в чате «Завтра у меня экзамен». Завтра вечером Атлас спросит, как всё прошло. Включите автозапоминание в памяти.',
            'follow',
          ),
          toggle(
            'Утром и вечером',
            'В первый и последний час выбранного периода Атлас пришлёт до трёх незавершённых дел.',
            'summary',
          ),
          toggle(
            'Ближайшие встречи',
            'Атлас предупредит о встрече из календаря, если она начнётся в течение часа.',
            'agenda',
          ),
          if (data['listener'] == true)
            toggle(
              'Заряд наушников',
              'Сообщить при 15% и ниже, если Android показывает уровень в системном уведомлении.',
              'earbuds',
            ),
          OptionStrip(
            'Когда можно писать',
            ['8–20', '9–21', '10–22'],
            ((data['from'] ?? 9) as int) - 8,
            (i) => refresh('config', {'from': 8 + i, 'until': 20 + i}),
          ),
          OptionStrip(
            'Минимальный перерыв',
            ['2 часа', '4 часа', '8 часов'],
            [2, 4, 8].indexOf(data['gap'] ?? 4),
            (i) => config('gap', [2, 4, 8][i]),
          ),
          Text(
            'Эти ограничения действуют только на сообщения по инициативе Атласа. Ваши напоминания могут приходить в любое время.',
            style: TextStyle(color: muted, fontSize: 13),
          ),
        ],
      ],
    ]),
    if (data['allowed'] == false)
      block([
        button(
          'Разрешить уведомления',
          () => data['has_alerts'] == true
              ? special('alerts')
              : grant(['alerts']),
        ),
      ]),
  ];
  Future<void> special(String k) async {
    try {
      await _phone.invokeMethod('special', k);
    } catch (_) {
      info('Этот экран недоступен на устройстве.');
    }
  }

  List<Widget> get permissions => [
    const SystemLinks(),
    block([
      Text(
        'Разрешения Android',
        style: TextStyle(color: ink, fontWeight: FontWeight.w600, fontSize: 18),
      ),
      const SizedBox(height: 6),
      Text(
        'Выберите нужные доступы или пройдите запросы Android по очереди. Любой запрос можно пропустить.',
        style: TextStyle(color: muted, fontSize: 14),
      ),
      if (grants.keys.any((k) => data['has_$k'] != true))
        Padding(
          padding: const EdgeInsets.only(top: 14),
          child: button(
            granting ? 'Настройка…' : 'Настроить всё',
            granting ? null : () => grant(grants.keys),
            main: true,
          ),
        ),
      for (final e in grants.entries)
        FilterRow(
          key: ValueKey(e.key),
          visible: data['has_${e.key}'] != true,
          child: line(
            e.value.$1,
            e.value.$2,
            button('Дать', granting ? null : () => grant([e.key])),
          ),
        ),
    ]),
    block([
      for (final e in const {
        'write': 'Изменение яркости',
        'policy': 'Не беспокоить',
        'listener': 'Чтение и ответы на сообщения',
        'chatSend': 'Отправка в чат',
      }.entries)
        FilterRow(
          key: ValueKey(e.key),
          visible: e.key == 'chatSend' || data[e.key] != true,
          child: line(
            e.value,
            e.key == 'chatSend'
                ? (data['chatSend'] == true
                      ? 'Включена · Telegram и WhatsApp'
                      : data['chatEnabled'] == true
                      ? 'Android не подключил службу. Выключите и включите её снова, затем вернитесь сюда. Если не помогло, проверьте ограничения работы в фоне.'
                      : data['chatInstalled'] == false
                      ? 'Android не видит службу. Проверьте версию Атласа и профиль пользователя.'
                      : 'Специальные возможности → Установленные приложения → Атлас · Отправка в чат. Иногда раздел называется «Скачанные сервисы».')
                : e.key == 'listener'
                ? 'Android даст доступ к содержимому уведомлений других приложений.'
                : '',
            button('Открыть', () => special(e.key)),
          ),
        ),
      button('Управлять в Android', () => special('settings')),
    ]),
  ];
  static const titles = [
    'Задачи',
    'Покупки',
    'Заметки',
    'Напоминания',
    'Привычки',
    'Сценарии',
  ];
  static const icons = [I.checklist, I.basket, I.note, I.bell, I.habit, I.bolt];
  static const hues = [
    0xff3886ed,
    0xffdb7734,
    0xffb98a18,
    0xffe25168,
    0xff1397a8,
    0xff607798,
  ];
  static const hints = [
    'Что нужно сделать?',
    'Что купить?',
    'Текст заметки',
    'О чём напомнить?',
    'Например, читать по 15 минут',
    'Название сценария',
  ];
  static const help = [
    'Нажмите на кружок, когда справитесь с делом.',
    'Отмечайте покупки прямо в магазине.',
    'Сохраняйте мысли, адреса и короткие записи.',
    'Атлас напишет в шторку в выбранное время.',
    'Атлас может спросить о привычке раз в день, если включено «Писать первым».',
    'Введите команды по одной на строку или одну цель «Агент, …». План будет построен заново. Нажмите на молнию у сохранённого сценария, чтобы запустить его.',
  ];
  final steps = <TextEditingController>[];
  void retire(TextEditingController c) {
    Future<void>.delayed(const Duration(milliseconds: 500), c.dispose);
  }

  int kind = -1;

  int recurrence = 0, priority = 1;
  static const repeats = [
    'Один раз',
    'Ежедневно',
    'По будням',
    'По выходным',
    'Еженедельно',
    'Ежемесячно',
  ];
  final subtasks = TextEditingController();
  List<String> checked = [];
  bool saving = false;
  String? editId;
  DateTime? due;
  List<DeskMap> rows(int i) => (data['rows'] as List? ?? [])
      .where((r) => r['kind'] == groups[i])
      .cast<DeskMap>()
      .toList()
      .reversed
      .toList();
  void resetForm() {
    text.clear();
    for (final c in steps) {
      retire(c);
    }
    steps.clear();
    recurrence = 0;
    priority = 1;
    subtasks.clear();
    checked = [];
    due = null;
    editId = null;
    notice = null;
  }

  void select(int i) {
    FocusScope.of(context).unfocus();
    setState(() {
      resetForm();

      kind = i;
      if (i == 5) steps.add(TextEditingController());
    });
  }

  final list = ScrollController();
  void edit(DeskMap row) {
    setState(() {
      resetForm();
      editId = row['id'];
      priority = row['priority'] ?? 1;
      subtasks.text = (row['parts'] as List? ?? []).join('\n');
      checked = List<String>.from(row['checked'] ?? []);
      final raw = row['text'] as String;
      text.text = kind == 5 ? raw.split('=').first.trim() : raw;
      if (kind == 5) {
        for (final v in raw.split('=').skip(1).join('=').split(';')) {
          steps.add(TextEditingController(text: v.trim()));
        }
      }
      if (kind == 3) {
        recurrence = row['repeatIndex'] ?? (row['daily'] == true ? 1 : 0);
        if ((row['due'] ?? 0) > 0) {
          due = DateTime.fromMillisecondsSinceEpoch(row['due']);
        }
      }
    });
    if (list.hasClients) {
      list.animateTo(
        0,
        duration: const Duration(milliseconds: 280),
        curve: ease,
      );
    }
  }

  Future<void> add() async {
    if (saving) return;
    var v = text.text.trim();
    if (v.isEmpty) {
      info('Сначала заполните поле.');
      return;
    }
    if (kind == 5) {
      final commands = steps
          .map((e) => e.text.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      if (v.contains('=') ||
          commands.isEmpty ||
          commands.any(
            (e) =>
                e.contains(';') ||
                (quickCommand(e) == null &&
                    !(commands.length == 1 && wantsPlan(e))),
          )) {
        info(
          'Используйте быстрые команды, например «Пауза» и «Громкость на 20%».',
        );
        return;
      }
      v = '$v = ${commands.join('; ')}';
    }
    if (v.length > 500) {
      info('Сократите запись до 500 символов.');
      return;
    }
    if (kind == 3 && (data['active'] != true || data['allowed'] != true)) {
      info('Включите «Тихие сообщения» на вкладке «Сообщения».');
      return;
    }
    if (kind == 3 && (due == null || !due!.isAfter(DateTime.now()))) {
      info('Выберите время в будущем.');
      return;
    }
    FocusScope.of(context).unfocus();
    saving = true;
    final ok = await refresh(editId == null ? 'add' : 'edit', {
      'kind': groups[kind],
      'text': v,
      'due': due?.millisecondsSinceEpoch ?? 0,
      'daily': recurrence > 0,
      'repeatIndex': recurrence,
      if (kind == 0) ...{
        'priority': priority,
        'parts': subtasks.text
            .split('\n')
            .map((v) => v.trim())
            .where((v) => v.isNotEmpty)
            .toSet()
            .toList(),
        'checked': checked,
      },
      if (editId != null) 'id': editId,
    });
    saving = false;
    if (ok && mounted) select(kind);
  }

  String stamp(DateTime d) {
    String pad(int n) => n.toString().padLeft(2, '0');
    return '${pad(d.day)}.${pad(d.month)}.${d.year} · ${pad(d.hour)}:${pad(d.minute)}';
  }

  Future<void> chooseTime() async {
    final now = DateTime.now(),
        initial = due?.isAfter(DateTime.now()) == true
            ? due!
            : DateTime.now().add(const Duration(hours: 1));
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: now,
      lastDate: DateTime(now.year + 5),
    );
    if (!mounted || date == null) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (time != null && mounted) {
      setState(
        () => due = DateTime(
          date.year,
          date.month,
          date.day,
          time.hour,
          time.minute,
        ),
      );
    }
  }

  Widget glyph(int i) => Container(
    width: 38,
    height: 38,
    decoration: BoxDecoration(
      color: Color(hues[i]).withValues(alpha: .16),
      borderRadius: BorderRadius.circular(13),
    ),
    child: Center(
      child: MotionIcon(
        icons[i],
        size: 21,
        color: Color.lerp(Color(hues[i]), ink, dark.value ? .33 : .15)!,
      ),
    ),
  );
  Widget category(int i) {
    final all = rows(i);
    final open = all.where((r) => r['done'] != true).toList();
    final count = i == 2 ? all.length : open.length;
    return Expanded(
      child: Press(
        () => select(i),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: surfaceStyle(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  glyph(i),
                  const Spacer(),
                  Text(
                    '$count',
                    style: TextStyle(
                      color: ink,
                      fontSize: 23,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                titles[i],
                style: TextStyle(
                  color: ink,
                  fontWeight: FontWeight.w600,
                  fontSize: 16,
                  letterSpacing: -.35,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                open.isEmpty
                    ? (all.isEmpty
                          ? const [
                              'Дела на день',
                              'Что купить',
                              'Идеи и записи',
                              'По времени',
                              'На каждый день',
                              'Цепочки команд',
                            ][i]
                          : 'Всё готово')
                    : open.first['text'].toString().split('=').first,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13, color: muted),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget action(
    String label,
    String icon,
    VoidCallback onTap, {
    Color? color,
  }) => Semantics(
    label: label,
    button: true,
    child: Press(
      onTap,
      SizedBox.square(
        dimension: 44,
        child: Center(child: MotionIcon(icon, size: 20, color: color ?? blue)),
      ),
    ),
  );
  Widget inputBox(
    TextEditingController c,
    String hint, {
    int lines = 1,
    int max = 480,
  }) => TextField(
    controller: c,
    minLines: 1,
    maxLines: lines,
    maxLength: max,
    style: TextStyle(color: ink, fontSize: 16),
    decoration: InputDecoration(
      counterText: '',
      filled: true,
      fillColor: paper,
      hintText: hint,
      hintStyle: TextStyle(color: muted, fontSize: 15),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none,
      ),
    ),
  );
  Future<int?> pickRepeat() => paperSheet<int>(
    context: context,
    mini: widget.mini,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, label) in repeats.indexed)
            ListTile(
              title: Text(
                label,
                style: TextStyle(color: i == recurrence ? blue : ink),
              ),
              onTap: () => Navigator.pop(c, i),
            ),
        ],
      ),
    ),
  );
  Widget form() => block([
    inputBox(
      text,
      hints[kind],
      lines: kind == 2 ? 7 : 2,
      max: kind == 5 ? 50 : 480,
    ),
    if (kind == 0) ...[
      OptionStrip(
        'Приоритет',
        ['Низкий', 'Обычный', 'Высокий'],
        priority,
        (v) => setState(() => priority = v),
      ),
      inputBox(subtasks, 'Подзадачи · по одной на строку', lines: 5, max: 600),
    ],
    if (kind == 5) ...[
      for (int i = 0; i < steps.length; i++)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Row(
            children: [
              Expanded(
                child: inputBox(
                  steps[i],
                  i == 0 ? '1. Например, Пауза' : '${i + 1}. Громкость на 20%',
                  max: 180,
                ),
              ),
              if (steps.length > 1)
                action(
                  'Убрать шаг',
                  I.close,
                  () => setState(() => retire(steps.removeAt(i))),
                  color: muted,
                ),
            ],
          ),
        ),
      if (steps.length < 8)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: button(
            'Добавить шаг',
            () => setState(() => steps.add(TextEditingController())),
          ),
        ),
    ],
    if (kind == 3) ...[
      const SizedBox(height: 10),
      Row(
        children: [
          for (final n in [15, 60, 1440])
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: button(
                  n == 15
                      ? '+15 мин'
                      : n == 60
                      ? '+1 ч'
                      : 'Завтра',
                  () => setState(
                    () => due = DateTime.now().add(Duration(minutes: n)),
                  ),
                ),
              ),
            ),
        ],
      ),
      Press(
        chooseTime,
        line(
          due == null ? 'Дата и время' : stamp(due!),
          '',
          MotionIcon(I.calendar, size: 21, color: blue),
        ),
      ),
      line(
        'Повтор',
        repeats[recurrence],
        button('Выбрать', () async {
          final v = await pickRepeat();
          if (v != null && mounted) {
            setState(() => recurrence = v);
          }
        }),
      ),
    ],
    const SizedBox(height: 12),
    Row(
      children: [
        if (editId != null) ...[
          button('Отмена', () => select(kind)),
          const SizedBox(width: 8),
        ],
        Expanded(
          child: button(
            editId == null ? 'Добавить' : 'Сохранить',
            saving ? null : add,
            main: true,
          ),
        ),
      ],
    ),
  ]);
  List<Widget> taskDetails(DeskMap r) {
    final parts = List<String>.from(r['parts'] ?? []),
        marked = List<String>.from(r['checked'] ?? []);
    return [
      if (r['priority'] == 2)
        Align(
          alignment: Alignment.centerLeft,
          child: Text(
            'Высокий приоритет',
            style: TextStyle(color: blue, fontSize: 13),
          ),
        ),
      if (parts.isNotEmpty) ...[
        line(
          'Выполнено ${marked.length} из ${parts.length}',
          '',
          Text(
            '${(100 * marked.length / parts.length).round()}%',
            style: TextStyle(color: blue),
          ),
        ),
        LinearProgressIndicator(
          value: marked.length / parts.length,
          color: blue,
          backgroundColor: paper,
          borderRadius: BorderRadius.circular(4),
        ),
        for (final v in parts)
          Press(
            () => refresh('part', {'id': r['id'], 'part': v}),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
              child: Row(
                children: [
                  MotionIcon(
                    marked.contains(v) ? I.verified : I.ring,
                    size: 18,
                    color: marked.contains(v) ? blue : muted,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      v,
                      style: TextStyle(color: marked.contains(v) ? muted : ink),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    ];
  }

  Widget item(DeskMap r) {
    final done = r['done'] == true;
    final raw = r['text'] as String;
    final hint = kind == 5
        ? raw.split('=').skip(1).join('=').trim().replaceAll('; ', ' → ')
        : kind == 3 && (r['due'] ?? 0) > 0
        ? stamp(DateTime.fromMillisecondsSinceEpoch(r['due'])) +
              (r['daily'] == true
                  ? ' · ${repeats[r['repeatIndex'] ?? 1].toLowerCase()}'
                  : '')
        : '';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          if (kind == 5)
            action('Запустить', I.bolt, () {
              widget.run(raw);
              Navigator.pop(context);
            })
          else if (kind != 2)
            action(
              done ? 'Вернуть' : 'Выполнено',
              done ? I.verified : I.ring,
              () => refresh('toggle', {'id': r['id']}),
              color: done ? blue : muted,
            ),
          Expanded(
            child: Press(
              () => edit(r),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      kind == 5 ? raw.split('=').first.trim() : raw,
                      style: TextStyle(
                        color: done ? muted : ink,
                        fontSize: 16,
                        decoration: done ? TextDecoration.lineThrough : null,
                      ),
                    ),
                    if (hint.isNotEmpty)
                      Text(hint, style: TextStyle(color: muted, fontSize: 13)),
                  ],
                ),
              ),
            ),
          ),
          action('Удалить', I.trash, () async {
            if (await confirm(context, 'Удалить запись?', raw, 'Удалить') ==
                    true &&
                mounted) {
              if (editId == r['id']) select(kind);
              await refresh('delete', {'id': r['id']});
            }
          }, color: muted),
        ],
      ),
    );
  }

  Future<void> planToday() async {
    final tasks = rows(0).where((r) => r['done'] != true).toList()
      ..sort((a, b) => (b['priority'] ?? 1).compareTo(a['priority'] ?? 1));
    final now = DateTime.now();
    final timed =
        rows(3)
            .where(
              (r) =>
                  r['done'] != true &&
                  (r['due'] ?? 0) > 0 &&
                  DateUtils.isSameDay(
                    now,
                    DateTime.fromMillisecondsSinceEpoch(r['due']),
                  ),
            )
            .toList()
          ..sort((a, b) => a['due'].compareTo(b['due']));
    String event = '';
    if (data['has_agenda'] == true) {
      try {
        event =
            await _phone.invokeMethod<String>(
              'today_events',
              <String, dynamic>{},
            ) ??
            '';
      } catch (_) {}
    }
    if (!mounted) return;
    await paperSheet<void>(
      context: context,
      mini: widget.mini,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 22),
          children: [
            Text(
              'План на сегодня',
              style: TextStyle(
                color: ink,
                fontSize: 23,
                fontWeight: FontWeight.bold,
              ),
            ),
            if (event.isNotEmpty)
              block([Text(event, style: TextStyle(color: ink))]),
            if (timed.isNotEmpty)
              block([
                for (final r in timed)
                  line(
                    r['text'],
                    stamp(DateTime.fromMillisecondsSinceEpoch(r['due'])),
                    MotionIcon(I.calendar, size: 18, color: blue),
                  ),
              ]),
            if (tasks.isNotEmpty)
              block([
                for (final (i, r) in tasks.take(6).indexed)
                  line(
                    r['text'],
                    i == 0
                        ? 'Начните с этого'
                        : r['priority'] == 2
                        ? 'Важно'
                        : '',
                    Text('${i + 1}', style: TextStyle(color: blue)),
                  ),
              ]),
            if (tasks.isEmpty && timed.isEmpty && event.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 18),
                child: Text('На сегодня нет задач и напоминаний.'),
              ),
          ],
        ),
      ),
    );
  }

  List<Widget> get tasks {
    if (kind < 0) {
      return [
        button('План на сегодня', planToday),
        for (int i = 0; i < titles.length; i += 2)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,

                children: [
                  category(i),
                  const SizedBox(width: 12),
                  category(i + 1),
                ],
              ),
            ),
          ),
      ];
    }
    final all = rows(kind);
    if (kind == 0) {
      all.sort(
        (a, b) => ((b['priority'] ?? 1) as int).compareTo(a['priority'] ?? 1),
      );
    }
    return [
      const SizedBox(height: 12),
      Text(
        help[kind],
        style: TextStyle(fontSize: 14, color: muted, height: 1.35),
      ),
      form(),
      if (all.isNotEmpty)
        block([
          for (final r in all) ...[
            if (r != all.first) const Divider(height: 1),
            item(r),
            if (kind == 0) ...taskDetails(r),
          ],
        ]),
    ];
  }

  Widget pageSlide(Key key, Widget child, {bool detail = false}) => ClipRect(
    child: AnimatedSwitcher(
      duration: Duration(
        milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 340,
      ),
      reverseDuration: const Duration(milliseconds: 155),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInQuad,
      transitionBuilder: (child, a) => AnimatedBuilder(
        animation: a,
        child: child,
        builder: (_, w) {
          final leaving = a.status == AnimationStatus.reverse;
          return IgnorePointer(
            ignoring: leaving,
            child: Opacity(
              opacity: a.value.clamp(0, 1),
              child: Transform.translate(
                offset: detail
                    ? Offset((1 - a.value) * (leaving ? -28 : 52), 0)
                    : Offset(0, (1 - a.value) * (leaving ? -4 : 10)),
                child: Transform.scale(
                  scale: detail ? 1 : .986 + .014 * a.value,
                  alignment: Alignment.topCenter,
                  child: w,
                ),
              ),
            ),
          );
        },
      ),
      child: KeyedSubtree(key: key, child: child),
    ),
  );
  @override
  Widget build(BuildContext context) => AnimatedPadding(
    duration: const Duration(milliseconds: 220),
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: FractionallySizedBox(
      heightFactor: widget.mini ? .6 : .83,
      child: SheetPanel(
        mini: widget.mini,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: SafeArea(
            top: false,
            child: Column(
              children: [
                Container(
                  width: 40,
                  height: 5,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(5),
                    color: muted.withValues(alpha: .45),
                  ),
                ),
                const SizedBox(height: 14),
                Expanded(
                  child: pageSlide(
                    ValueKey(kind),
                    Column(
                      children: [
                        widget.accessOnly
                            ? Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: Text(
                                  'Доступы',
                                  style: TextStyle(
                                    color: ink,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 21,
                                  ),
                                ),
                              )
                            : tab == 1 && kind >= 0
                            ? Row(
                                children: [
                                  RotatedBox(
                                    quarterTurns: 1,
                                    child: iconTap(
                                      'Назад к спискам',
                                      I.chevron_down,
                                      () => select(-1),
                                      circle: true,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      titles[kind],
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        color: ink,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 21,
                                      ),
                                    ),
                                  ),
                                  SizedBox(
                                    width: 58,
                                    child: Center(child: glyph(kind)),
                                  ),
                                ],
                              )
                            : Column(
                                children: [
                                  Text(
                                    'Планы',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: ink,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 21,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  OptionStrip(
                                    '',

                                    ['Сообщения', 'Списки', 'Правила'],
                                    tab,
                                    (i) => setState(() {
                                      tab = i;
                                      notice = null;
                                    }),
                                    bottomGap: 0,
                                  ),
                                ],
                              ),
                        if (notice != null)
                          Text(notice!, style: TextStyle(color: blue)),
                        Expanded(
                          child: pageSlide(
                            ValueKey(tab),
                            EdgeFade(
                              ListView(
                                controller: kind >= 0 ? list : null,
                                key: ValueKey((tab, kind)),
                                padding: const EdgeInsets.only(
                                  top: 18,
                                  bottom: 28,
                                ),
                                children: widget.accessOnly
                                    ? permissions
                                    : tab == 0
                                    ? alerts
                                    : tab == 2
                                    ? rules
                                    : tasks,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    detail: true,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

List<String> voiceSteps(String text) {
  final parts = text
      .trim()
      .toLowerCase()
      .replaceFirst(RegExp(r'[.!]$'), '')
      .split(
        RegExp(
          r'\s*(?:;|,\s*(?:а\s+)?затем\s+|\s+(?:а\s+потом|и\s+затем|и|потом|затем)\s+)\s*',
        ),
      );
  const allowed = {
    'torch',
    'media',
    'set_volume',
    'set_brightness',
    'relative_volume',
    'channel_volume',
    'get_volume',
    'battery',
    'time',
    'dnd',
  };
  if (parts.length < 2 ||
      parts.length > 6 ||
      parts.any((s) => !allowed.contains(quickCommand(s)?.$1))) {
    return [];
  }
  return parts;
}

(DeskMap, String)? naturalRule(String text) {
  final s = text
      .trim()
      .replaceFirst(RegExp(r'[.!]$'), '')
      .replaceFirst(
        RegExp(
          r'^(?:атлас[, ]+)?(?:создай правило[: ]+)?',
          caseSensitive: false,
        ),
        '',
      );
  final m = RegExp(
    r'^(каждое утро|каждый день|когда подключаю наушники|при подключении наушников|когда прихожу домой|когда запускаю игру|если заряд (?:меньше|ниже) \d{1,2}(?:\s*(?:%|процент(?:а|ов)?))?)(?: в (\d{1,2})(?::(\d\d))?)?[, ]+(.+)$',
    caseSensitive: false,
  ).firstMatch(s);
  if (m == null) return null;
  final t = m[1]!.toLowerCase(), body = m[4]!, a = body.toLowerCase();
  final trig = t.contains('наушник')
      ? 3
      : t.contains('домой')
      ? 4
      : t.contains('заряд')
      ? 1
      : t.contains('игру')
      ? 8
      : 0;
  final h = int.tryParse(m[2] ?? '') ?? 8, min = int.tryParse(m[3] ?? '') ?? 0;
  if (h > 23 || min > 59 || trig != 0 && m[2] != null) return null;
  final threshold = int.tryParse(RegExp(r'\d+').firstMatch(t)?[0] ?? '') ?? 15;
  final hint = RegExp(
    r'^напом(?:ни|инай)(?: мне)? (.+)$',
    caseSensitive: false,
  ).firstMatch(body);
  final weather = RegExp(
    r'^(?:расскажи|рассказывай|покажи|показывай) (?:мне )?(?:про )?(?:погоду|погода)(?: в ([а-яё -]+?))?(?: и планы)?$',
    caseSensitive: false,
  ).firstMatch(body);
  final effect = switch (a) {
    'открывай spotify' || 'открой spotify' || 'открывай спотифай' => 11,
    'включай wi-fi' || 'включай вай фай' || 'включи wi-fi' => 12,
    'отключай уведомления' || 'включай тишину' => 10,
    'включи музыку' || 'включай музыку' => 1,
    'ставь на паузу' => 2,
    'напоминай о покупках' => 4,
    _ =>
      hint != null
          ? 0
          : weather != null
          ? 5
          : -1,
  };
  if (effect < 0 || threshold < 1) return null;
  final note = hint?[1] ?? weather?[1] ?? '';
  if (note.length > 140) return null;
  final summary = switch (effect) {
    11 => 'предложить открыть Spotify',
    12 => 'предложить открыть Wi-Fi',
    10 => 'отключить звук звонка на 30 минут',
    5 =>
      note.isEmpty
          ? 'показать задачи без погоды (для прогноза укажите город)'
          : 'погода и задачи · $note',
    _ => body,
  };
  final time = trig == 0
      ? ' в $h:${min.toString().padLeft(2, '0')}'
      : trig == 4
      ? ' (текущий район будет считаться домом)'
      : '';
  return (
    {
      'trigger': trig,
      'minute': h * 60 + min,
      'condition': 0,
      'level': threshold,
      'text': note,
      'effect': effect,
    },
    '${m[1]!}$time → $summary',
  );
}
