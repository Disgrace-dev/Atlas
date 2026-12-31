import 'package:flutter/gestures.dart';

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
  customColor.value = p.rgb == null ? null : Color(p.rgb!);
  trueBlack.value = p.data['black'] == true;

  accentIndex.value = p.look.tint;
  try {
    final v = await bridge.invokeMethod<int>('appearance', {
      'auto': p.data['autoColor'] == true,
      'blur': (p.fraction('blur', .4) * 75).round(),
      'opacity': p.fraction('glass', .92),
      'widget': p.fraction('widget', .84),
      'tone': p.rgb ?? accentFills[p.look.tint].toARGB32(),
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
    (channel == 0 ? p.rgb : p.data['secondary']) ??
        (channel == 0 ? accentFills[p.look.tint].toARGB32() : 0xff98e8ff),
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

  void change(String k, dynamic v) => setState(() {
    p.data[k] = v;
    if (k == 'separate') updateHex();
  });
  void setColor(int n, {bool field = true}) {
    setState(() {
      p.data[channel == 0 ? p.colorKey : 'secondary'] = 0xff000000 | n;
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
      Liquid(
        (p.data[k] ?? k.startsWith('day.')) == true ? 1 : 0,
        (v) => change(k, v > .5),
        toggle: true,
      ),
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
                            p.data[p.colorKey] = e.value.first;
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
                  const SizedBox(height: 14),
                  Spectrum(color, (v) => setColor(v.toARGB32())),
                  const SizedBox(height: 8),
                  StudioButton(
                    onPressed: custom.length >= 12
                        ? null
                        : () => change('palettes', [
                            ...custom,
                            [
                              p.rgb ?? accentFills[p.look.tint].toARGB32(),
                              p.data['secondary'] ?? 0xff98e8ff,
                            ],
                          ]),
                    child: const Text('Сохранить палитру'),
                  ),
                  sw('autoColor', 'Акцент из обоев Android'),
                  sw('black', 'AMOLED в тёмной теме'),
                  sw('separate', 'Разные акценты для дня и ночи'),
                  Text(
                    dark.value
                        ? 'Сейчас настраивается тёмная тема'
                        : 'Сейчас настраивается светлая тема',
                    style: TextStyle(color: muted, fontSize: 13),
                  ),
                  heading('Фон'),
                  choice('scene', ['Обычный', 'В движении', 'Снимок']),
                  Wrap(
                    spacing: 6,
                    children: [
                      StudioButton(
                        onPressed: photo,
                        child: const Text('Выбрать снимок'),
                      ),
                      if (p.data['backdrop'] != null)
                        StudioButton(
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
                  heading('Календарные темы'),
                  choice('season', seasonNames),
                  sw('holidays', 'Оформление в праздники'),
                  if (p.data['holidays'] == true) ...[
                    for (final h in festivals.keys) sw('day.$h', h),
                  ],
                  slider('density', 'Количество частиц', .45),
                  StudioSample(p),
                  heading('Мини-окно'),
                  choice('mini', ['Обычное', 'Без подсказок', 'Только голос']),
                  slider('glass', 'Непрозрачность', .92),
                  slider('blur', 'Размытие', .4),
                  StudioSample(p, mini: true),
                  Text(
                    'Размытие других приложений зависит от устройства.',
                    style: TextStyle(fontSize: 13, color: muted),
                  ),
                  sw('island', 'Компактный голосовой диалог'),
                  heading('Виджеты'),
                  slider('widget', 'Непрозрачность фона', .84),
                  WidgetPanel(p, (items) => change('shortcuts', items)),
                  const SizedBox(height: 28),
                  StudioButton(
                    onPressed: () => setState(() {
                      p.data.removeWhere((k, v) => studioKeys.contains(k));
                      channel = 0;
                      phase = 0;
                      error = null;
                      updateHex();
                    }),
                    child: const Text("Сбросить настройки студии"),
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
        if (themeFor(p, DateTime.now()) != null) Festive(p),
        widget.child,
      ],
    );
  }
}

bool themeDark(String v) => v == 'system'
    ? WidgetsBinding.instance.platformDispatcher.platformBrightness ==
          Brightness.dark
    : v == 'dark';
Future<void> themeCurtain(BuildContext c, String v, VoidCallback change) async {
  if (MediaQuery.disableAnimationsOf(c) || themeDark(v) == dark.value) {
    change();
    return;
  }
  final state = Overlay.of(c, rootOverlay: true);
  final ctrl = AnimationController(
    vsync: state,
    duration: const Duration(milliseconds: 195),
  );
  final sheet = OverlayEntry(
    builder: (_) => Positioned.fill(
      child: AbsorbPointer(
        child: AnimatedBuilder(
          animation: ctrl,
          builder: (_, _) => FractionallySizedBox(
            alignment: Alignment.topCenter,
            heightFactor: Curves.easeInOutCubic.transform(ctrl.value),
            child: ColoredBox(
              color: themeDark(v) ? const Color(0xff101923) : Colors.white,
            ),
          ),
        ),
      ),
    ),
  );
  state.insert(sheet);
  try {
    await ctrl.forward();
    if (c.mounted) change();
    await ctrl.reverse();
  } finally {
    sheet.remove();
    ctrl.dispose();
  }
}

class StudioButton extends StatelessWidget {
  const StudioButton({required this.onPressed, required this.child, super.key});
  final VoidCallback? onPressed;
  final Widget child;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Press(
      onPressed,
      AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        constraints: const BoxConstraints(minHeight: 46),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: blue.withValues(alpha: onPressed == null ? 0.04 : .13),
          border: Border.all(color: blue.withValues(alpha: .14)),
          borderRadius: BorderRadius.circular(24),
        ),
        child: DefaultTextStyle(
          style: TextStyle(
            fontFamily: 'Inter',
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: onPressed == null ? muted : blue,
          ),
          textAlign: TextAlign.center,
          child: child,
        ),
      ),
    ),
  );
}

const seasonNames = ['Выкл', 'По сезону', 'Зима', 'Весна', 'Лето', 'Осень'];
const festivals = {
  'Новый год': 0,
  '14 февраля': 1,
  '8 марта': 2,
  'Хэллоуин': 3,
};
final studioKeys = {
  'font',
  'rgb',
  'separate',
  'nightRgb',
  'dayRgb',
  'secondary',
  'autoColor',
  'black',
  'material',
  'glow',
  'speed',
  'waveMode',
  'noOrb',
  'palettes',
  'scene',
  'backdrop',
  'mini',
  'glass',
  'blur',
  'island',
  'widget',
  'shortcuts',
  'season',
  'density',
  'holidays',
  for (final h in festivals.keys) 'day.$h',
};
int? themeFor(Personal p, DateTime d) {
  if (p.data['holidays'] == true) {
    final n = d.month * 100 + d.day;
    final h = n >= 1225 || n <= 108
        ? 0
        : n == 214
        ? 1
        : n == 308
        ? 2
        : n == 1031
        ? 3
        : null;
    if (h != null && p.data['day.${festivals.keys.elementAt(h)}'] != false) {
      return 4 + h;
    }
  }
  final i = p.index('season', 0, 5);
  return i == 0
      ? null
      : i == 1
      ? d.month % 12 ~/ 3
      : i - 2;
}

class Festive extends StatefulWidget {
  const Festive(this.p, {super.key});
  final Personal p;
  @override
  State<Festive> createState() => _Festive();
}

class _Festive extends State<Festive> with SingleTickerProviderStateMixin {
  late final clock = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 18),
  );
  @override
  void dispose() {
    clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      clock.stop();
    } else if (!clock.isAnimating) {
      clock.repeat();
    }
    final kind = themeFor(widget.p, DateTime.now());
    if (kind == null) return const SizedBox.shrink();
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size.infinite,
          painter: _Falling(
            clock,
            kind,
            (10 + widget.p.fraction('density', .45) * 54).round(),
          ),
        ),
      ),
    );
  }
}

class _Falling extends CustomPainter {
  _Falling(this.clock, this.kind, this.count) : super(repaint: clock);
  final Animation<double> clock;
  final int kind, count;
  @override
  bool shouldRepaint(_Falling old) => kind != old.kind || count != old.count;
  @override
  void paint(Canvas c, Size s) {
    final color = Color(
      [
        0xff72c4ff,
        0xffff80a4,
        0xffffb628,
        0xffee792e,
        0xff64baff,
        0xffef4770,
        0xffff79a8,
        0xffef7720,
      ][kind],
    );
    final paint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          color.withValues(alpha: .17),
          color.withValues(alpha: 0),
          color.withValues(alpha: .08),
        ],
      ).createShader(Offset.zero & s);
    c.drawRect(Offset.zero & s, paint);
    paint.shader = null;
    final rand = math.Random(268);
    for (int i = 0; i < count; i++) {
      final a = clock.value * math.pi * 2 + i;
      final x = rand.nextDouble() * s.width + math.sin(a) * 14,
          y =
              ((rand.nextDouble() + clock.value * (1 + i % 2)) % 1) *
                  (s.height + 24) -
              12;
      c.save();
      c.translate(x, y);
      c.rotate(a);
      final r = rand.nextDouble() * 4 + 2;
      paint.color = (kind == 4 && i.isEven ? const Color(0xffffb842) : color)
          .withValues(alpha: .48);
      if (kind == 0 || kind == 4) {
        paint.strokeWidth = 1.2;
        for (var j = 0; j < 3; j++) {
          c.rotate(math.pi / 3);
          c.drawLine(Offset(-r, 0), Offset(r, 0), paint);
        }
      } else if (kind == 5) {
        c.drawPath(
          Path()
            ..moveTo(0, r)
            ..cubicTo(-2 * r, 0, -r, -r * 1.6, 0, -r * .55)
            ..cubicTo(r, -r * 1.6, r * 2, 0, 0, r),
          paint,
        );
      } else if (kind == 1 || kind == 6) {
        for (int j = 0; j < 5; j++) {
          c.rotate(2 * math.pi / 5);
          c.drawCircle(Offset(0, r * .6), r * .42, paint);
        }
      } else if (kind == 3) {
        c.drawPath(
          Path()
            ..moveTo(0, -r)
            ..quadraticBezierTo(r, 0, 0, r)
            ..quadraticBezierTo(-r, 0, 0, -r),
          paint,
        );
      } else {
        c.drawCircle(Offset.zero, r * .76, paint);
        if (kind == 7) {
          paint.color = paper;
          c.drawCircle(Offset(-r * .3, 0), r * .15, paint);
          c.drawCircle(Offset(r * .3, 0), r * .15, paint);
        }
      }
      c.restore();
    }
  }
}

class Spectrum extends StatefulWidget {
  const Spectrum(this.color, this.select, {super.key});
  final Color color;
  final ValueChanged<Color> select;
  @override
  State<Spectrum> createState() => _Spectrum();
}

class _Spectrum extends State<Spectrum> {
  late HSVColor hsv = HSVColor.fromColor(widget.color);
  @override
  void didUpdateWidget(Spectrum old) {
    super.didUpdateWidget(old);
    if (widget.color.toARGB32() != hsv.toColor().toARGB32()) {
      hsv = HSVColor.fromColor(widget.color);
    }
  }

  Widget area(bool hue) => LayoutBuilder(
    builder: (_, box) {
      final w = box.maxWidth, h = hue ? 34.0 : 148.0;
      void move(Offset pos) {
        final x = (pos.dx / w).clamp(0.0, 1.0);
        setState(
          () => hsv = hue
              ? hsv.withHue(x * 359.99)
              : hsv
                    .withSaturation(x)
                    .withValue(1 - (pos.dy / h).clamp(0.0, 1.0)),
        );
        widget.select(hsv.toColor());
      }

      return RawGestureDetector(
        gestures: {
          EagerGestureRecognizer:
              GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(
                EagerGestureRecognizer.new,
                (_) {},
              ),
        },
        child: Listener(
          onPointerDown: (d) => move(d.localPosition),
          onPointerMove: (d) => move(d.localPosition),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(
              height: h,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: hue
                            ? [
                                for (int i = 0; i <= 6; i++)
                                  HSVColor.fromAHSV(
                                    1,
                                    60.0 * i,
                                    1,
                                    1,
                                  ).toColor(),
                              ]
                            : [
                                Colors.white,
                                HSVColor.fromAHSV(1, hsv.hue, 1, 1).toColor(),
                              ],
                      ),
                    ),
                  ),
                  if (!hue)
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.transparent, Colors.black],
                        ),
                      ),
                    ),
                  Positioned(
                    left: (w - 24) * (hue ? hsv.hue / 360 : hsv.saturation),
                    top: (h - 24) * (hue ? 0.5 : 1 - hsv.value),
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: hue ? null : widget.color,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 3),
                        boxShadow: const [
                          BoxShadow(color: Colors.black38, blurRadius: 5),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
  @override
  Widget build(BuildContext context) =>
      Column(children: [area(false), const SizedBox(height: 10), area(true)]);
}

class StudioSample extends StatelessWidget {
  const StudioSample(this.p, {super.key, this.mini = false});
  final Personal p;
  final bool mini;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: SizedBox(
        height: 152,
        child: BackdropScene(
          style: p,
          mini: false,
          decoration: surfaceStyle(24),
          child: Center(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(
                  sigmaX: mini ? p.fraction('blur', .4) * 14 : 0,
                  sigmaY: mini ? p.fraction('blur', .4) * 14 : 0,
                ),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  margin: const EdgeInsets.all(14),
                  padding: const EdgeInsets.all(14),
                  decoration: surfaceStyle(
                    22,
                    paper.withValues(
                      alpha: mini ? p.fraction('glass', .92) : .64,
                    ),
                  ),
                  child: Row(
                    children: [
                      Mark(I.mic_fill, color: p.look.primary ?? blue, size: 26),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          !mini
                              ? 'Какой сегодня день?'
                              : [
                                  'Слушаю · спросите о планах',
                                  'Слушаю…',
                                  'Только голос',
                                ][p.index('mini')],
                          style: TextStyle(
                            color: ink,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class WidgetPanel extends StatefulWidget {
  const WidgetPanel(this.p, this.change, {super.key});
  final Personal p;
  final ValueChanged<List<int>> change;
  @override
  State<WidgetPanel> createState() => _WidgetPanel();
}

class _WidgetPanel extends State<WidgetPanel> {
  int slot = 0;
  static const names = [
    'Голос',
    'Планы',
    'Память',
    'Камера',
    'Галерея',
    'Файл',
    'Агент',
  ];
  static const icons = [
    I.mic_fill,
    I.calendar,
    I.memory,
    I.camera,
    I.photo,
    I.file,
    I.bolt,
  ];
  @override
  Widget build(BuildContext context) {
    final list = List<int>.from(widget.p.data['shortcuts'] ?? [0, 1, 2, 3]);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          decoration: surfaceStyle(
            24,
            const Color(0xff101e2e)
                .withValues(alpha: widget.p.fraction('widget', .84)),
          ),
          padding: const EdgeInsets.all(8),
          child: Row(
            children: [
              for (final (i, n) in list.indexed)
                Expanded(
                  child: Press(
                    () => setState(() => slot = i),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        color: i == slot
                            ? widget.p.look.primary ?? cobalt
                            : Colors.transparent,
                      ),
                      child: Column(
                        children: [
                          Mark(icons[n], size: 24, color: Colors.white),
                          const SizedBox(height: 6),
                          FittedBox(
                            child: Text(
                              names[n],
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Кнопка ${slot + 1} · выберите действие',
          style: TextStyle(color: muted),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final (i, t) in names.indexed)
              Press(
                () {
                  final prev = list.indexOf(i);
                  if (prev >= 0) list[prev] = list[slot];
                  list[slot] = i;
                  widget.change(list);
                },
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 11,
                  ),
                  decoration: surfaceStyle(
                    22,
                    list[slot] == i ? cobalt : muted.withValues(alpha: .1),
                  ),
                  child: Text(
                    t,
                    style: TextStyle(
                      color: list[slot] == i ? Colors.white : ink,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
