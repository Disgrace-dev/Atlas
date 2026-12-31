import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';

import 'orb.dart';
import 'personal.dart';
import 'live.dart';

const palettes = <String, List<int>>{
  'Glacier': [0xff238bea, 0xffb7e9ff],
  'Midnight': [0xff3458d9, 0xff637da7],
  'Solar': [0xffea631a, 0xffffbf49],
  'Arctic': [0xff439ac9, 0xffecfbff],
  'Titanium': [0xff707e8e, 0xffd0d5df],
  'Ocean': [0xff008bb5, 0xff20d8d1],
  'Crimson': [0xffd22550, 0xfffe8096],
};
const modes = [
  'Классика',
  'Плазма',
  'Металл',
  'Сияние',
  'Нейроны',
  'Частицы',
  'Ядро',
];
const bridge = MethodChannel('jarvis/actions');
Future<void> applyAppearance(Personal p, {bool audible = true}) async {
  customColor.value = p.data['rgb'] is int ? Color(p.data['rgb']) : null;
  trueBlack.value = p.data['black'] == true;
  typeChoice.value = p.index('font');
  accentIndex.value = p.look.tint;
  try {
    final v = await bridge.invokeMethod<int>('appearance', {
      'auto': p.data['autoColor'] == true,
      'blur': (p.fraction('blur', .4) * 75).round(),
      'opacity': p.fraction('glass', .92),
      'widget': p.fraction('widget', .84),
      'tone': p.data['rgb'] ?? accentFills[p.look.tint].toARGB32(),
      'shortcuts': p.data['shortcuts'] ?? [0, 1, 2, 3],
      'mini': p.index('mini'),
      'sound': p.tone('job'),
      'soundOn': audible && p.enabled('job'),
      'gain': p.volume,
      'island': p.data['island'] == true,
    });
    if (v != null && v != 0 && p.data['autoColor'] == true) {
      customColor.value = Color(v);
    }
  } catch (_) {}
}

class Studio extends StatefulWidget {
  const Studio(this.style, {super.key});
  final Personal style;
  @override
  State<Studio> createState() => _Studio();
}

class _Studio extends State<Studio> {
  late final p = Personal(widget.style.encode());
  int channel = 0;
  int phase = 0;
  String? error;
  final hex = TextEditingController();
  Color get color => Color(
    p.data[channel == 0 ? 'rgb' : 'secondary'] ??
        (channel == 0 ? cobalt.toARGB32() : 0xff98e8ff),
  );
  void updateHex() {
    hex.text = color.toARGB32().toRadixString(16).substring(2).toUpperCase();
  }

  @override
  void initState() {
    super.initState();
    updateHex();
  }

  @override
  void dispose() {
    hex.dispose();
    super.dispose();
  }

  void change(String k, dynamic v) => setState(() => p.data[k] = v);
  void setColor(int n, {bool field = true}) {
    setState(() {
      p.data[channel == 0 ? 'rgb' : 'secondary'] = 0xff000000 | n;
      p.data['autoColor'] = false;
      if (field) updateHex();
    });
  }

  Widget heading(String t) => Padding(
    padding: const EdgeInsets.only(top: 21, bottom: 9),
    child: Text(
      t,
      style: TextStyle(color: ink, fontSize: 18, fontWeight: FontWeight.w700),
    ),
  );
  Widget choice(String k, List<String> items) => Wrap(
    spacing: 6,
    runSpacing: 6,
    children: [
      for (final (i, t) in items.indexed)
        Press(
          () => change(k, i),
          AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: p.index(k, 0, items.length - 1) == i
                  ? cobalt
                  : muted.withValues(alpha: .11),
              borderRadius: BorderRadius.circular(26),
            ),
            child: Text(
              t,
              style: TextStyle(
                color: p.index(k, 0, items.length - 1) == i
                    ? Colors.white
                    : ink,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ),
    ],
  );
  Widget sw(String k, String t) => Row(
    children: [
      Expanded(
        child: Text(t, style: TextStyle(color: ink)),
      ),
      Liquid(p.data[k] == true ? 1 : 0, (v) => change(k, v > .5), toggle: true),
    ],
  );
  Widget slider(String k, String t, double f) => Column(
    children: [
      Row(
        children: [
          Expanded(
            child: Text(t, style: TextStyle(color: ink)),
          ),
          VolumeNumber((100 * p.fraction(k, f)).round()),
        ],
      ),
      Liquid(p.fraction(k, f), (v) => change(k, v)),
    ],
  );
  Future<void> photo() async {
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1200,
        maxHeight: 2100,
        imageQuality: 74,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (bytes.length > 1600000) throw const FormatException();
      if (mounted) {
        setState(() {
          p.data['backdrop'] = base64Encode(bytes);
          p.data['scene'] = 2;
          error = null;
        });
      }
    } catch (_) {
      if (mounted) setState(() => error = 'Выберите снимок меньшего размера.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final custom = (p.data['palettes'] as List? ?? []).cast<List>();
    return Scaffold(
      backgroundColor: paper,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.pop(context, false),
                    icon: Mark(I.close, color: muted, size: 21),
                  ),
                  Expanded(
                    child: Text(
                      'Студия',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                        color: ink,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () {
                      widget.style.data
                        ..clear()
                        ..addAll(p.data);
                      Navigator.pop(context, true);
                    },
                    icon: Mark(I.done, color: blue, size: 24),
                  ),
                ],
              ),
            ),
            if (MediaQuery.viewInsetsOf(context).bottom == 0 &&
                MediaQuery.sizeOf(context).height > 520)
              SizedBox(
                height: math.min(183, MediaQuery.sizeOf(context).height * .22),
                child: AspectRatio(
                  aspectRatio: 1,
                  child: Pulse(
                    [
                      Phase.idle,
                      Phase.listening,
                      Phase.thinking,
                      Phase.speaking,
                    ][phase],
                    .8,
                    () => setState(() => phase = (phase + 1) % 4),
                    () {},
                    look: p.look,
                  ),
                ),
              ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(22, 0, 22, 44),
                physics: const BouncingScrollPhysics(),
                children: [
                  Text(
                    'Коснитесь сферы для смены состояния',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: muted, fontSize: 13),
                  ),
                  heading('Материал сферы'),
                  choice('material', modes),
                  slider('glow', 'Свечение', .55),
                  slider('speed', 'Скорость потоков', .55),
                  sw('waveMode', 'Превращать в волну при разговоре'),
                  sw('noOrb', 'Скрыть сферу в чате'),
                  heading('Палитра'),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final (i, e) in [
                        ...palettes.entries,
                        ...custom.indexed.map(
                          (v) => MapEntry('Моя ${v.$1 + 1}', v.$2.cast<int>()),
                        ),
                      ].indexed)
                        Press(
                          () => setState(() {
                            p.data['rgb'] = e.value.first;
                            p.data['secondary'] = e.value.last;
                            p.data['autoColor'] = false;
                            updateHex();
                          }),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 13,
                              vertical: 10,
                            ),
                            decoration: surfaceStyle(24),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 21,
                                  height: 21,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    gradient: LinearGradient(
                                      colors: e.value.map(Color.new).toList(),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 7),
                                Text(e.key, style: TextStyle(color: ink)),
                                if (i >= palettes.length)
                                  GestureDetector(
                                    onTap: () => change(
                                      'palettes',
                                      custom.toList()
                                        ..removeAt(i - palettes.length),
                                    ),
                                    child: Mark(
                                      I.close,
                                      size: 18,
                                      color: muted,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  OptionStrip(
                    'Цвет',
                    ['Акцент', 'Перелив'],
                    channel,
                    (v) => setState(() {
                      channel = v;
                      updateHex();
                    }),
                  ),
                  Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: TextField(
                          controller: hex,
                          style: TextStyle(color: ink),
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(
                              RegExp('[0-9a-fA-F]'),
                            ),
                            LengthLimitingTextInputFormatter(6),
                          ],
                          decoration: const InputDecoration(
                            prefixText: '# ',
                            labelText: 'HEX',
                          ),
                          onChanged: (v) {
                            if (v.length == 6) {
                              setColor(int.parse(v, radix: 16), field: false);
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                  for (final (i, t) in ['R', 'G', 'B'].indexed)
                    Row(
                      children: [
                        Text(t, style: TextStyle(color: muted)),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Liquid(
                            ((color.toARGB32() >> ((2 - i) * 8)) & 255) / 255,
                            (v) {
                              final shift = (2 - i) * 8;
                              setColor(
                                (color.toARGB32() & ~(255 << shift)) |
                                    ((v * 255).round() << shift),
                              );
                            },
                          ),
                        ),
                        SizedBox(
                          width: 36,
                          child: Text(
                            ((color.toARGB32() >> ((2 - i) * 8)) & 255)
                                .toString(),
                            textAlign: TextAlign.right,
                            style: TextStyle(color: ink),
                          ),
                        ),
                      ],
                    ),
                  TextButton(
                    onPressed: custom.length >= 12
                        ? null
                        : () => change('palettes', [
                            ...custom,
                            [
                              p.data['rgb'] ?? cobalt.toARGB32(),
                              p.data['secondary'] ?? 0xff98e8ff,
                            ],
                          ]),
                    child: const Text('Сохранить палитру'),
                  ),
                  sw('autoColor', 'Акцент из обоев Android'),
                  sw('black', 'AMOLED в тёмной теме'),
                  heading('Шрифт'),
                  choice('font', ['Основной', 'Nunito', 'Системный']),
                  heading('Фон'),
                  choice('scene', ['Обычный', 'В движении', 'Снимок']),
                  Row(
                    children: [
                      TextButton(
                        onPressed: photo,
                        child: const Text('Выбрать снимок'),
                      ),
                      if (p.data['backdrop'] != null)
                        TextButton(
                          onPressed: () => setState(() {
                            p.data.remove('backdrop');
                            p.data['scene'] = 0;
                          }),
                          child: const Text('Удалить'),
                        ),
                    ],
                  ),
                  if (error != null)
                    Text(error!, style: TextStyle(color: muted)),
                  if (p.data['backdrop'] != null)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(19),
                      child: Image.memory(
                        base64Decode(p.data['backdrop']),
                        height: 90,
                        fit: BoxFit.cover,
                      ),
                    ),
                  heading('Мини-окно'),
                  choice('mini', ['Обычное', 'Без подсказок', 'Только голос']),
                  slider('glass', 'Непрозрачность', .92),
                  slider('blur', 'Размытие', .4),
                  Text(
                    'Размытие других приложений зависит от устройства.',
                    style: TextStyle(fontSize: 13, color: muted),
                  ),
                  sw('island', 'Компактный голосовой диалог'),
                  heading('Виджеты'),
                  slider('widget', 'Непрозрачность фона', .84),
                  for (int n = 0; n < 4; n++)
                    DropdownButton<int>(
                      value: (p.data['shortcuts'] ?? [0, 1, 2, 3])[n],
                      isExpanded: true,
                      items: [
                        for (final (i, t) in [
                          'Голос',
                          'Планы',
                          'Память',
                          'Камера',
                          'Галерея',
                          'Файл',
                          'Агент',
                        ].indexed)
                          DropdownMenuItem(
                            value: i,
                            child: Text('${n + 1}   $t'),
                          ),
                      ],
                      onChanged: (v) {
                        if (v != null) {
                          change(
                            'shortcuts',
                            List<int>.from(p.data['shortcuts'] ?? [0, 1, 2, 3])
                              ..[n] = v,
                          );
                        }
                      },
                    ),
                  TextButton(
                    onPressed: () async {
                      try {
                        final text = await bridge.invokeMethod<String>(
                          'floating',
                        );
                        if (mounted) setState(() => error = text);
                      } catch (_) {
                        if (mounted) {
                          setState(
                            () =>
                                error = 'Откройте настройки наложений Android.',
                          );
                        }
                      }
                    },
                    child: const Text('Показать или убрать плавающую сферу'),
                  ),
                  if (error != null)
                    Text(error!, style: TextStyle(color: muted)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class BackdropScene extends StatefulWidget {
  const BackdropScene({
    required this.style,
    required this.decoration,
    required this.child,
    required this.mini,
    super.key,
  });
  final Personal style;
  final BoxDecoration decoration;
  final Widget child;
  final bool mini;
  @override
  State<BackdropScene> createState() => _Scene();
}

class _Scene extends State<BackdropScene> with SingleTickerProviderStateMixin {
  late final clock = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 26),
  );
  String? cached;
  Uint8List? bytes;
  @override
  void dispose() {
    clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.style;
    final mode = p.index('scene');
    final animate =
        mode == 1 &&
        !MediaQuery.disableAnimationsOf(context) &&
        !(dark.value && trueBlack.value);
    if (animate != clock.isAnimating) {
      if (animate) {
        clock.repeat();
      } else {
        clock.stop();
      }
    }
    if (cached != p.data['backdrop']) {
      cached = p.data['backdrop'];
      bytes = cached == null ? null : base64Decode(cached!);
    }
    final amoled = dark.value && trueBlack.value;
    final blur = p.fraction('blur', .4) * 14;
    return Stack(
      fit: StackFit.expand,
      children: [
        AnimatedBuilder(
          animation: clock,
          builder: (_, child) {
            final angle = clock.value * math.pi * 2;
            return Opacity(
              opacity: widget.mini ? .3 + .7 * p.fraction('glass', .92) : 1,
              child: DecoratedBox(
                decoration: amoled
                    ? const BoxDecoration(color: Colors.black)
                    : !animate
                    ? widget.decoration
                    : BoxDecoration(
                        gradient: RadialGradient(
                          center: Alignment(
                            math.cos(angle) * .78,
                            math.sin(angle) * .74,
                          ),
                          radius: 1.28,
                          colors: [
                            Color.lerp(paper, accentGlow, .42)!,
                            paper,
                            Color.lerp(
                              paper,
                              p.look.secondary ?? accentGlow,
                              .20,
                            )!,
                          ],
                        ),
                      ),
                child: child,
              ),
            );
          },
          child: mode == 2 && !amoled && bytes != null
              ? ImageFiltered(
                  imageFilter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
                  child: Image.memory(
                    bytes!,
                    fit: BoxFit.cover,
                    color: paper.withValues(alpha: .62),
                    colorBlendMode: BlendMode.srcOver,
                  ),
                )
              : null,
        ),
        widget.child,
      ],
    );
  }
}
