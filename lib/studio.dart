import 'wallpaper.dart';

import 'package:flutter/gestures.dart';

import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';

import 'orb.dart';
import 'personal.dart';
import 'memory_tree.dart';
import 'live.dart';
import 'suggestions.dart';

import 'panels.dart';
import 'hub.dart';
import 'router.dart' as ai;
part 'atelier.dart';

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
  blurStrength.value = p.fraction('blur', .55);
  transparency.value = p.fraction('transparency', 0);

  accentIndex.value = p.look.tint;
  try {
    await bridge.invokeMethod<int>('appearance', {
      'sound': p.tone('job'),
      'soundOn': audible && p.enabled('job'),
      'gain': p.volume,
    });
  } catch (_) {}
}

Future<bool?> openStudio(
  BuildContext c,
  Personal p, {
  required bool allowSounds,
  required int typing,
  required int font,
}) {
  final reduced = MediaQuery.disableAnimationsOf(c);
  return Navigator.of(c).push<bool>(
    PageRouteBuilder(
      transitionDuration: Duration(milliseconds: reduced ? 0 : 430),
      reverseTransitionDuration: Duration(milliseconds: reduced ? 0 : 290),
      pageBuilder: (_, _, _) =>
          Studio(p, allowSounds: allowSounds, typing: typing, font: font),
      transitionsBuilder: (_, a, _, child) {
        final t = CurvedAnimation(
          parent: a,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInOutCubic,
        );
        return FadeTransition(
          opacity: t,
          child: SlideTransition(
            position: Tween(
              begin: const Offset(0, .14),
              end: Offset.zero,
            ).animate(t),
            child: ScaleTransition(
              scale: Tween(begin: .94, end: 1.0).animate(t),
              alignment: Alignment.bottomCenter,
              child: child,
            ),
          ),
        );
      },
    ),
  );
}

class Studio extends StatefulWidget {
  const Studio(
    this.style, {
    super.key,
    this.allowSounds = true,
    this.typing = 1,
    this.font = 1,
  });
  final Personal style;
  final bool allowSounds;
  final int typing, font;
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
  void loadDraft(Personal? source) {
    if (source == null || !mounted) return;
    setState(() {
      p.applyStudio(source, accent: true);
      generation++;
      channel = 0;
      updateHex();
      current = 0;
    });
  }

  void updateHex() {
    hex.text = color.toARGB32().toRadixString(16).substring(2).toUpperCase();
  }

  @override
  void initState() {
    super.initState();
    scroll.addListener(track);
    updateHex();
  }

  @override
  void dispose() {
    scroll.dispose();
    hex.dispose();
    super.dispose();
  }

  void change(String k, dynamic v) => setState(() {
    if (k == 'wall') {
      p.data.remove('sky');
      p.data.remove('horizon');
    }
    p.data[k] = v;
    current = k.startsWith("tree")
        ? 5
        : const {
            'scene',
            'wall',
            'season',
            'density',
            'holidays',
            'transparency',
            'blur',
            'backdrop',
          }.contains(k)
        ? 1
        : 0;
  });
  void setColor(int n, {bool field = true}) {
    setState(() {
      p.data['ownColors'] = true;
      p.data[channel == 0 ? p.colorKey : 'secondary'] = 0xff000000 | n;

      current = 0;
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
  Widget choice(String k, List<String> items) => StyleChoices(
    items,
    p.index(k, 0, items.length - 1),
    (i) => change(k, i),
    icons: (i, c) => switch (k) {
      'material' => RepaintBoundary(
        child:
            OrbLook(
              material: i,
              primary: p.look.primary,
              tint: p.look.tint,
              secondary: p.look.secondary,
            ).apply(
              CustomPaint(
                size: const Size.square(27),
                painter: Field(
                  const AlwaysStoppedAnimation(.26),
                  look: OrbLook(
                    material: i,
                    primary: p.look.primary ?? accentFills[p.look.tint],
                    secondary: p.look.secondary,
                  ),
                ),
              ),
            ),
      ),
      'season' => Mark(
        const [I.xmark_circle, I.calendar, I.snow, I.flower, I.sun, I.leaf][i],
        color: c,
        size: 22,
      ),
      _ => Mark(const [I.sun, I.waveform, I.photo][i], color: c, size: 22),
    },
  );
  Widget reveal(Widget? child) => AnimatedSize(
    alignment: Alignment.topCenter,
    duration: Duration(
      milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 390,
    ),
    curve: ease,
    child: AnimatedSwitcher(
      duration: Duration(
        milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 260,
      ),
      transitionBuilder: (w, a) => FadeTransition(
        opacity: a,
        child: SizeTransition(
          sizeFactor: a,
          alignment: Alignment.topCenter,
          child: w,
        ),
      ),
      child: child ?? const SizedBox.shrink(),
    ),
  );
  Widget sw(String k, String t) => Row(
    children: [
      Expanded(
        child: Text(t, style: TextStyle(color: ink)),
      ),
      const SizedBox(width: 12),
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
          current = 1;
          p.data['backdrop'] = base64Encode(bytes);
          p.data['scene'] = 2;
          error = null;
        });
      }
    } catch (_) {
      if (mounted) setState(() => error = 'Выберите снимок меньшего размера.');
    }
  }

  final scroll = ScrollController();
  final zones = List.generate(6, (_) => GlobalKey());
  final viewport = GlobalKey();
  int current = 0, generation = 0;
  void track() {
    final view = viewport.currentContext?.findRenderObject() as RenderBox?;
    if (view == null || !view.hasSize) return;
    final y = view.localToGlobal(Offset.zero).dy + view.size.height * .19;
    var next = 0;
    for (final (i, k) in zones.indexed) {
      final box = k.currentContext?.findRenderObject() as RenderBox?;
      if (box != null &&
          box.hasSize &&
          box.localToGlobal(Offset.zero).dy <= y) {
        next = i;
      }
    }
    if (scroll.hasClients && scroll.position.extentAfter <= 2) next = 5;
    if (current != next && mounted) setState(() => current = next);
  }

  Widget area(int index, String title, List<Widget> children) => Container(
    key: zones[index],
    margin: const EdgeInsets.only(bottom: 14),
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
    decoration: surfaceStyle(24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title,
          style: TextStyle(
            color: ink,
            fontSize: 19,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 12),
        ...children,
      ],
    ),
  );
  Widget panel(int i) => PersonalPanel(
    p,
    key: ValueKey((generation, i)),
    part: i,
    typing: widget.typing,
    font: widget.font,
    allowSounds: widget.allowSounds,
    onEdit: () {
      if (mounted) {
        setState(() {
          current = const [0, 4, 3, 2][i];
        });
      }
    },
  );
  Widget preview() {
    if (current == 5) return TreeSample(style: TreeStyle(p), look: p.look);
    if (current == 0) {
      return Center(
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
      );
    }
    Widget sample(Widget child) => Frost(
      cacheWallpaper: true,
      radius: 20,
      amount: p.fraction('transparency', 0),
      blur: p.fraction('blur', .55),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          color: panelColor(tile, p.fraction('transparency', 0)),
          border: Border.all(color: ink.withValues(alpha: .09)),
        ),
        child: child,
      ),
    );
    final content = switch (current) {
      2 => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: p.bubble(),
              child: const Text(
                'Мои планы',
                style: TextStyle(color: Colors.white),
              ),
            ),
          ),
          SizedBox(height: p.gap),
          studioReply(p, widget.font, widget.typing),
        ],
      ),
      3 => IgnorePointer(
        child: FittedBox(
          fit: BoxFit.contain,
          child: SizedBox(
            width: 390,
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final (i, entry) in p.home(0).indexed)
                  SizedBox(
                    width: 189,
                    child: SuggestionCard(
                      key: ValueKey((i, entry)),
                      entry: entry,
                      index: i,
                      onTap: () {},
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      4 => sample(
        Row(
          children: [
            Mark(I.speaker_2, size: 24, color: blue),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                profiles[p.index('profile', 0, 6)],
                style: TextStyle(color: ink, fontWeight: FontWeight.w600),
              ),
            ),
            for (int i = 1; i <= 16; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: 3,
                height: 9 + 18 * math.sin(i * 1.1).abs(),
                margin: const EdgeInsets.only(left: 3),
                decoration: BoxDecoration(
                  color: i <= p.volume * 16
                      ? blue
                      : muted.withValues(alpha: .28),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
          ],
        ),
      ),
      _ => sample(
        Row(
          children: [
            Mark(I.add, color: blue, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Спросите Атласа',
                style: TextStyle(color: ink, fontSize: 15),
              ),
            ),
            Mark(I.mic_fill, color: blue, size: 22),
          ],
        ),
      ),
    };
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Center(
        child: current == 3 ? content : SingleChildScrollView(child: content),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Scaffold(
      backgroundColor: paper,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
              child: Row(
                children: [
                  iconTap(
                    'Закрыть студию',
                    I.close,
                    () => Navigator.pop(context, false),
                    circle: true,
                  ),
                  Expanded(
                    child: Text(
                      'Студия',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: ink,
                      ),
                    ),
                  ),
                  doneCircle(() {
                    widget.style.data
                      ..clear()
                      ..addAll(p.data);
                    Navigator.pop(context, true);
                  }, label: 'Применить студию'),
                ],
              ),
            ),
            if (!keyboard && MediaQuery.sizeOf(context).height > 460)
              SizedBox(
                height: math.min(
                  182.0,
                  MediaQuery.sizeOf(context).height * .21,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 4,
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(25),
                    child: BackdropScene(
                      style: p,
                      mini: false,
                      decoration: chatBackdrop(p, accentFills[p.look.tint]),
                      child: AnimatedSwitcher(
                        duration: Duration(milliseconds: reduce ? 0 : 350),
                        reverseDuration: Duration(
                          milliseconds: reduce ? 0 : 280,
                        ),
                        switchInCurve: ease,
                        transitionBuilder: (w, a) => FadeTransition(
                          opacity: a,
                          child: ScaleTransition(
                            scale: Tween(begin: .94, end: 1.0).animate(a),
                            child: w,
                          ),
                        ),
                        child: KeyedSubtree(
                          key: ValueKey(switch (current) {
                            0 => (
                              0,
                              p.look.material,
                              p.look.shape,
                              p.look.wave,
                            ),
                            _ => current,
                          }),
                          child: preview(),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            Expanded(
              key: viewport,
              child: EdgeFade(
                SingleChildScrollView(
                  controller: scroll,
                  physics: const BouncingScrollPhysics(),
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(16, 24, 16, 32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      routeRow(
                        I.bolt,
                        'Оформление по описанию',
                        () async => loadDraft(
                          await paperSheet<Personal>(
                            context: context,
                            isScrollControlled: true,
                            useSafeArea: true,
                            showDragHandle: true,
                            builder: (_) => DesignChat(p),
                          ),
                        ),
                        inset: true,
                      ),
                      const SizedBox(height: 8),
                      routeRow(
                        I.past,
                        'Сценарии Студии',
                        () async => loadDraft(await presets(context, p)),
                        inset: true,
                      ),
                      const SizedBox(height: 14),
                      area(0, 'Сфера', [
                        choice('material', modes),
                        const SizedBox(height: 16),
                        slider('glow', 'Свечение', .55),
                        slider('speed', 'Скорость потоков', .55),
                        sw('waveMode', 'Превращать в волну при разговоре'),
                        sw('noOrb', 'Скрыть сферу в чате'),
                        panel(0),
                        heading('Цвет сферы'),
                        OptionStrip(
                          '',
                          const ['Как в приложении', 'Свой цвет'],
                          p.ownColors ? 1 : 0,
                          (v) {
                            change('ownColors', v == 1);
                            updateHex();
                          },
                        ),
                        reveal(
                          p.ownColors
                              ? Column(
                                  children: [
                                    OptionStrip(
                                      'Цвет',
                                      ['Основной', 'Перелив'],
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
                                              LengthLimitingTextInputFormatter(
                                                6,
                                              ),
                                            ],
                                            decoration: const InputDecoration(
                                              prefixText: '# ',
                                              labelText: 'HEX',
                                            ),
                                            onChanged: (v) {
                                              if (v.length == 6) {
                                                setColor(
                                                  int.parse(v, radix: 16),
                                                  field: false,
                                                );
                                              }
                                            },
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 14),
                                    Spectrum(
                                      color,
                                      (v) => setColor(v.toARGB32()),
                                    ),
                                  ],
                                )
                              : null,
                        ),
                      ]),
                      area(1, 'Фон', [
                        choice('scene', ['Обычный', 'Динамичный', 'Снимок']),
                        const SizedBox(height: 12),
                        reveal(switch (p.index('scene')) {
                          0 => KeyedSubtree(
                            key: const ValueKey('plain'),
                            child: OptionStrip(
                              'Фон чата',
                              const ['Сияние', 'Чистый', 'Закат'],
                              p.index('wall'),
                              (v) => change('wall', v),
                            ),
                          ),
                          2 => Column(
                            key: const ValueKey('photo'),
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 8,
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
                            ],
                          ),
                          _ => null,
                        }),
                        const SizedBox(height: 14),
                        slider('transparency', 'Прозрачность объектов', 0),
                        slider('blur', 'Размытие фона под объектами', .55),
                        heading('Календарные темы'),
                        choice('season', seasonNames),
                        const SizedBox(height: 8),
                        sw('holidays', 'Оформление в праздники'),
                        reveal(
                          p.index('season', 0, 5) != 0 ||
                                  p.data['holidays'] == true
                              ? slider('density', 'Количество частиц', .45)
                              : null,
                        ),
                      ]),
                      area(2, 'Чат', [panel(3)]),
                      area(3, 'Карточки', [panel(2)]),
                      area(4, 'Звуки', [panel(1)]),
                      area(5, 'Дерево памяти', [
                        heading('Цвет ветвей'),
                        StyleChoices(
                          const [
                            'По темам',
                            'Акцент',
                            'Лёд',
                            'Янтарь',
                            'Роза',
                            'Сталь',
                          ],
                          p.index('treeColor', 0, 5),
                          (i) => change('treeColor', i),
                          horizontal: true,
                        ),
                        heading('Линии'),
                        OptionStrip(
                          '',
                          const ['Дуги', 'Прямые', 'Углы'],
                          p.index('treeShape'),
                          (i) => change('treeShape', i),
                        ),
                        slider('treeGlow', 'Свечение', .5),
                        slider('treeDensity', 'Плотность точек', .55),
                        slider('treeSpeed', 'Скорость импульсов', .45),
                      ]),
                      StudioButton(
                        onPressed: () {
                          setState(() {
                            generation++;
                            p.data.removeWhere(
                              (k, v) =>
                                  studioKeys.contains(k) ||
                                  k.startsWith('tone.') ||
                                  k.startsWith('on.'),
                            );
                            channel = 0;
                            phase = 0;
                            error = null;
                            updateHex();
                          });
                          scroll.animateTo(
                            0,
                            duration: const Duration(milliseconds: 480),
                            curve: ease,
                          );
                        },
                        child: const Text('Сбросить настройки студии'),
                      ),
                    ],
                  ),
                ),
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
    final animate = mode == 1 && !MediaQuery.disableAnimationsOf(context);
    final running = animate && TickerMode.valuesOf(context).enabled;
    if (running != clock.isAnimating) {
      if (running) {
        clock.repeat();
      } else {
        clock.stop();
      }
    }
    final photo = mode == 2 ? p.data['backdrop'] : null;
    if (cached != photo) {
      cached = photo;
      try {
        bytes = cached == null ? null : base64Decode(cached!);
      } on FormatException {
        bytes = null;
      }
    }
    final decoration = widget.decoration;
    final tone = p.data['sky'] is int
        ? Color(p.data['sky'])
        : OrbLook.swatches[p.look.tint];
    final low = p.data['horizon'] is int ? Color(p.data['horizon']) : tone;
    return Stack(
      fit: StackFit.expand,
      children: [
        AnimatedSwitcher(
          duration: Duration(
            milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 410,
          ),
          switchInCurve: ease,
          layoutBuilder: (current, previous) =>
              Stack(fit: StackFit.expand, children: [...previous, ?current]),
          child: AnimatedBuilder(
            key: ValueKey((
              mode,
              p.index('wall'),
              mode == 2 ? cached : null,
              tone,
              low,
            )),
            animation: clock,
            builder: (_, child) {
              final angle = clock.value * math.pi * 2;
              return DecoratedBox(
                decoration: !animate
                    ? decoration
                    : BoxDecoration(
                        gradient: RadialGradient(
                          center: Alignment(
                            math.cos(angle) * .78,
                            math.sin(angle) * .74,
                          ),
                          radius: 1.28,
                          colors: [
                            Color.lerp(paper, tone, dark.value ? .33 : .24)!,
                            paper,
                            Color.lerp(paper, low, .20)!,
                          ],
                        ),
                      ),
                child: child,
              );
            },
            child: mode == 2 && bytes != null
                ? Image.memory(
                    bytes!,
                    fit: BoxFit.cover,
                    color: paper.withValues(alpha: .62),
                    colorBlendMode: BlendMode.srcOver,
                  )
                : null,
          ),
        ),
        Festive(
          p,
          wallpaper: mode == 1 || widget.mini
              ? null
              : mode == 2 && bytes != null
              ? decoration.copyWith(
                  image: DecorationImage(
                    image: MemoryImage(bytes!),
                    fit: BoxFit.cover,
                    colorFilter: ColorFilter.mode(
                      paper.withValues(alpha: .62),
                      BlendMode.srcOver,
                    ),
                  ),
                )
              : decoration,
          content: widget.child,
        ),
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
const studioKeys = {
  'treeGlow',
  'treeDensity',
  'treeSpeed',
  'treeShape',
  'treeColor',
  'color',
  'rgb',
  'secondary',
  'sky',
  'horizon',

  'material',
  'glow',
  'speed',
  'waveMode',
  'noOrb',
  'scene',
  'backdrop',
  'season',
  'density',
  'holidays',
  'transparency',
  'blur',
  'ownColors',
  'profile',
  'gain',
  'wave',
  'size',
  'energy',
  'fixed',
  'cards',
  'finish',
  'bubble',
  'spacing',
  'pace',
  'wall',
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
    if (h != null) {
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
  const Festive(this.p, {super.key, this.wallpaper, this.content});
  final BoxDecoration? wallpaper;
  final Widget? content;
  final Personal p;
  @override
  State<Festive> createState() => _Festive();
}

class _Festive extends State<Festive> with SingleTickerProviderStateMixin {
  late final clock = AnimationController(
    vsync: this,
    duration: const Duration(days: 365),
  );
  final layers = <_FallLayer>[];
  bool initialized = false;
  int? active;
  bool? reduced;
  double get now => clock.value * 86400 * 365;
  @override
  void initState() {
    super.initState();
    clock.addListener(retire);
  }

  void retire() {
    if (layers.isEmpty ||
        layers.first.end == null ||
        now - layers.first.end! < 1.5) {
      return;
    }
    setState(
      () => layers.removeWhere((l) => l.end != null && now - l.end! >= 1.5),
    );
    if (layers.isEmpty) clock.stop();
  }

  @override
  void dispose() {
    clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final kind = themeFor(widget.p, DateTime.now());
    final still = MediaQuery.disableAnimationsOf(context);
    final count = (widget.p.fraction('density', .45) * 72).round();
    if (count == 0) {
      layers.clear();
      active = null;
      initialized = false;
    } else if (!initialized || active != kind || still != reduced) {
      if (still) {
        layers.clear();
      }
      for (final l in layers) {
        l.end ??= now;
      }
      if (kind != null) {
        layers.add(_FallLayer(kind, count, initialized && !still ? now : null));
      }
      initialized = true;
      active = kind;
      reduced = still;
    }
    if (active != null) layers.last.count = count;
    final running =
        layers.isNotEmpty && !still && TickerMode.valuesOf(context).enabled;
    if (running != clock.isAnimating) {
      if (running) {
        clock.repeat();
      } else {
        clock.stop();
      }
    }
    final particles = IgnorePointer(
      child: RepaintBoundary(
        child: Stack(
          fit: StackFit.expand,
          children: [
            for (final layer in layers)
              CustomPaint(
                key: ObjectKey(layer),
                painter: _Falling(clock, layer),
              ),
          ],
        ),
      ),
    );
    if (widget.content == null) return particles;
    return Stack(
      fit: StackFit.expand,
      children: [
        particles,
        WallpaperScope(
          decoration: layers.isEmpty ? widget.wallpaper : null,
          child: SizedBox.expand(child: widget.content!),
        ),
      ],
    );
  }
}

class _FallLayer {
  _FallLayer(this.kind, this.count, this.start);
  final int kind;
  int count;
  final double? start;
  double? end;
}

class _Falling extends CustomPainter {
  _Falling(this.clock, _FallLayer layer)
    : kind = layer.kind,
      count = layer.count,
      start = layer.start,
      end = layer.end,
      background = paper,
      super(repaint: clock);
  final Animation<double> clock;
  final Color background;
  final double? start, end;
  final int kind, count;
  @override
  bool shouldRepaint(_Falling old) =>
      kind != old.kind ||
      count != old.count ||
      start != old.start ||
      end != old.end ||
      background != old.background ||
      clock != old.clock;
  @override
  void paint(Canvas c, Size s) {
    final time = clock.value * 86400 * 365;
    final color = _colors[kind];
    final t = end ?? time;
    final age = start == null ? 2.0 : t - start!;
    final exit = end == null ? 0.0 : (time - end!) / 1.5;
    final amount = age.clamp(0.0, 1.0) * (1 - exit);
    final paint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          color.withValues(alpha: .17 * amount),
          color.withValues(alpha: 0),
          color.withValues(alpha: .08 * amount),
        ],
      ).createShader(Offset.zero & s);
    c.drawRect(Offset.zero & s, paint);
    paint.shader = null;
    final angle = time * math.pi / 9;
    final bounds = c.getLocalClipBounds().intersect(Offset.zero & s);
    final particles = _particlesFor(kind);
    for (int i = 0; i < count; i++) {
      final particle = particles[i];
      final depth = particle.depth,
          seed = particle.seed,
          initial = particle.initial,
          speed = particle.speed;
      final position = start == null
          ? (initial + t * speed) % 1
          : age < 1.6
          ? initial - (1 - age / 1.6)
          : (initial + (age - 1.6) * speed) % 1;
      final y = (position + exit * (.22 + .78 * exit)) * (s.height + 34) - 17;
      final r = particle.radius;
      final extent = 2.5 * r;
      if (y + extent < bounds.top || y - extent > bounds.bottom) continue;
      final a = angle + seed;
      final x =
          particle.origin * s.width + math.sin(a) * 18 + math.cos(a * 2) * 4;
      if (x + extent < bounds.left || x - extent > bounds.right) continue;
      final tint = particle.tint;
      c.save();
      c.translate(x, y);
      c.rotate(seed + math.sin(a) * .95);
      final alpha = (.2 + depth * .57) * (.8 + .19 * math.cos(3 * a));
      paint
        ..style = PaintingStyle.fill
        ..shader = null
        ..color = tint.withValues(alpha: alpha);
      if (kind == 0 || kind == 4 || kind == 2) {
        paint
          ..shader = particle.halo
          ..color = Colors.white.withValues(alpha: alpha);
        c.drawCircle(Offset.zero, 2.4 * r, paint);
        paint
          ..shader = null
          ..color = tint.withValues(alpha: alpha);
        if (i % 3 == 0) {
          paint
            ..style = PaintingStyle.stroke
            ..strokeWidth = .85
            ..strokeCap = StrokeCap.round;
          c.drawPath(particle.snow, paint);
        } else if (i.isEven) {
          c.drawPath(particle.star, paint);
        } else {
          c.drawCircle(Offset.zero, r * .32, paint);
        }
      } else if (kind == 5) {
        c.drawPath(particle.heart, paint);
      } else if (kind == 1 || kind == 6) {
        final petal = particle.petal;
        for (int j = 0; j < 5; j++) {
          c.rotate(math.pi * .4);
          c.drawPath(petal, paint);
        }
        c.drawCircle(
          Offset.zero,
          r * .19,
          paint..color = Color(0xffffce64).withValues(alpha: alpha),
        );
      } else if (kind == 3) {
        c.scale(.75 + .25 * math.sin(a * 2), 1);
        paint
          ..shader = particle.leafShader
          ..color = Colors.white.withValues(alpha: alpha);
        c.drawPath(particle.leaf, paint);
        paint
          ..shader = null
          ..strokeWidth = .8
          ..color = tint.withValues(alpha: alpha);
        c.drawLine(Offset(0, -r), Offset(0, r * 1.5), paint);
      } else {
        for (final oval in particle.ovals) {
          c.drawOval(oval, paint);
        }
        paint.color = background;
        c.drawCircle(Offset(-r * .32, 0), r * .13, paint);
        c.drawCircle(Offset(r * .32, 0), r * .13, paint);
      }
      c.restore();
    }
  }
}

final _colors = <int>[
  0xff72c4ff,
  0xffff80a4,
  0xffffb628,
  0xffee792e,
  0xff64baff,
  0xffef4770,
  0xffff79a8,
  0xffef7720,
].map(Color.new).toList();
final _byKind = <int, List<_Particle>>{};
List<_Particle> _particlesFor(int kind) => _byKind.putIfAbsent(kind, () {
  final random = math.Random(268);
  return List.generate(72, (i) => _Particle(random, i, kind), growable: false);
});

class _Particle {
  _Particle(math.Random random, int i, int kind)
    : depth = random.nextDouble(),
      seed = random.nextDouble() * 2 * math.pi,
      origin = random.nextDouble(),
      initial = random.nextDouble(),
      speed = (1 + i % 2) / 18 {
    final light = Color.lerp(
      _colors[kind],
      Colors.white,
      random.nextDouble() * .65,
    )!;
    tint = kind == 3
        ? const [Color(0xffed7037), Color(0xffffb53d), Color(0xffd95337)][i % 3]
        : kind == 4 && i.isEven
        ? const Color(0xffffd675)
        : light;
  }
  final double depth, seed, origin, initial, speed;
  late final Color tint;
  late final double radius = 2.2 + depth * 5.7;
  late final halo = ui.Gradient.radial(Offset.zero, 2.4 * radius, [
    tint.withValues(alpha: .5),
    tint.withValues(alpha: 0),
  ]);
  late final leafShader = ui.Gradient.linear(
    Offset(-radius, 0),
    Offset(radius, 0),
    [tint, const Color(0xffffcf63)],
  );
  late final snow = makeSnow();
  Path makeSnow() {
    final path = Path();
    for (int k = 0; k < 6; k++) {
      final angle = k * math.pi / 3;
      final x = math.cos(angle) * radius, y = math.sin(angle) * radius;
      path
        ..moveTo(0, 0)
        ..lineTo(x, y);
      for (final d in [-.22, .22]) {
        path
          ..moveTo(x * .56, y * .56)
          ..lineTo(x * .76 - y * d, y * .76 + x * d);
      }
    }
    return path;
  }

  late final star = makeStar();
  Path makeStar() {
    final r = radius;
    final star = Path()..moveTo(0, -r);
    for (int j = 0; j < 4; j++) {
      final b = j * math.pi / 2;
      star.quadraticBezierTo(
        r * .12 * (math.cos(b) + math.sin(b)),
        r * .12 * (math.sin(b) - math.cos(b)),
        r * math.cos(b),
        r * math.sin(b),
      );
    }
    return star;
  }

  late final heart = Path()
    ..moveTo(0, radius)
    ..cubicTo(-2 * radius, 0, -radius, -radius * 1.6, 0, -radius * .55)
    ..cubicTo(radius, -radius * 1.6, radius * 2, 0, 0, radius);
  late final petal = Path()
    ..moveTo(0, 0)
    ..cubicTo(
      -radius * .95,
      -radius * .82,
      -radius * .15,
      -radius * 1.22,
      0,
      -radius * .82,
    )
    ..cubicTo(.18 * radius, -radius * 1.22, .92 * radius, -radius * .82, 0, 0);
  late final leaf = Path()
    ..moveTo(0, -radius * 1.4)
    ..quadraticBezierTo(1.45 * radius, 0, 0, radius)
    ..quadraticBezierTo(-1.22 * radius, 0, 0, -radius * 1.4);
  late final ovals = [
    for (int j = -1; j <= 1; j++)
      Rect.fromCenter(
        center: Offset(j * radius * .42, 0),
        width: radius,
        height: radius * 1.52,
      ),
  ];
}

class Spectrum extends StatefulWidget {
  const Spectrum(this.color, this.select, {super.key});
  final Color color;
  final ValueChanged<Color> select;
  @override
  State<Spectrum> createState() => _Spectrum();
}

class _Spectrum extends State<Spectrum> {
  bool tracking = false;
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
          onPointerDown: (d) {
            tracking = true;
            move(d.localPosition);
          },
          onPointerMove: (d) => move(d.localPosition),
          onPointerUp: (_) => tracking = false,
          onPointerCancel: (_) => tracking = false,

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
                  AnimatedPositioned(
                    duration: Duration(
                      milliseconds:
                          tracking || MediaQuery.disableAnimationsOf(context)
                          ? 0
                          : 330,
                    ),
                    curve: ease,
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

BoxDecoration chatBackdrop(Personal p, Color accent) => BoxDecoration(
  gradient: LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: p.data['sky'] is int || p.data['horizon'] is int
        ? [
            paper,
            Color.lerp(
              paper,
              p.data['sky'] is int ? Color(p.data['sky']) : accent,
              dark.value ? .27 : .19,
            )!,
            Color.lerp(
              paper,
              p.data['horizon'] is int ? Color(p.data['horizon']) : accent,
              dark.value ? .19 : .14,
            )!,
            paper,
          ]
        : p.index('wall') == 1
        ? [paper, paper, paper, paper]
        : p.index('wall') == 2
        ? [
            paper,
            Color.lerp(paper, const Color(0xffe68267), .19)!,
            Color.lerp(paper, const Color(0xffefb264), .14)!,
            paper,
          ]
        : dark.value
        ? [
            const Color(0xff0c151f),
            Color.lerp(paper, accent, .19)!,
            paper,
            const Color(0xff101c2a),
          ]
        : [
            const Color(0xfffbfdff),
            Color.lerp(Colors.white, accent, .11)!,
            paper,
            const Color(0xffeef3fa),
          ],
    stops: const [0, .32, .71, 1],
  ),
);
Widget studioReply(Personal p, int font, int typing) {
  const example = 'Встреча в 15:00';
  final style = TextStyle(color: ink, fontSize: [15.0, 17.0, 20.0][font]);
  final words = typing == 2;
  return typing == 0
      ? Text(example, style: style)
      : WordAnswer(
          example,
          style,
          key: ValueKey(p.index('pace', 1)),
          byWord: words,
          interval: p.interval(words),
          budget: p.budget(words),
          onStep: () {},
        );
}

extension StudioSettings on Personal {
  void applyStudio(Personal source, {bool accent = false}) {
    bool managed(String k) =>
        (k == 'color' ? accent : studioKeys.contains(k)) || k.startsWith('on.');
    data.removeWhere((k, v) => managed(k));
    data.addEntries(source.data.entries.where((e) => managed(e.key)));
  }
}
