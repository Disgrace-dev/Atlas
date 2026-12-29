import 'dart:convert';
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:audioplayers/audioplayers.dart';

import 'orb.dart';
import 'live.dart';
import 'suggestions.dart';

const soundNames = {
  'summon': 'Вызов помощника',
  'send': 'Отправка сообщения',
  'reply': 'Ответ получен',
  'success': 'Действие выполнено',
  'error': 'Ошибка',
  'end': 'Конец диалога',
  'confirm': 'Запрос разрешения',
  'saved': 'Запись в память',
};
const _channel = MethodChannel('jarvis/actions');

class Personal {
  static const key = 'atlas.personal.v1';
  final Map<String, dynamic> data;
  Personal([String? source]) : data = _decode(source);
  static Map<String, dynamic> _decode(String? source) {
    try {
      return jsonDecode(source ?? '{}') as Map<String, dynamic>;
    } catch (_) {
      return {};
    }
  }

  String encode() => jsonEncode(data);
  int index(String key, [int fallback = 0, int max = 2]) {
    final n = data[key];
    return n is int && n >= 0 && n <= max ? n : fallback;
  }

  double fraction(String name, double fallback) {
    final f = data[name];
    return f is num ? f.clamp(0, 1).toDouble() : fallback;
  }

  OrbLook get look => OrbLook(
    tint: index('color', 0, 4),
    shape: index('wave'),
    size: [.8, 1.0, 1.16][index('size', 1)],
    intensity: fraction('energy', .55),
  );
  double get volume => fraction('gain', .55);
  bool enabled(String id) => data['on.$id'] != false;
  String? path(String id) => data['file.$id'] as String?;
  Set<String> get files =>
      soundNames.keys.map(path).whereType<String>().toSet();
  final imported = <String>{};
  Future<void> clean(Set<String> keep) async {
    final stale = files.union(imported).difference(keep);
    if (stale.isNotEmpty) {
      try {
        await _channel.invokeMethod('forgetEffects', stale.toList());
      } catch (_) {}
    }
  }

  Future<void> play(AudioPlayer audio, String id) async {
    final file = path(id);
    final Source source = file == null
        ? AssetSource('tones/${index('profile')}-$id.wav')
        : DeviceFileSource(file);
    await audio.play(source, volume: volume);
  }

  List<int> get cards {
    final c = data['cards'];
    if (c is List &&
        c.length == 4 &&
        c.toSet().length == 4 &&
        c.every((i) => i is int && i >= 0 && i < 12)) {
      return c.cast<int>().toList();
    }
    return [0, 1, 2, 3];
  }

  static final options = suggestions.expand((s) => s).toList();
  bool get fixed => index('fixed', 0, 1) == 1;
  List<Suggestion> home(int deck) =>
      fixed ? [for (final k in cards) options[k]] : suggestions[deck];
  String get length => const [
    'Дай прямой ответ в одном-трёх предложениях, если вопрос это позволяет.',
    'Подбирай объём ответа по сложности вопроса.',
    'Ответь подробно, с пояснением и уместным примером.',
  ][index('length', 1)];
  double get gap => [8.0, 16.0, 26.0][index('spacing', 1)];
  int interval(bool words) =>
      (words ? [98, 64, 42] : [36, 21, 16])[index('pace', 1)];
  int budget(bool words) =>
      (words ? [3200, 1600, 1000] : [4800, 3000, 1600])[index('pace', 1)];
  BoxDecoration bubble() => BoxDecoration(
    color: [
      cobalt,
      dark.value ? const Color(0xff344762) : const Color(0xff435872),
      const Color(0xff126476),
    ][index('bubble')],
    borderRadius: index('bubble') == 0
        ? const BorderRadius.only(
            topLeft: Radius.circular(23),
            topRight: Radius.circular(23),
            bottomLeft: Radius.circular(23),
            bottomRight: Radius.circular(7),
          )
        : BorderRadius.circular(index('bubble') == 1 ? 13 : 26),
  );
}

class PersonalPanel extends StatefulWidget {
  const PersonalPanel(
    this.style, {
    super.key,
    required this.allowSounds,
    required this.typing,
    required this.font,
  });
  final Personal style;
  final bool allowSounds;
  final int typing, font;
  @override
  State<PersonalPanel> createState() => _PersonalPanelState();
}

class _PersonalPanelState extends State<PersonalPanel> {
  Personal get p => widget.style;
  int? section;
  int slot = 0;
  bool loading = false;
  String? warning;
  AudioPlayer? sample;
  @override
  void dispose() {
    sample?.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(PersonalPanel old) {
    super.didUpdateWidget(old);
    if (!widget.allowSounds && old.allowSounds) {
      sample?.stop();
    }
  }

  void change(String key, Object value) {
    setState(() => p.data[key] = value);
    if (key == 'gain') {
      sample?.setVolume(p.volume);
    }
  }

  Future<void> preview(String id) async {
    if (!widget.allowSounds) return;
    try {
      sample ??= AudioPlayer();
      await p.play(sample!, id);
      if (mounted && warning != null) setState(() => warning = null);
    } catch (_) {
      if (mounted) setState(() => warning = 'Не удалось воспроизвести звук');
    }
  }

  Future<void> pick(String id) async {
    if (loading) return;
    setState(() {
      loading = true;
      warning = null;
    });
    try {
      final f = await _channel.invokeMapMethod<String, String>('effectFile');
      if (f == null) return;
      if (!mounted) {
        await _channel.invokeMethod('forgetEffects', [f['path']]);
        return;
      }
      p.imported.add(f['path']!);
      setState(() {
        p.data['file.$id'] = f['path'];
        p.data['name.$id'] = f['name'];
        p.data['on.$id'] = true;
      });
      await preview(id);
    } catch (_) {
      if (mounted) {
        setState(() => warning = 'Выбери аудиофайл до 3 секунд и 1 МБ');
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Widget caption(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(
      text,
      style: TextStyle(color: muted, fontSize: 13, height: 1.35),
    ),
  );
  Widget strip(
    String key,
    String title,
    List<String> items, [
    int fallback = 0,
  ]) => OptionStrip(
    title,
    items,
    p.index(key, fallback, items.length - 1),
    (v) => change(key, v),
  );
  Widget slider(String key, String label) => Column(
    children: [
      Row(
        children: [
          Expanded(
            child: Text(label, style: TextStyle(fontSize: 15, color: ink)),
          ),
          VolumeNumber((p.fraction(key, .55) * 100).round()),
        ],
      ),
      Liquid(p.fraction(key, .55), (v) => change(key, v)),
      const SizedBox(height: 10),
    ],
  );
  Widget icon(String label, String glyph, VoidCallback tap, {Color? color}) =>
      Semantics(
        label: label,
        button: true,
        child: Press(
          tap,
          SizedBox.square(
            dimension: 44,
            child: Mark(glyph, color: color ?? blue, size: 21),
          ),
        ),
      );
  Widget sphere() => Column(
    children: [
      Center(
        child: SizedBox.square(
          dimension: 168,
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: Pulse(Phase.speaking, .8, () {}, () {}, look: p.look),
            ),
          ),
        ),
      ),
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          for (int i = 0; i < 5; i++)
            Semantics(
              button: true,
              selected: p.index('color', 0, 4) == i,
              label: const [
                'Синий',
                'Лазурный',
                'Янтарный',
                'Розовый',
                'Серебро',
              ][i],
              child: Press(
                () => change('color', i),
                SizedBox.square(
                  dimension: 44,
                  child: Center(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            Color.lerp(OrbLook.swatches[i], Colors.white, .53)!,
                            OrbLook.swatches[i],
                          ],
                        ),
                      ),
                      child: p.index('color', 0, 4) == i
                          ? const Mark(I.done, color: Colors.white, size: 20)
                          : null,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      const SizedBox(height: 12),
      strip('wave', 'Волны', ['Ленты', 'Прибой', 'Орбиты']),
      strip('size', 'Размер сферы', ['Меньше', 'Обычный', 'Больше'], 1),
      slider('energy', 'Интенсивность движения'),
    ],
  );
  Widget sounds() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      strip('profile', 'Набор звуков', ['Minimal', 'Glass', 'Futuristic']),
      slider('gain', 'Громкость эффектов'),
      caption(
        widget.allowSounds
            ? 'Динамик — прослушать. Скрепка — свой звук до 3 секунд и 1 МБ. У запуска микрофона нет эффекта.'
            : 'Для прослушивания включи звук в меню чата и «Звуки действий» в настройках.',
      ),
      for (final id in soundNames.keys) ...[
        Row(
          children: [
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => change('on.$id', !p.enabled(id)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Text(
                    soundNames[id]!,
                    style: TextStyle(
                      color: ink,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ),
            ),
            icon(
              'Прослушать · ${soundNames[id]}',
              I.speaker_2,
              () => preview(id),
              color: widget.allowSounds ? blue : muted,
            ),
            icon('Свой звук · ${soundNames[id]}', I.attach, () => pick(id)),
            Semantics(
              label: soundNames[id],
              child: Liquid(
                p.enabled(id) ? 1 : 0,
                (v) => change('on.$id', v > .5),
                toggle: true,
              ),
            ),
          ],
        ),
        if (p.path(id) != null)
          Row(
            children: [
              Expanded(
                child: Text(
                  p.data['name.$id'] as String,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: blue, fontSize: 13),
                ),
              ),
              icon(
                'Вернуть звук набора',
                I.close,
                () => setState(() {
                  p.data.remove('file.$id');
                  p.data.remove('name.$id');
                }),
              ),
            ],
          ),
        const Divider(height: 1),
      ],
      if (warning != null) caption(warning!),
      const SizedBox(height: 10),
    ],
  );

  Widget shortcuts() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      strip('fixed', 'Карточки на главном экране', ['Автосмена', 'Мой набор']),
      if (!p.fixed)
        caption(
          'После очистки чата появляется следующий набор из четырёх карточек.',
        )
      else ...[
        caption(
          'Коснись места в сетке и выбери команду ниже. Уже выбранные команды поменяются местами.',
        ),
        for (int r = 0; r < 2; r++)
          Row(
            children: [
              for (int j = r * 2; j < r * 2 + 2; j++)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(3),
                    child: Press(
                      () => setState(() => slot = j),
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: slot == j ? blue : Colors.transparent,
                          ),
                          color: slot == j
                              ? blue.withValues(alpha: .12)
                              : ink.withValues(alpha: .055),
                          borderRadius: BorderRadius.circular(15),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Mark(
                              Personal.options[p.cards[j]].$1,
                              color: blue,
                              size: 20,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              Personal.options[p.cards[j]].$2,
                              style: TextStyle(color: ink, fontSize: 14),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        const SizedBox(height: 10),
        for (final (i, e) in Personal.options.indexed)
          Press(
            () {
              final values = p.cards;
              final old = values.indexOf(i);
              if (old != -1) values[old] = values[slot];
              values[slot] = i;
              change('cards', values);
            },
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                children: [
                  Mark(e.$1, color: blue, size: 19),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      e.$2,
                      style: TextStyle(color: ink, fontSize: 15),
                    ),
                  ),
                  if (p.cards.contains(i))
                    Text(
                      '${p.cards.indexOf(i) + 1}',
                      style: TextStyle(
                        color: p.cards[slot] == i ? blue : muted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    ],
  );
  Widget chat() {
    const example = 'До встречи осталось 35 минут.';
    final words = widget.typing == 2;
    final style = TextStyle(
      color: ink,
      fontSize: const [15.0, 17.0, 20.0][widget.font],
      height: 1.45,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: Container(
            decoration: p.bubble(),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: const Text(
              'Сколько ещё времени?',
              style: TextStyle(color: Colors.white, fontSize: 15),
            ),
          ),
        ),
        SizedBox(height: p.gap),
        Text(
          'Атлас',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: blue,
          ),
        ),
        if (widget.typing == 0 || MediaQuery.disableAnimationsOf(context))
          Text(example, style: style)
        else
          WordAnswer(
            example,
            style,
            key: ValueKey((widget.typing, p.index('pace', 1))),
            byWord: words,
            interval: p.interval(words),
            budget: p.budget(words),
            onStep: () {},
          ),
        const SizedBox(height: 18),
        strip('bubble', 'Мои сообщения', ['Синие', 'Графит', 'Океан']),
        strip('spacing', 'Интервал между сообщениями', [
          'Плотный',
          'Обычный',
          'Шире',
        ], 1),
        strip('pace', 'Скорость печати', ['Плавно', 'Обычно', 'Быстро'], 1),
        if (widget.typing == 0)
          caption('Скорость применяется в режимах «По буквам» и «По словам».'),
        strip('length', 'Длина ответов ИИ', [
          'Кратко',
          'По задаче',
          'Подробно',
        ], 1),
        caption(
          'Это пожелание для модели. Размер шрифта задаётся в «Оформлении».',
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 8),
        child: Text(
          'Персонализация',
          style: TextStyle(
            color: ink,
            fontWeight: FontWeight.w600,
            fontSize: 18,
          ),
        ),
      ),
      for (final (i, e) in const [
        (I.waveform, 'Сфера'),
        (I.speaker_2, 'Звуки'),
        (I.apps, 'Карточки'),
        (I.text_quote, 'Чат'),
      ].indexed) ...[
        if (i != 0) const Divider(height: 1),
        Semantics(
          button: true,
          expanded: section == i,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              sample?.stop();
              setState(() => section = section == i ? null : i);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Row(
                children: [
                  Mark(e.$1, color: blue, size: 21),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      e.$2,
                      style: TextStyle(
                        color: ink,
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  AnimatedRotation(
                    turns: section == i ? .5 : 0,
                    duration: const Duration(milliseconds: 260),
                    curve: ease,
                    child: Mark(I.chevron_down, color: muted, size: 16),
                  ),
                ],
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration: Duration(
            milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 360,
          ),
          alignment: Alignment.topCenter,
          curve: Curves.easeOutCubic,
          child: section != i
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: switch (i) {
                    0 => sphere(),
                    1 => sounds(),
                    2 => shortcuts(),
                    _ => chat(),
                  },
                ),
        ),
      ],
    ],
  );
}
