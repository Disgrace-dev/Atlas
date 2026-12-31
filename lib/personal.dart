import 'dart:convert';
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'package:audioplayers/audioplayers.dart';

import 'orb.dart';

import 'suggestions.dart';

const soundNames = {
  'listen': 'Начало прослушивания',
  'heard': 'Конец прослушивания',
  'wake': 'Слово активации',
  'job': 'Завершение поручения',
  'hide': 'Закрытие мини-окна',
  'arrival': 'Появление сферы в интро',
  'spark': 'Сияние звезды в интро',
  'start': 'Переход из интро',
  'summon': 'Вызов помощника',
  'send': 'Отправка сообщения',
  'reply': 'Ответ получен',
  'success': 'Действие выполнено',
  'error': 'Ошибка',
  'end': 'Конец диалога',
  'confirm': 'Запрос разрешения',
  'saved': 'Запись в память',
};

const profiles = [
  'Minimal',
  'Crystal',
  'Atlas',
  'Pulse',
  'Space',
  'Mechanical',
  'Silent',
];

class Personal {
  static const key = 'atlas.personal.v1';
  final Map<String, dynamic> data;
  Personal([String? source]) : data = _decode(source);
  static Map<String, dynamic> _decode(String? source) {
    try {
      return (jsonDecode(source ?? '{}') as Map<String, dynamic>)..removeWhere(
        (k, v) =>
            k.startsWith('tone.') ||
            k == 'autoColor' ||
            k.startsWith('file.') ||
            k.startsWith('name.'),
      );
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

  bool get ownColors =>
      data['ownColors'] == true ||
      (data['ownColors'] == null && (rgb != null || data['secondary'] != null));
  String get colorKey => 'rgb';
  int? get rgb => data['rgb'] as int?;
  OrbLook get look => lookWith(index('color', 0, 4));
  OrbLook lookWith(int tint) => OrbLook(
    tint: tint,
    material: index('material', 0, 6),
    speed: fraction('speed', .55),
    glow: fraction('glow', .55),
    wave: data['waveMode'] == true,
    primary: ownColors && rgb != null ? Color(rgb!) : null,
    secondary: ownColors && data['secondary'] is int
        ? Color(data['secondary'])
        : null,
    shape: index('wave'),
    size: [.8, 1.0, 1.16][index('size', 1)],
    intensity: fraction('energy', .55),
  );
  double get volume => fraction('gain', .55);
  int tone(String id) => index('profile', 0, 6);
  bool enabled(String id) => tone(id) != 6 && data['on.$id'] != false;
  Future<void> play(AudioPlayer audio, String id) async {
    if (tone(id) == 6) return;
    await audio.play(AssetSource('tones/${tone(id)}-$id.wav'), volume: volume);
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
    gradient: index('finish') == 1
        ? LinearGradient(
            colors: [cobalt, Color.lerp(cobalt, const Color(0xff001437), .32)!],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          )
        : null,
    border: index('finish') == 2
        ? Border.all(color: Colors.white.withValues(alpha: .58), width: 1.4)
        : null,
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

class AccentPicker extends StatefulWidget {
  const AccentPicker(this.index, this.onSelect, {super.key});
  final int index;
  final ValueChanged<int> onSelect;
  @override
  State<AccentPicker> createState() => _AccentPickerState();
}

class _AccentPickerState extends State<AccentPicker>
    with SingleTickerProviderStateMixin {
  static const names = ['Синий', 'Лазурный', 'Янтарный', 'Розовый', 'Серебро'];
  int? hover;
  OverlayEntry? curtain;
  late final motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 175),
    reverseDuration: const Duration(milliseconds: 270),
  );
  @override
  void dispose() {
    curtain?.remove();
    motion.dispose();
    super.dispose();
  }

  Future<void> choose(int i) async {
    if (curtain != null) return;
    setState(() => hover = null);
    if (i == widget.index) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      widget.onSelect(i);
      return;
    }
    final box = context.findRenderObject() as RenderBox;
    final center = box.localToGlobal(
      Offset(box.size.width * (i + .5) / names.length, box.size.height * .58),
    );
    final color = Color.lerp(
      dark.value ? const Color(0xff101923) : Colors.white,
      OrbLook.swatches[i],
      .19,
    )!;
    final entry = OverlayEntry(
      builder: (_) => Positioned.fill(
        child: AbsorbPointer(
          child: AnimatedBuilder(
            animation: motion,
            builder: (_, _) => ClipPath(
              clipper: _Reveal(
                center,
                Curves.easeInOutCubic.transform(motion.value),
              ),
              child: ColoredBox(color: color),
            ),
          ),
        ),
      ),
    );
    curtain = entry;
    Overlay.of(context, rootOverlay: true).insert(entry);
    try {
      await motion.forward(from: 0).orCancel;
      if (!mounted) return;
      widget.onSelect(i);
      await motion.reverse().orCancel;
    } on TickerCanceled {
      return;
    } finally {
      if (mounted) {
        entry.remove();
        curtain = null;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = hover ?? widget.index;
    final duration = Duration(
      milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 200,
    );
    return Column(
      children: [
        Row(
          children: [
            Text(
              'Акцент',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w500,
                color: ink,
              ),
            ),
            const Spacer(),
            AnimatedSwitcher(
              duration: duration,
              child: Text(
                names[current],
                key: ValueKey(current),
                style: TextStyle(
                  fontSize: 14,
                  color: dark.value
                      ? accentLights[current]
                      : accentFills[current],
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (_, c) {
            final step = c.maxWidth / names.length;
            int at(double x) => (x / step).floor().clamp(0, names.length - 1);
            void preview(double x) {
              final i = at(x);
              if (i != hover) setState(() => hover = i);
            }

            void cancel() => setState(() => hover = null);
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              onTapUp: (d) => choose(at(d.localPosition.dx)),
              onHorizontalDragStart: (d) => preview(d.localPosition.dx),
              onHorizontalDragUpdate: (d) => preview(d.localPosition.dx),
              onHorizontalDragCancel: cancel,
              onHorizontalDragEnd: (_) => choose(hover ?? widget.index),
              child: Container(
                height: 56,
                decoration: BoxDecoration(
                  color: ink.withValues(alpha: .055),
                  borderRadius: BorderRadius.circular(28),
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    AnimatedPositioned(
                      duration: duration,
                      curve: Curves.easeOutBack,
                      left: (current + .5) * step - 22,
                      top: 6,
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            width: 2,
                            color: dark.value
                                ? accentLights[current]
                                : accentFills[current],
                          ),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        for (int i = 0; i < names.length; i++)
                          Expanded(
                            child: Semantics(
                              button: true,
                              selected: i == current,
                              label: names[i],
                              onTap: () => choose(i),
                              child: SizedBox(
                                height: 56,
                                child: Center(
                                  child: AnimatedScale(
                                    duration: duration,
                                    curve: Curves.easeOutBack,
                                    scale: i == current ? 1.12 : 1,
                                    child: Container(
                                      width: 32,
                                      height: 32,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        gradient: LinearGradient(
                                          begin: Alignment.topLeft,
                                          end: Alignment.bottomRight,
                                          colors: [
                                            Color.lerp(
                                              OrbLook.swatches[i],
                                              Colors.white,
                                              .53,
                                            )!,
                                            OrbLook.swatches[i],
                                          ],
                                        ),
                                      ),
                                      child: AnimatedOpacity(
                                        duration: duration,
                                        opacity: i == current ? 1 : 0,
                                        child: const Center(
                                          child: Mark(
                                            I.done,
                                            color: Colors.white,
                                            size: 19,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 16),
      ],
    );
  }
}

class _Reveal extends CustomClipper<Path> {
  const _Reveal(this.center, this.progress);
  final Offset center;
  final double progress;
  @override
  Path getClip(Size size) => Path()
    ..addOval(
      Rect.fromCircle(
        center: center,
        radius: size.longestSide * 1.42 * progress,
      ),
    );
  @override
  bool shouldReclip(_Reveal old) =>
      old.progress != progress || old.center != center;
}

class PersonalPanel extends StatefulWidget {
  const PersonalPanel(
    this.style, {
    super.key,
    required this.part,
    this.onEdit,
    required this.allowSounds,
    required this.typing,
    required this.font,
  });
  final Personal style;
  final int part;
  final VoidCallback? onEdit;
  final bool allowSounds;
  final int typing, font;
  @override
  State<PersonalPanel> createState() => _PersonalPanelState();
}

class _PersonalPanelState extends State<PersonalPanel> {
  Personal get p => widget.style;
  int slot = 0;

  String? warning;
  AudioPlayer? sample;
  String? audition;
  StreamSubscription<void>? completed;
  Timer? release;
  void endSample() {
    release?.cancel();
    release = Timer(const Duration(milliseconds: 260), () {
      if (mounted) setState(() => audition = null);
    });
  }

  @override
  void dispose() {
    completed?.cancel();
    release?.cancel();
    sample?.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(PersonalPanel old) {
    super.didUpdateWidget(old);
    if (!widget.allowSounds && old.allowSounds) {
      sample?.stop();
      audition = null;
    }
  }

  void change(String key, Object value) {
    setState(() => p.data[key] = value);
    widget.onEdit?.call();
    if (key == 'gain') {
      sample?.setVolume(p.volume);
    }
  }

  Future<void> preview(String id, {bool restart = false}) async {
    if (!widget.allowSounds) return;
    try {
      sample ??= AudioPlayer();
      completed ??= sample!.onPlayerComplete.listen((_) => endSample());
      release?.cancel();
      if (restart) {
        await sample!.stop();
        if (!mounted) return;
      } else if (audition == id) {
        await sample!.stop();
        endSample();
        return;
      }
      setState(() => audition = id);
      if (p.tone(id) == 6) {
        endSample();
        return;
      }
      await p.play(sample!, id);
      if (mounted && warning != null) setState(() => warning = null);
    } catch (_) {
      endSample();
      if (mounted) setState(() => warning = 'Не удалось воспроизвести звук');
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
            child: MotionIcon(glyph, color: color ?? blue, size: 21),
          ),
        ),
      );
  Widget sphere() => Column(
    children: [
      strip('wave', 'Волны', ['Ленты', 'Прибой', 'Орбиты']),
      strip('size', 'Размер сферы', ['Меньше', 'Обычный', 'Больше'], 1),
      slider('energy', 'Интенсивность движения'),
    ],
  );
  Widget sounds() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      StyleChoices(
        profiles,
        p.index('profile', 0, 6),
        (i) {
          change('profile', i);
          unawaited(preview('reply', restart: true));
        },
        icons: (i, c) => Mark(
          const [
            I.speaker_1,
            I.bell,
            I.waveform,
            I.bolt,
            I.moon,
            I.slider_horizontal_3,
            I.speaker_slash,
          ][i],
          color: c,
          size: 21,
        ),
      ),
      const SizedBox(height: 14),
      slider('gain', 'Громкость эффектов'),
      if (p.index('profile', 0, 6) != 6)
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
                audition == id ? I.waveform : I.speaker_2,
                () => preview(id),
                color: widget.allowSounds ? blue : muted,
              ),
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
      AnimatedSwitcher(
        duration: Duration(
          milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 400,
        ),
        switchInCurve: ease,
        switchOutCurve: Curves.easeInOut,
        transitionBuilder: (w, a) => SizeTransition(
          sizeFactor: a,
          alignment: Alignment.topCenter,
          child: FadeTransition(opacity: a, child: w),
        ),
        child: p.fixed
            ? Column(
                children: [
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
                                      color: slot == j
                                          ? blue
                                          : Colors.transparent,
                                    ),
                                    color: slot == j
                                        ? blue.withValues(alpha: .12)
                                        : ink.withValues(alpha: .055),
                                    borderRadius: BorderRadius.circular(15),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Mark(
                                        Personal.options[p.cards[j]].$1,
                                        color: blue,
                                        size: 20,
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        Personal.options[p.cards[j]].$2,
                                        style: TextStyle(
                                          color: ink,
                                          fontSize: 14,
                                        ),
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
              )
            : const SizedBox.shrink(),
      ),
    ],
  );
  Widget chat() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        strip('finish', 'Поверхность', ['Ровная', 'Градиент', 'Кант']),
        strip('bubble', 'Мои сообщения', ['Акцент', 'Графит', 'Океан']),
        strip('spacing', 'Интервал между сообщениями', [
          'Плотный',
          'Обычный',
          'Шире',
        ], 1),
        strip('pace', 'Скорость печати', ['Плавно', 'Обычно', 'Быстро'], 1),
        if (widget.typing == 0)
          caption('Скорость применяется в режимах «По буквам» и «По словам».'),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => switch (widget.part) {
    0 => sphere(),
    1 => sounds(),
    2 => shortcuts(),
    _ => chat(),
  };
}
