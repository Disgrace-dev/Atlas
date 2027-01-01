part of 'studio.dart';

const _maxima = {
  'color': 4,
  'material': 6,
  'season': 5,
  'profile': 6,
  'fixed': 1,
  'wall': 2,
  'scene': 1,
  'wave': 2,
  'size': 2,
  'finish': 2,
  'bubble': 2,
  'spacing': 2,
  'pace': 2,
};
const _levels = {
  'speed',
  'glow',
  'energy',
  'blur',
  'density',
  'gain',
  'transparency',
};
const _flags = {'waveMode', 'noOrb', 'holidays', 'ownColors'};
Map<String, dynamic> styleFields(Map raw) {
  final result = <String, dynamic>{};
  for (final e in raw.entries) {
    final k = e.key, v = e.value;
    if (k is! String) continue;
    if (_maxima.containsKey(k) && v is int && v >= 0 && v <= _maxima[k]!) {
      result[k] = v;
    }
    if (_levels.contains(k) && v is num && v.isFinite && v >= 0 && v <= 1) {
      result[k] = (v * 20).round() / 20;
    }
    if ((_flags.contains(k) || RegExp(r'^on\.[a-z_]{1,24}$').hasMatch(k)) &&
        v is bool) {
      result[k] = v;
    }
    if (k == 'cards' &&
        v is List &&
        v.length == 4 &&
        v.toSet().length == 4 &&
        v.every((i) => i is int && i >= 0 && i < 12)) {
      result[k] = v;
    }
    if (k == 'rgb' || k == 'secondary') {
      if (v is int && v >= 0 && v <= 0xffffffff) result[k] = v | 0xff000000;
      if (v is String && RegExp(r'^#?[\da-fA-F]{6}$').hasMatch(v)) {
        result[k] = int.parse(v.replaceAll('#', ''), radix: 16) | 0xff000000;
      }
    }
  }
  return result;
}

const _studioPrompt = """Ты дизайнер Атласа. Только по-русски. Ответ строго JSON без Markdown. Если не хватает информации {"question":"один уточняющий вопрос"}. Если понятно {"message":"кратко опиши результат","style":{...}}. Передавай только изменяемые поля. Не выдумывай новые настройки. Числа вариантов с нуля в следующем порядке:
color (синий, бирюза, медь, розовый, графит), material (Классика, Плазма, Металл, Сияние, Нейроны, Частицы, Ядро), size (маленький, средний, большой), scene (обычный, динамичный), wall (сияние, чистый, закат), season (выкл, авто, зима, весна, лето, осень), profile (Minimal, Crystal, Atlas, Pulse, Space, Mechanical, Silent), spacing (плотно, обычно, свободно), bubble (стандарт, углы, округлые), finish (стандарт, градиент, обводка).
Доли 0..1: speed, glow, energy, blur, density, gain, transparency. Булевы: holidays, waveMode, noOrb, ownColors. Свой цвет сферы rgb и перелив secondary в #RRGGBB, с ownColors=true. Не запрашивай никакие персональные данные.""";

class DesignChat extends StatefulWidget {
  const DesignChat(this.p, {super.key, this.router});
  final Personal p;
  final ai.Router? router;
  @override
  State<DesignChat> createState() => _DesignChat();
}

class _DesignChat extends State<DesignChat> {
  final field = TextEditingController(), scroll = ScrollController();
  final turns = <Map<String, dynamic>>[];
  final lines = <String>[];
  late final api = widget.router ?? ai.Router(Hub.selected);
  late final draft = Personal(widget.p.encode());
  bool busy = false, ready = false;
  @override
  void dispose() {
    api.cancel();
    field.dispose();
    scroll.dispose();
    turns.clear();
    lines.clear();
    super.dispose();
  }

  void follow() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted && scroll.hasClients) {
      scroll.animateTo(
        scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 260),
        curve: ease,
      );
    }
  });
  Future<void> send() async {
    final text = field.text.trim();
    if (text.isEmpty || busy) return;
    if (api.key.isEmpty) {
      setState(
        () => lines.add('Сначала сохраните API-ключ в настройках OpenRouter.'),
      );
      return;
    }
    field.clear();
    FocusScope.of(context).unfocus();
    setState(() {
      lines.add(text);
      busy = true;
      ready = false;
    });
    follow();
    turns.add({'role': 'user', 'content': text});
    try {
      final reply = await api.chat(ai.vl, [
        {
          'role': 'system',
          'content':
              '$_studioPrompt Текущие параметры: ${jsonEncode(styleFields(draft.data))}',
        },
        ...turns.skip(math.max(0, turns.length - 9)),
      ], false);
      if (!mounted) return;
      final raw = reply['content'] as String;
      final obj = jsonDecode(
        raw.substring(raw.indexOf('{'), raw.lastIndexOf('}') + 1),
      ) as Map;
      final q = obj['question'];
      if (q is String && q.trim().isNotEmpty) {
        lines.add(q);
      } else {
        final applied = styleFields(obj['style'] as Map);
        if (applied.isEmpty) throw const FormatException();
        draft.data.addAll(applied);
        ready = true;
        lines.add(
          obj['message'] is String
              ? obj['message']
              : 'Посмотрите, как получилось.',
        );
      }
      turns.add({'role': 'assistant', 'content': jsonEncode(obj)});
    } catch (e) {
      if (mounted) {
        lines.add(
          e is String
              ? e
              : 'Не получилось разобрать оформление. Уточните пожелания.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
        follow();
      }
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: AnimatedPadding(
      duration: const Duration(milliseconds: 200),
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        MediaQuery.viewInsetsOf(context).bottom + 12,
      ),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .71,
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Оформление по описанию',
                    style: TextStyle(
                      color: ink,
                      fontWeight: FontWeight.w700,
                      fontSize: 19,
                    ),
                  ),
                ),
                iconTap(
                  'Закрыть',
                  I.close,
                  () => Navigator.pop(context),
                  color: muted,
                ),
              ],
            ),
            Expanded(
              child: EdgeFade(
                ListView(
                  controller: scroll,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  children: [
                    if (lines.isEmpty)
                      hint(
                        'Опишите, как должен выглядеть Атлас. Например, «Графитовый акцент, ледяная сфера и немного снега». Чат очистится при закрытии.',
                      ),
                    for (final (i, s) in lines.indexed)
                      Align(
                        alignment: i.isEven
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        child: Container(
                          margin: const EdgeInsets.symmetric(vertical: 5),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: i.isEven ? blue : choiceTrack,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            s,
                            style: TextStyle(
                              color: i.isEven ? Colors.white : ink,
                            ),
                          ),
                        ),
                      ),
                    if (busy) hint('Подбираю оформление…'),
                    if (ready)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(22),
                        child: SizedBox(
                          height: 165,
                          child: BackdropScene(
                            style: draft,
                            mini: false,
                            decoration: chatBackdrop(
                              draft,
                              accentFills[draft.look.tint],
                            ),
                            child: Center(
                              child: SizedBox.square(
                                dimension: 135,
                                child: Pulse(
                                  Phase.idle,
                                  .8,
                                  () {},
                                  () {},
                                  look: draft.look,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (ready)
              chipAction(
                'Посмотреть в Студии',
                () => Navigator.pop(context, draft),
                filled: true,
              ),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: field,
                    minLines: 1,
                    maxLines: 3,
                    style: TextStyle(color: ink),
                    onSubmitted: (_) => send(),
                    textInputAction: TextInputAction.send,
                    decoration: InputDecoration(
                      hintText: 'Опишите оформление',
                      filled: true,
                      fillColor: choiceTrack,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(26),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                iconTap(
                  'Отправить',
                  I.arrow_up,
                  busy ? null : send,
                  color: blue,
                  circle: true,
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

const _styles = 'studio.scenarios.1';
Map<String, dynamic> scenarios() =>
    jsonDecode(Hub.prefs?.getString(_styles) ?? '{}');
Future<void> saveScenarios(Map variants) async {
  if (await Hub.prefs?.setString(_styles, jsonEncode(variants)) != true) {
    throw 'Не удалось сохранить сценарий.';
  }
}

Future<Personal?> presets(BuildContext context, Personal p) async {
  final variants = scenarios();
  String notice = '';
  return deck<Personal>(
    context,
    'Сценарии Студии',
    StatefulBuilder(
      builder: (c, update) {
        Future<void> run(Future<void> Function() task) async {
          try {
            await task();
          } catch (e) {
            if (c.mounted) {
              update(
                () => notice = e is String
                    ? e
                    : 'Не удалось обработать файл оформления.',
              );
            }
          }
        }

        Future<void> save(Map values, [String initial = '']) async {
          String name = initial, issue = '';
          await deck<void>(
            c,
            'Название сценария',
            StatefulBuilder(
              builder: (s, change) => Column(
                children: [
                  entryField(
                    'Например, Океан',
                    (v) => name = v.trim(),
                    initial: initial,
                  ),
                  if (issue.isNotEmpty) hint(issue),
                  chipAction('Сохранить', () async {
                    if (name.trim().isEmpty ||
                        name.length > 60 ||
                        variants.keys.any(
                          (k) => k.toLowerCase() == name.toLowerCase(),
                        )) {
                      change(() => issue = 'Введите новое имя до 60 символов.');
                      return;
                    }
                    final next = {...variants, name: values};
                    try {
                      await saveScenarios(next);
                    } catch (_) {
                      if (s.mounted) {
                        change(() => issue = 'Не удалось сохранить.');
                      }
                      return;
                    }
                    if (c.mounted) update(() => variants[name] = values);
                    if (s.mounted) Navigator.pop(s);
                  }, filled: true),
                ],
              ),
            ),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            chipAction(
              'Сохранить текущий вид',
              () {
                final local = styleFields(p.data);
                if (p.data['scene'] == 2) {
                  local.addAll({'scene': 2, 'backdrop': p.data['backdrop']});
                }
                save(local);
              },
              filled: true,
              icon: I.add,
            ),
            chipAction(
              'Импорт из файла',
              () => run(() async {
                final f = await bridge.invokeMapMethod<String, dynamic>(
                  'linkFile',
                );
                if (f == null || !c.mounted) return;
                final bytes = f['data'] as List<int>;
                if (bytes.length > 32000) {
                  throw 'Слишком большой файл оформления.';
                }
                final doc = jsonDecode(utf8.decode(bytes));
                if (doc['atlasStyle'] != 1 || doc['style'] is! Map) {
                  throw 'Выберите файл оформления Атласа.';
                }
                await save(
                  styleFields(doc['style']),
                  doc['name'] is String ? doc['name'] : '',
                );
              }),
              icon: I.file,
            ),
            hint(
              'Нажмите на сценарий для предпросмотра. В чате скажите «Включи оформление Океан». При экспорте личное фото не передаётся.',
            ),
            if (notice.isNotEmpty) hint(notice),
            for (final e in variants.entries)
              Row(
                children: [
                  Expanded(
                    child: chipAction(
                      e.key,
                      () => Navigator.pop(c, Personal(jsonEncode(e.value))),
                    ),
                  ),
                  iconTap(
                    'Экспорт',
                    I.doc_on_doc,
                    () => run(() async {
                      final bytes = utf8.encode(
                        jsonEncode({
                          'atlasStyle': 1,
                          'name': e.key,
                          'style': styleFields(e.value),
                        }),
                      );
                      final ok = await bridge.invokeMethod<bool>('linkSave', {
                        'name': 'Atlas-style.json',
                        'data': bytes,
                      });
                      if (c.mounted && ok == true) {
                        update(
                          () => notice = 'Файл сохранён. Его можно отправить через файловый менеджер.',
                        );
                      }
                    }),
                    color: blue,
                  ),
                  iconTap(
                    'Удалить',
                    I.trash,
                    () => run(() async {
                      if (await confirm(
                            c,
                            'Удалить сценарий?',
                            e.key,
                            'Удалить',
                          ) !=
                          true) {
                        return;
                      }
                      await saveScenarios({...variants}..remove(e.key));
                      if (c.mounted) update(() => variants.remove(e.key));
                    }),
                    color: muted,
                  ),
                ],
              ),
          ],
        );
      },
    ),
  );
}
