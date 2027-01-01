import 'plans.dart' show desk;

import 'package:material_ui/material_ui.dart';

import 'orb.dart';
import 'hub.dart';

Future<T?> deck<T>(BuildContext context, String title, Widget child) =>
    paperSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (c) => AnimatedPadding(
        duration: const Duration(milliseconds: 210),
        curve: ease,
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(c).bottom),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: TextStyle(
                          color: ink,
                          fontSize: 21,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    iconTap(
                      'Закрыть',
                      I.close,
                      () => Navigator.pop(c),
                      color: muted,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Flexible(
                  child: EdgeFade(
                    SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: child,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
Widget chipAction(
  String label,
  VoidCallback tap, {
  bool filled = false,
  String? icon,
}) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 4),
  child: Press(
    tap,
    AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: ease,
      padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 16),
      decoration: BoxDecoration(
        color: filled ? quietAccent : choiceTrack,
        border: Border.all(
          width: .8,
          color: filled ? blue.withValues(alpha: .22) : Colors.transparent,
        ),
        borderRadius: BorderRadius.circular(26),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (icon != null) ...[
            MotionIcon(icon, color: blue, size: 19),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: ink,
              ),
            ),
          ),
        ],
      ),
    ),
  ),
);
Widget hint(String s) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
  child: Text(s, style: TextStyle(color: muted, height: 1.35, fontSize: 14)),
);
Widget entryField(
  String label,
  ValueChanged<String> change, {
  bool secure = false,
  String initial = '',
}) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 5),
  child: TextFormField(
    initialValue: initial,
    onChanged: change,
    maxLength: secure ? 512 : 64,
    obscureText: secure,
    autocorrect: false,
    enableSuggestions: false,
    style: TextStyle(color: ink),
    decoration: InputDecoration(
      hintText: label,
      counterText: '',
      filled: true,
      fillColor: choiceTrack,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(19),
        borderSide: BorderSide.none,
      ),
    ),
  ),
);
Future<void> profilesSheet(
  BuildContext c,
  Profiles book,
  String value,
  ValueChanged<String> select, {
  bool voice = false,
}) async {
  book.include(value);
  String? selected = book.items.entries
      .where((e) => e.value == value)
      .firstOrNull
      ?.key;
  await deck<void>(
    c,
    voice ? 'Голосовые профили' : 'Ключи OpenRouter',
    StatefulBuilder(
      builder: (ctx, refresh) {
        void pick(String? name) {
          refresh(() => selected = name);
          select(book.items[name] ?? '');
        }

        Future<void> edit([String? old]) async {
          String name = old ?? '', code = book.items[old] ?? '', error = '';
          await deck<void>(
            ctx,
            old == null ? 'Новый профиль' : 'Изменить профиль',
            StatefulBuilder(
              builder: (sheet, update) => Column(
                children: [
                  entryField('Название', (v) => name = v.trim(), initial: name),
                  entryField(
                    voice ? 'ID голоса Fish Audio' : 'API-ключ',
                    (v) => code = v.trim(),
                    secure: !voice,
                    initial: code,
                  ),
                  if (error.isNotEmpty) hint(error),
                  chipAction('Сохранить профиль', () {
                    if (name.isEmpty ||
                        code.isEmpty ||
                        name.contains('sk-or-') ||
                        name.contains(code) ||
                        RegExp(r'\s').hasMatch(code)) {
                      update(
                        () => error = 'Проверьте название и значение профиля.',
                      );
                      return;
                    }
                    if (book.items.entries.any(
                      (e) => e.key != old && (e.key == name || e.value == code),
                    )) {
                      update(
                        () => error = 'Название или значение уже используется.',
                      );
                      return;
                    }
                    if (old != null) book.items.remove(old);
                    book.items[name] = code;
                    if (selected == old || selected == null) {
                      pick(name);
                    } else {
                      refresh(() {});
                    }
                    Navigator.pop(sheet);
                  }, filled: true),
                  if (old != null)
                    chipAction('Удалить профиль', () {
                      book.items.remove(old);
                      if (selected == old) {
                        pick(voice ? null : book.items.keys.firstOrNull);
                      } else {
                        refresh(() {});
                      }
                      Navigator.pop(sheet);
                    }, icon: I.trash),
                ],
              ),
            ),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (voice)
              chipAction(
                'Стандартный голос',
                () => pick(null),
                filled: selected == null,
              ),
            for (final name in book.items.keys)
              Row(
                children: [
                  Expanded(
                    child: chipAction(
                      name,
                      () => pick(name),
                      filled: name == selected,
                      icon: name == selected
                          ? I.done
                          : voice
                          ? I.waveform
                          : I.lock,
                    ),
                  ),
                  iconTap(
                    'Изменить профиль',
                    I.slider_horizontal_3,
                    () => edit(name),
                    color: blue,
                  ),
                ],
              ),
            chipAction('Добавить профиль', () => edit(), icon: I.add),
            if (!voice) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Автопереключение',
                      style: TextStyle(color: ink, fontWeight: FontWeight.w600),
                    ),
                  ),
                  Liquid(
                    book.automatic ? 1 : 0,
                    (v) => refresh(() => book.automatic = v > .5),
                    toggle: true,
                  ),
                ],
              ),
              hint(
                'При ошибках 401, 402 или 429 запрос в приложении может уйти на следующий ключ. Ключи одного аккаунта могут иметь общий лимит. Резерв также используется для ответов ИИ в уведомлениях.',
              ),
            ],
          ],
        );
      },
    ),
  );
}

Future<void> usageSheet(BuildContext context, Profiles keys, String key) async {
  keys = Profiles(keys.encode())..include(key);
  Future<Map> background() => desk('usage', {
    'id': Hub.id(key).substring(6),
  }).catchError((_) => <String, dynamic>{});
  var bg = background();
  Future<Map> quota() async {
    try {
      return await Hub.quota(key);
    } catch (e) {
      return {
        'notice': e is String
            ? e
            : 'Не удалось получить квоту. Проверьте соединение.',
      };
    }
  }

  var live = quota();
  await deck<void>(
    context,
    'Статистика OpenRouter',
    StatefulBuilder(
      builder: (c, update) {
        final data = Hub.stats(key);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (keys.items.length > 1)
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final e in keys.items.entries)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: chipAction(
                          e.key,
                          () => update(() {
                            key = e.value;
                            bg = background();
                            live = quota();
                          }),
                          filled: key == e.value,
                        ),
                      ),
                  ],
                ),
              ),
            FutureBuilder<Map>(
              future: live,
              builder: (c, s) {
                final d = s.data;
                final n = d?['remaining'], limit = d?['limit'];
                return Container(
                  decoration: surfaceStyle(22),
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Бесплатные запросы аккаунта',
                        style: TextStyle(
                          color: ink,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      AnimatedSize(
                        duration: const Duration(milliseconds: 310),
                        curve: ease,
                        alignment: Alignment.topLeft,
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 240),
                          layoutBuilder: (current, older) => Stack(
                            alignment: Alignment.centerLeft,
                            children: [...older, ?current],
                          ),
                          child: s.connectionState != ConnectionState.done
                              ? hint('Проверяю квоту…')
                              : n is num && limit is num && limit > 0
                              ? QuotaReadout(n, limit, key: ObjectKey(live))
                              : hint(
                                  s.error is String
                                      ? s.error as String
                                      : d?['notice'] ??
                                            'OpenRouter не сообщил остаток.',
                                ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
            hint('Сегодня в приложении · UTC'),
            for (final entry in const {
              'requests': 'Всего попыток',
              'Nemotron': 'Текст и изображения',
              'Lightning': 'Быстрая модель',
              'Память': 'Поиск по памяти',
              'Fish Audio': 'Озвучка',
              'chars': 'Символов на озвучку',
              'in': 'Входящие токены',
              'out': 'Исходящие токены',
              'errors': 'Ошибки',
            }.entries)
              Padding(
                padding: const EdgeInsets.all(7),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(entry.value, style: TextStyle(color: ink)),
                    ),
                    Text(
                      '${data[entry.key] ?? 0}',
                      style: TextStyle(color: ink, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
            if (data['error'] != null)
              hint('Последняя ошибка · ${data['error']}'),
            hint(
              'Токены учитываются, когда модель передала статистику. Попытки включают повторы.',
            ),
            FutureBuilder<Map>(
              key: ValueKey(Hub.id(key)),
              future: bg,
              builder: (c, s) {
                final v = s.data;
                if (v == null) return const SizedBox.shrink();
                return hint(
                  'Отдельно в уведомлениях · ${v['requests'] ?? 0} запросов, ${v['errors'] ?? 0} ошибок. Токены на входе и выходе · ${v['in'] ?? 0} / ${v['out'] ?? 0}',
                );
              },
            ),
            chipAction(
              'Обновить',
              () => update(() {
                bg = background();
                live = quota();
              }),
            ),
          ],
        );
      },
    ),
  );
}

Color get quietAccent =>
    Color.alphaBlend(blue.withValues(alpha: dark.value ? .135 : .095), paper);

class QuotaReadout extends StatelessWidget {
  const QuotaReadout(this.remaining, this.limit, {super.key});
  final num remaining, limit;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    duration: Duration(
      milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 530,
    ),
    tween: Tween(begin: 0, end: 1),
    curve: Curves.easeOutCubic,
    builder: (_, v, w) => Opacity(
      opacity: v,
      child: Transform.translate(
        offset: Offset(0, 7 * (1 - v)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Осталось $remaining из $limit',
              style: TextStyle(
                color: ink,
                fontSize: 23,
                fontWeight: FontWeight.w700,
                letterSpacing: -.55,
              ),
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: v * (remaining / limit).clamp(0, 1),
                color: blue.withValues(alpha: .77),
                backgroundColor: choiceTrack,
                minHeight: 7,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
