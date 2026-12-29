import 'package:shared_preferences/shared_preferences.dart';

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'orb.dart';

final wakeEnabled = ValueNotifier(false);
const _phone = MethodChannel('jarvis/actions');
typedef DeskMap = Map<String, dynamic>;
Future<DeskMap> desk(String op, [DeskMap params = const {}]) async {
  final raw = await _phone.invokeMethod<String>('desk', {'op': op, ...params});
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
  'city': ('Местоположение', 'Только примерный город при запросе'),
  'agenda': ('Календарь', 'Просмотр встреч и добавление событий'),
  'mic': ('Микрофон', 'Диктовка и голосовой диалог'),
  'torch': ('Камера', 'Фонарик и съёмка'),
};
Future<void> plans(
  BuildContext context,
  String key,
  String name,
  ValueChanged<String> run, {
  int page = 0,
  bool mini = false,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  backgroundColor: Colors.transparent,
  builder: (_) => _Desk(key, name, run, page, mini),
);

class _Desk extends StatefulWidget {
  const _Desk(this.token, this.name, this.run, this.page, this.mini);
  final String token, name;
  final ValueChanged<String> run;
  final int page;
  final bool mini;
  @override
  State<_Desk> createState() => _DeskState();
}

class _DeskState extends State<_Desk> with WidgetsBindingObserver {
  late int tab = widget.page;
  DeskMap data = {};
  String? notice;
  final text = TextEditingController();
  int kind = 0, minutes = 15;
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
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(26),
            color: main ? cobalt : blue.withValues(alpha: .12),
          ),
          child: Center(
            widthFactor: 1,
            child: Text(
              title,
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
  List<Widget> get alerts => [
    block([
      toggle(
        'Тихие сообщения',
        'Атлас пишет в шторку. Можно ответить, не открывая приложение. Без озвучки.',
        'active',
      ),
      if (data['active'] == true) ...[
        const Divider(),
        line(
          'Ответы ИИ',
          widget.token.isEmpty ? 'Подключите OpenRouter в настройках.' : 'Для свободного разговора в уведомлении. «Готово» и «Через 15 минут» работают без сети.',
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
          if (await refresh('sample')) info('Проверьте шторку уведомлений.');
        }, main: true),

        toggle(
          'Писать первым',
          'По незавершённым делам, привычкам, покупкам и при низком заряде.',
          'proactive',
          fallback: true,
        ),
        if (data['proactive'] != false) ...[
          toggle(
            'Спросить, как прошло',
            'По фразам «Завтра у меня экзамен» или «Сегодня у меня встреча» в чате. Только при включённой памяти.',
            'follow',
          ),
          toggle(
            'Утром и вечером',
            'До трёх открытых дел в начале и конце выбранного периода.',
            'summary',
          ),
          toggle(
            'Ближайшие встречи',
            'По календарю, если разрешён доступ.',
            'agenda',
          ),
          OptionStrip(
            'Когда можно писать',
            ['8–20', '9–21', '10–22'],
            ((data['from'] ?? 9) as int) - 8,
            (i) => refresh('config', {'from': 8 + i, 'until': 20 + i}),
          ),
          OptionStrip(
            'Не чаще раза в',
            ['2 часа', '4 часа', '8 часов'],
            [2, 4, 8].indexOf(data['gap'] ?? 4),
            (i) => config('gap', [2, 4, 8][i]),
          ),
          Text(
            'Заданные вручную напоминания приходят и в тихие часы. Android может задерживать доставку.',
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
    block([
      line(
        'Слушать «Атлас»',
        'Только пока открыт главный экран. Микрофон работает локально. Фраза после «Атлас» отправляется как запрос. Во время озвучки скажите «Атлас», чтобы остановить её.',
        Liquid(wakeEnabled.value ? 1 : 0, (v) async {
          if (v > .5 && data['has_mic'] != true) await grant(['mic']);
          if (!mounted) return;
          wakeEnabled.value = v > .5 && data['has_mic'] == true;
          setState(() {});
          (await SharedPreferences.getInstance()).setBool(
            'wake',
            wakeEnabled.value,
          );
        }, toggle: true),
      ),
    ]),
    block([
      Text(
        'Возможности Атласа',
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
      }.entries)
        FilterRow(
          key: ValueKey(e.key),
          visible: data[e.key] != true,
          child: line(
            e.value,
            e.key == 'listener'
                ? 'Android даст доступ к содержимому уведомлений других приложений.'
                : '',
            button('Открыть', () => special(e.key)),
          ),
        ),
      button('Управлять в Android', () => special('settings')),
    ]),
  ];
  Future<void> add() async {
    final v = text.text.trim();
    if (v.isEmpty) return;
    if (kind == 5 && !v.contains('=')) {
      info('Пример: Вечер = Включи фонарик; Громкость на 30%');
      return;
    }
    if (kind == 3 && (data['active'] != true || data['allowed'] != true)) {
      info('Сначала включите тихие сообщения.');
      return;
    }
    if (await refresh('add', {
      'kind': groups[kind],
      'text': v,
      'due': kind == 3
          ? DateTime.now()
                .add(Duration(minutes: minutes == 1439 ? 1440 : minutes))
                .millisecondsSinceEpoch
          : 0,
      'daily': minutes == 1440 && kind == 3,
    })) {
      text.clear();
    }
  }

  String date(int? n) {
    if (n == null || n == 0) return '';
    final d = DateTime.fromMillisecondsSinceEpoch(n);
    return ' · ${d.day}.${d.month} в ${d.hour}:${d.minute.toString().padLeft(2, '0')}';
  }

  List<Widget> get tasks => [
    block([
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (int i = 0; i < groups.length; i++)
            button(groups[i], () => setState(() => kind = i), main: i == kind),
        ],
      ),
      TextField(
        controller: text,
        minLines: 1,
        maxLines: 4,
        maxLength: 480,
        decoration: InputDecoration(
          counterText: '',
          hintText: kind == 5
              ? 'Вечер = Пауза; Громкость на 20%'
              : 'Что добавить?',
          border: InputBorder.none,
        ),
      ),
      if (kind == 3)
        OptionStrip(
          'Напомнить через',
          ['15 мин', '1 ч', 'Завтра', 'Каждый день'],
          minutes == 1440 ? 3 : [15, 60, 1439].indexOf(minutes),
          (i) => setState(() => minutes = [15, 60, 1439, 1440][i]),
        ),
      button('Добавить', add, main: true),
    ]),
    for (final r in (data['rows'] as List? ?? []).reversed.where(
      (r) => r['kind'] == groups[kind],
    ))
      block([
        line(
          r['text'],
          (r['done'] == true ? 'Выполнено' : r['kind']) + date(r['due']),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Press(
                () {
                  if (kind == 5) {
                    widget.run(r['text']);
                    Navigator.pop(context);
                  } else {
                    refresh('toggle', {'id': r['id']});
                  }
                },
                SizedBox.square(
                  dimension: 42,
                  child: MotionIcon(
                    kind == 5
                        ? I.bolt
                        : r['done'] == true
                        ? I.done
                        : I.ring,
                    size: 22,
                    color: blue,
                  ),
                ),
              ),
              Press(
                () async {
                  if (await confirm(
                            context,
                            'Удалить запись?',
                            r['text'],
                            'Удалить',
                          ) ==
                          true &&
                      mounted) {
                    await refresh('delete', {'id': r['id']});
                  }
                },
                SizedBox.square(
                  dimension: 42,
                  child: MotionIcon(I.trash, size: 20, color: muted),
                ),
              ),
            ],
          ),
        ),
      ]),
  ];
  @override
  Widget build(BuildContext context) => AnimatedPadding(
    duration: const Duration(milliseconds: 220),
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: FractionallySizedBox(
      heightFactor: widget.mini ? .6 : .83,
      child: Container(
        decoration: BoxDecoration(
          color: paper,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(34)),
        ),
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
              OptionStrip(
                'Планы',
                ['Сообщения', 'Списки', 'Доступы'],
                tab,
                (i) => setState(() {
                  tab = i;
                  notice = null;
                }),
              ),
              if (notice != null) Text(notice!, style: TextStyle(color: blue)),
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  child: ListView(
                    key: ValueKey(tab),
                    padding: const EdgeInsets.only(bottom: 28),
                    children: tab == 0
                        ? alerts
                        : tab == 1
                        ? tasks
                        : permissions,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
