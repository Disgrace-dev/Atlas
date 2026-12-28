import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'suggestions.dart';
import 'memory.dart';

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoActivityIndicator;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart' hide Router;

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'router.dart';
import 'orb.dart';

const vault = FlutterSecureStorage();
const phone = MethodChannel('jarvis/actions');
void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final prefs = await SharedPreferences.getInstance();
  final mode = prefs.getString('appearance') ?? 'system';
  dark.value = mode == 'system'
      ? WidgetsBinding.instance.platformDispatcher.platformBrightness ==
            Brightness.dark
      : mode == 'dark';
  final assist = await phone.invokeMethod<bool>('overlay') ?? false;
  String saved = '[]';
  String key = '';
  try {
    key = await vault.read(key: 'openrouter') ?? '';
    saved = await vault.read(key: 'chat') ?? '[]';
  } catch (_) {}
  Memory? memory;
  try {
    final stored = await vault.read(key: 'memory.v1');
    memory = stored == null ? const Memory() : Memory.decode(stored);
  } catch (_) {}
  runApp(
    Jarvis(
      memory: memory,
      assist: assist,
      saved: saved,
      keyValue: key,
      prefs: prefs,
    ),
  );
}

class Jarvis extends StatelessWidget {
  final String keyValue;
  final SharedPreferences prefs;
  final bool assist;
  final String saved;
  final Memory? memory;
  const Jarvis({
    this.memory = const Memory(),
    this.assist = false,
    this.saved = "[]",
    super.key,
    required this.keyValue,
    required this.prefs,
  });
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: dark,
    builder: (_, night, child) => MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Jarvis',
      locale: Locale('ru'),
      supportedLocales: const [Locale('ru')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: ThemeData(
        useMaterial3: true,
        brightness: night ? Brightness.dark : Brightness.light,
        fontFamily: 'SFPro',
        platform: TargetPlatform.iOS,
        scaffoldBackgroundColor: paper,
        colorScheme:
            ColorScheme.fromSeed(
              seedColor: blue,
              brightness: night ? Brightness.dark : Brightness.light,
            ).copyWith(
              primary: blue,
              surface: paper,
              onSurface: ink,
              outlineVariant: ink.withValues(alpha: .12),
            ),
        inputDecorationTheme: InputDecorationTheme(
          border: OutlineInputBorder(
            borderRadius: BorderRadius.all(Radius.circular(16)),
          ),
        ),
      ),
      builder: (context, navigator) => Stack(
        fit: StackFit.expand,
        children: [
          if (MediaQuery.viewInsetsOf(context).bottom > 0)
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              height: MediaQuery.viewInsetsOf(context).bottom,
              child: ColoredBox(key: Key('keyboard-base'), color: paper),
            ),
          navigator!,
        ],
      ),
      home: Home(keyValue, prefs, saved, assist, memory),
    ),
  );
}

class Home extends StatefulWidget {
  final String initial;
  final SharedPreferences prefs;
  final bool assist;
  final String saved;
  final Memory? memory;
  const Home(
    this.initial,
    this.prefs,
    this.saved,
    this.assist,
    this.memory, {
    super.key,
  });
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController sheet = AnimationController(
    vsync: this,
    value: widget.assist ? 0 : 1,
  );
  late final AnimationController menu = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
    reverseDuration: const Duration(milliseconds: 340),
  );
  static const resting = .66;
  bool menuOpen = false, attaching = false, picking = false, clearing = false;
  static const names = ['Джарвис', 'Атлас', 'Нова', 'Орион', 'Вега', 'Эхо'];
  late String assistant =
      widget.prefs.getString('assistantName') ?? names.first;
  Map<String, String>? file;
  final copies = <Json, Timer>{};
  Future<void> copyAnswer(Json row) async {
    try {
      await Clipboard.setData(ClipboardData(text: row['text']));
    } catch (_) {
      return;
    }
    if (!mounted || !rows.contains(row)) return;
    copies.remove(row)?.cancel();
    setState(
      () => copies[row] = Timer(const Duration(milliseconds: 1700), () {
        if (mounted) setState(() => copies.remove(row));
      }),
    );
  }

  void forgetCopies() {
    for (final t in copies.values) {
      t.cancel();
    }
    copies.clear();
  }

  bool get reduced => MediaQuery.disableAnimationsOf(context);
  void changeMenu(bool show) {
    setState(() {
      menuOpen = show;
      if (show) attaching = false;
    });
    if (reduced) {
      menu.value = show ? 1 : 0;
    } else if (show) {
      menu.forward();
    } else {
      menu.reverse();
    }
  }

  Future<void> mute() async {
    setState(() => speak = !speak);
    if (!speak) await stop();
    await widget.prefs.setBool('muted', !speak);
  }

  void present(bool assist) {
    if (menuOpen) changeMenu(false);
    setState(() => overlay = assist);
    if (assist) sheet.value = 0;
    settle(assist ? resting : 1);
  }

  Future<void> settle(double target) async {
    final shrinking = target == 0;
    if (shrinking) FocusScope.of(context).unfocus();
    try {
      await sheet
          .animateTo(
            target,
            curve: shrinking ? Curves.easeInCubic : bounce,
            duration: Duration(
              milliseconds: reduced
                  ? 0
                  : shrinking
                  ? 210
                  : 510,
            ),
          )
          .orCancel;
    } on TickerCanceled {
      return;
    }
    if (!mounted) return;
    if (shrinking) {
      await saving;
      if (mounted && sheet.value == 0) await phone.invokeMethod('dismiss');
    } else if (target == 1) {
      setState(() => overlay = false);
    }
    bottom();
  }

  Widget handle(double height) {
    return Semantics(
      label: 'Панель ассистента',
      onIncrease: () => settle(1),
      onDecrease: () => settle(0),
      child: GestureDetector(
        key: const Key('handle'),
        behavior: HitTestBehavior.opaque,
        onVerticalDragStart: (_) {
          sheet.stop();
          if (menuOpen) changeMenu(false);
        },
        onVerticalDragUpdate: (d) => sheet.value -= d.delta.dy / height,
        onVerticalDragCancel: () => settle(resting),
        onVerticalDragEnd: (d) {
          final dy = d.velocity.pixelsPerSecond.dy;
          final projected = sheet.value - dy * .16 / height;
          final dest = projected > resting + .085
              ? 1.0
              : projected < resting - .1
              ? 0.0
              : resting;
          if (dest != resting) HapticFeedback.selectionClick();
          settle(dest);
        },
        child: SizedBox(
          height: 36,
          width: double.infinity,
          child: Center(
            child: Container(
              width: 50,
              height: 5,
              decoration: BoxDecoration(
                color: muted.withValues(alpha: .68),
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget menuButton() => Press(
    () => changeMenu(!menuOpen),
    SurfaceClip(
      radius: 23,
      child: Container(
        width: 46,
        height: 46,
        decoration: surfaceStyle(),
        child: AnimatedBuilder(
          animation: menu,
          builder: (_, child) {
            final f = Curves.easeInOut.transform(menu.value);
            return Center(
              child: Transform.scale(
                scale: 1 + .095 * sin(f * pi),
                child: Mark(
                  I.close,
                  from: I.menu,
                  progress: f,
                  size: 24,
                  color: ink,
                ),
              ),
            );
          },
        ),
      ),
    ),
    tip: 'Меню чата',
  );
  Widget dropdown() {
    Widget entry(String icon, String name, VoidCallback? action, Color tint) =>
        Press(
          action,
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: [
                AnimatedBuilder(
                  animation: menu,
                  child: MotionIcon(icon, size: 20, color: tint),
                  builder: (_, child) {
                    final delay = icon == I.memory
                        ? 0.0
                        : icon == I.trash
                        ? .38
                        : .19;
                    final t = ((menu.value - delay) / (1 - delay)).clamp(
                      0.0,
                      1.0,
                    );
                    return Stack(
                      alignment: Alignment.center,
                      children: [
                        Opacity(opacity: t == 1 ? 1 : 0, child: child),
                        if (t < 1)
                          Transform.scale(
                            scale: .72 + .28 * bounce.transform(t),
                            child: Mark(
                              icon,
                              from: I.menu,
                              progress: Curves.easeInOut.transform(t),
                              size: 20,
                              color: tint,
                            ),
                          ),
                      ],
                    );
                  },
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: Duration(milliseconds: reduced ? 0 : 260),
                    layoutBuilder: (w, old) => Stack(
                      alignment: Alignment.centerLeft,
                      children: [...old, ?w],
                    ),
                    child: Text(
                      name,
                      key: ValueKey(name),
                      style: TextStyle(
                        color: tint,
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
    final motion = menu.drive(CurveTween(curve: Curves.easeInOut));
    return Positioned(
      left: 18,
      top: 61,
      child: IgnorePointer(
        ignoring: !menuOpen,
        child: FadeTransition(
          opacity: motion,
          child: ScaleTransition(
            alignment: Alignment.topLeft,
            scale: Tween(begin: .75, end: 1.0).animate(motion),
            child: SizeTransition(
              sizeFactor: motion,
              alignment: Alignment.topCenter,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(23),
                child: SurfaceClip(
                  radius: 23,
                  child: Container(
                    width: min(248.0, MediaQuery.sizeOf(context).width - 36),
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    decoration: surfaceStyle(23, paper.withValues(alpha: .86)),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        entry(I.memory, 'Память', () => openPanel(true), ink),
                        Divider(
                          height: 1,
                          indent: 14,
                          endIndent: 14,
                          color: ink.withValues(alpha: .12),
                        ),
                        entry(
                          speak ? I.speaker_2 : I.speaker_slash,
                          speak ? 'Отключить звук' : 'Включить звук',
                          mute,
                          speak ? ink : Colors.redAccent,
                        ),
                        Divider(
                          height: 1,
                          indent: 14,
                          endIndent: 14,
                          color: ink.withValues(alpha: .12),
                        ),
                        entry(
                          I.trash,
                          'Очистить чат',
                          busy
                              ? null
                              : () {
                                  changeMenu(false);
                                  clear();
                                },
                          dark.value
                              ? const Color(0xffff9a92)
                              : const Color(0xffb52b22),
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

  @override
  void didChangePlatformBrightness() {
    if (widget.prefs.getString('appearance') == null ||
        widget.prefs.getString('appearance') == 'system') {
      dark.value =
          WidgetsBinding.instance.platformDispatcher.platformBrightness ==
          Brightness.dark;
    }
  }

  late String keyValue = widget.initial,
      voice = widget.prefs.getString('voice') ?? '';
  late bool speak = !(widget.prefs.getBool('muted') ?? false);
  final input = TextEditingController();
  final scroll = ScrollController();
  final rows = <Json>[], history = <Json>[];
  Uint8List? photo;
  bool busy = false;
  Router? vision;
  AudioPlayer? player;
  int audioId = 0;
  int? playing;
  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    forgetCopies();
    vision?.cancel();
    sheet.dispose();
    menu.dispose();
    noticeTimer?.cancel();
    phone.setMethodCallHandler(null);
    audioId++;
    player?.dispose();
    input.dispose();
    scroll.dispose();
    super.dispose();
  }

  String? notice;
  bool retry = false;
  Timer? noticeTimer;
  void notify(String text, {bool voice = false}) {
    if (!mounted) return;
    noticeTimer?.cancel();
    setState(() {
      notice = text;
      retry = voice;
    });
    noticeTimer = Timer(Duration(seconds: voice ? 7 : 4), () {
      if (mounted) setState(() => notice = null);
    });
  }

  Widget voiceBar() {
    final failed = notice != null && retry;
    final visible = listening || notice != null;
    return AnimatedSize(
      duration: Duration(milliseconds: reduced ? 0 : 340),
      reverseDuration: Duration(milliseconds: reduced ? 0 : 220),
      curve: ease,
      alignment: Alignment.bottomCenter,
      child: AnimatedSwitcher(
        duration: Duration(milliseconds: reduced ? 0 : 420),
        reverseDuration: Duration(milliseconds: reduced ? 0 : 190),
        layoutBuilder: (current, old) => Stack(
          alignment: Alignment.bottomCenter,
          children: [
            for (final w in old)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: IgnorePointer(child: w),
              ),
            ?current,
          ],
        ),
        transitionBuilder: (w, a) => FadeTransition(
          opacity: a.drive(CurveTween(curve: ease)),
          child: SlideTransition(
            position: Tween(
              begin: Offset(0, .55),
              end: Offset.zero,
            ).animate(a.drive(CurveTween(curve: bounce))),
            child: w,
          ),
        ),
        child: !visible
            ? SizedBox.shrink()
            : Padding(
                key: ValueKey(listening ? 'speech' : notice),
                padding: EdgeInsets.fromLTRB(16, 6, 16, 0),
                child: SolidPanel(
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                    child: Row(
                      children: [
                        if (listening)
                          iconTap(
                            'Отменить запись',
                            I.xmark_circle,
                            cancelSpeech,
                          )
                        else
                          Padding(
                            padding: EdgeInsets.symmetric(horizontal: 10),
                            child: Mark(
                              failed ? I.mic_off : I.exclamationmark_circle,
                              color: blue,
                              size: 21,
                            ),
                          ),
                        Expanded(
                          child: Semantics(
                            liveRegion: true,
                            child: AnimatedSwitcher(
                              duration: Duration(milliseconds: 180),
                              child: Text(
                                listening
                                    ? voiceState
                                    : failed &&
                                          notice!.startsWith('Не расслышал')
                                    ? 'Не удалось разобрать речь'
                                    : notice ?? '',
                                key: ValueKey(listening ? voiceState : notice),
                                style: TextStyle(
                                  fontWeight: FontWeight.w500,
                                  color: ink,
                                  fontSize: 14.5,
                                ),
                              ),
                            ),
                          ),
                        ),
                        if (listening) ...[
                          for (int i = 0; i < 7; i++)
                            AnimatedContainer(
                              curve: ease,
                              duration: Duration(milliseconds: 140),
                              margin: EdgeInsets.symmetric(horizontal: 1.6),
                              width: 3.5,
                              height:
                                  6 + 26 * amplitude * (1 - (i - 3).abs() / 5),
                              decoration: BoxDecoration(
                                color: blue,
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                          iconTap(
                            'Завершить запись',
                            I.stop_circle,
                            () => phone.invokeMethod('stop'),
                            color: blue,
                          ),
                        ] else if (failed)
                          Press(
                            dictate,
                            Container(
                              padding: EdgeInsets.symmetric(horizontal: 12),
                              alignment: Alignment.center,
                              decoration: surfaceStyle(),
                              child: Text(
                                'Повторить',
                                style: TextStyle(
                                  fontSize: 14,
                                  color: blue,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          )
                        else
                          iconTap(
                            'Скрыть',
                            I.xmark_circle,
                            () => setState(() => notice = null),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
      ),
    );
  }

  late double volume = widget.prefs.getDouble('volume') ?? .85;
  late Memory? memory = widget.memory;
  bool editing = false;
  Future<void>? pendingMemory;
  Future<void> saveMemory(Memory next) async {
    try {
      await (pendingMemory = writeMemory(next));
    } finally {
      pendingMemory = null;
    }
  }

  Future<void> writeMemory(Memory next) async {
    await vault.write(key: 'memory.v1', value: next.encode());
    memory = next;
  }

  Future<void> settings() => openPanel(false);
  Future<void> openPanel(bool factsOnly) async {
    if (editing || clearing) return;
    if (menuOpen) changeMenu(false);
    editing = true;
    try {
      try {
        await pendingMemory;
      } catch (_) {}
      if (mounted) await editPreferences(factsOnly);
    } finally {
      editing = false;
    }
  }

  Future<void> editPreferences(bool factsOnly) async {
    final original = memory;
    var continuity = original?.continuity ?? true;
    final past = List<String>.of(original?.conversations ?? const []);
    final expanded = <String>{};
    var enabled = original?.enabled ?? false, learn = original?.learn ?? false;
    final entries = <Key, String>{
      for (final fact in original?.facts ?? <String>[]) UniqueKey(): fact,
    };
    var selectedName = assistant, choosingName = false;
    var secret = keyValue, v = voice, hidden = true, level = volume;
    var mode = widget.prefs.getString('appearance') ?? 'system',
        auto = autoSend,
        instructions = prompt;
    final levels = Map.of(access);
    bool scrolled = false;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: !overlay,
      backgroundColor: Colors.transparent,
      barrierColor: overlay ? Colors.transparent : Colors.black45,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      ),
      sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
          ? AnimationStyle.noAnimation
          : AnimationStyle(
              duration: Duration(milliseconds: 380),
              reverseDuration: Duration(milliseconds: 230),
            ),
      builder: (ctx) => StatefulBuilder(
        builder: (c, update) {
          Widget group(List<Widget> children) => Container(
            decoration: BoxDecoration(
              color: dark.value ? Color(0xff202f43) : Colors.white,
              borderRadius: BorderRadius.circular(20),
            ),
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: AnimatedSize(
              duration: Duration(milliseconds: reduced ? 0 : 450),
              reverseDuration: Duration(milliseconds: reduced ? 0 : 320),
              alignment: Alignment.topCenter,
              curve: bounce,
              child: Column(children: children),
            ),
          );
          Widget toggle(
            String title,
            String caption,
            bool value,
            ValueChanged<bool> change,
          ) => MergeSemantics(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => change(!value),
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: factsOnly ? 6 : 14),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: TextStyle(
                              fontWeight: FontWeight.w500,
                              fontSize: 16,
                            ),
                          ),
                          if (!factsOnly)
                            Text(
                              caption,
                              style: TextStyle(fontSize: 13, color: muted),
                            ),
                        ],
                      ),
                    ),
                    Liquid(value ? 1 : 0, (x) => change(x > .5), toggle: true),
                  ],
                ),
              ),
            ),
          );
          void adjust(double x) {
            update(() => level = x.clamp(0, 1));
            player?.setVolume(level);
          }

          final inset = MediaQuery.viewInsetsOf(c).bottom;
          return Padding(
            padding: EdgeInsets.only(bottom: inset),
            child: SizedBox(
              key: Key('settings-panel'),
              height: overlay
                  ? max(0.0, MediaQuery.sizeOf(c).height - inset) * resting
                  : (MediaQuery.sizeOf(c).height - inset) * .79,
              child: Material(
                color: paper,
                clipBehavior: Clip.antiAlias,
                borderRadius: BorderRadius.vertical(
                  top: Radius.circular(overlay ? 36 : 30),
                ),
                child: SafeArea(
                  top: false,
                  child: NotificationListener<ScrollNotification>(
                    onNotification: (n) {
                      if (n.depth == 0 && n.metrics.axis == Axis.vertical) {
                        final value = n.metrics.pixels > 8;
                        if (scrolled != value) {
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (c.mounted && scrolled != value) {
                              update(() => scrolled = value);
                            }
                          });
                        }
                      }
                      return false;
                    },
                    child: Stack(
                      children: [
                        Positioned.fill(
                          top: 76,
                          bottom: 64,
                          child: EdgeFade(
                            SingleChildScrollView(
                              key: Key('settings-scroll'),
                              physics: BouncingScrollPhysics(),
                              keyboardDismissBehavior:
                                  ScrollViewKeyboardDismissBehavior.onDrag,
                              padding: EdgeInsets.fromLTRB(15, 24, 15, 26),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (factsOnly) ...[
                                    if (memory != null) ...[
                                      group([
                                        toggle(
                                          'Использовать память',
                                          'Учитывать факты в ответах',
                                          enabled,
                                          (x) => update(() => enabled = x),
                                        ),
                                        if (enabled) ...[
                                          Divider(height: 1),
                                          toggle(
                                            'Память диалогов',
                                            'Продолжать прошлые разговоры',
                                            continuity,
                                            (v) => update(() => continuity = v),
                                          ),
                                          Divider(height: 1),
                                          toggle(
                                            'Автозапоминание',
                                            'Замечать важные факты в чате',
                                            learn,
                                            (x) => update(() => learn = x),
                                          ),
                                          if (learn) ...[
                                            Divider(height: 1),
                                            toggle(
                                              'Спрашивать перед записью',
                                              'Подтверждать каждый новый факт',
                                              levels['remember']!,
                                              (x) => update(
                                                () => levels['remember'] = x,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ]),
                                      if (past.isNotEmpty) ...[
                                        SizedBox(height: 16),
                                        group([
                                          Padding(
                                            padding: EdgeInsets.only(
                                              top: 14,
                                              bottom: 6,
                                            ),
                                            child: Row(
                                              children: [
                                                Mark(
                                                  I.past,
                                                  color: blue,
                                                  size: 20,
                                                ),
                                                SizedBox(width: 8),
                                                Text(
                                                  'Разговоры',
                                                  style: TextStyle(
                                                    fontSize: 17,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                                Spacer(),
                                                Text(
                                                  '${past.length} / ${Memory.capacity}',
                                                  style: TextStyle(
                                                    color: muted,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          for (final item in past)
                                            Row(
                                              key: ValueKey(item),
                                              children: [
                                                Expanded(
                                                  child: Press(
                                                    () => update(() {
                                                      if (!expanded.add(item)) {
                                                        expanded.remove(item);
                                                      }
                                                    }),
                                                    Align(
                                                      alignment:
                                                          Alignment.centerLeft,
                                                      child: Text(
                                                        item,
                                                        maxLines:
                                                            expanded.contains(
                                                              item,
                                                            )
                                                            ? null
                                                            : 2,
                                                        overflow:
                                                            expanded.contains(
                                                              item,
                                                            )
                                                            ? TextOverflow
                                                                  .visible
                                                            : TextOverflow
                                                                  .ellipsis,
                                                        style: TextStyle(
                                                          fontSize: 14,
                                                          height: 1.35,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                                iconTap(
                                                  'Удалить разговор',
                                                  I.trash,
                                                  () => update(
                                                    () => past.remove(item),
                                                  ),
                                                  color: Colors.redAccent,
                                                ),
                                              ],
                                            ),
                                        ]),
                                      ],
                                      SizedBox(height: 16),
                                      group([
                                        Padding(
                                          padding: EdgeInsets.symmetric(
                                            vertical: 12,
                                          ),
                                          child: Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  'Мои факты',
                                                  style: TextStyle(
                                                    fontSize: 17,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                              ),
                                              Text(
                                                '${entries.length} / ${Memory.limit}',
                                                style: TextStyle(color: muted),
                                              ),
                                            ],
                                          ),
                                        ),
                                        for (final id in entries.keys)
                                          TweenAnimationBuilder<double>(
                                            key: id,
                                            tween: Tween(begin: 0, end: 1),
                                            duration: Duration(
                                              milliseconds: reduced ? 0 : 400,
                                            ),
                                            curve: bounce,
                                            builder: (_, v, w) =>
                                                Transform.translate(
                                                  offset: Offset(
                                                    0,
                                                    8 * (1 - v),
                                                  ),
                                                  child: Opacity(
                                                    opacity: v.clamp(0, 1),
                                                    child: w,
                                                  ),
                                                ),
                                            child: Row(
                                              children: [
                                                Expanded(
                                                  child: TextFormField(
                                                    initialValue: entries[id],
                                                    minLines: 1,
                                                    maxLines: 4,
                                                    maxLength: Memory.length,
                                                    inputFormatters: [
                                                      TextInputFormatter.withFunction(
                                                        (old, next) =>
                                                            next.text.length <=
                                                                Memory.length
                                                            ? next
                                                            : old,
                                                      ),
                                                    ],
                                                    onChanged: (v) =>
                                                        entries[id] = v,
                                                    decoration: InputDecoration(
                                                      hintText: 'Например, я люблю джаз',
                                                      border: InputBorder.none,
                                                      counterText: '',
                                                      hintStyle: TextStyle(
                                                        color: muted,
                                                        fontSize: 15,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                                Press(
                                                  () => update(
                                                    () => entries.remove(id),
                                                  ),
                                                  SizedBox(
                                                    width: 44,
                                                    height: 48,
                                                    child: Mark(
                                                      I.trash,
                                                      size: 20,
                                                      color: Colors.redAccent,
                                                    ),
                                                  ),
                                                  tip: 'Удалить факт',
                                                ),
                                              ],
                                            ),
                                          ),
                                        if (entries.length < Memory.limit)
                                          Press(
                                            () => update(
                                              () => entries[UniqueKey()] = '',
                                            ),
                                            SizedBox(
                                              height: 52,
                                              child: Center(
                                                child: Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    Mark(
                                                      I.add,
                                                      size: 20,
                                                      color: blue,
                                                    ),
                                                    SizedBox(width: 5),
                                                    Text(
                                                      'Добавить факт',
                                                      style: TextStyle(
                                                        color: blue,
                                                        fontWeight:
                                                            FontWeight.w600,
                                                        fontSize: 16,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ),
                                      ]),
                                      SizedBox(height: 16),
                                    ] else
                                      group([
                                        Text(
                                          'Память недоступна. Перезапустите приложение.',
                                        ),
                                      ]),
                                  ] else ...[
                                    group([
                                      Row(
                                        children: [
                                          Mark(I.lock, color: blue, size: 21),
                                          SizedBox(width: 12),
                                          Expanded(
                                            child: SideFade(
                                              TextFormField(
                                                initialValue: secret,
                                                autocorrect: false,
                                                enableSuggestions: false,
                                                obscureText: hidden,
                                                onChanged: (a) =>
                                                    secret = a.trim(),
                                                decoration: InputDecoration(
                                                  hintText:
                                                      'API-ключ OpenRouter',
                                                  border: InputBorder.none,
                                                ),
                                              ),
                                            ),
                                          ),
                                          iconTap(
                                            'Видимость ключа',
                                            hidden ? I.eye : I.eye_slash,
                                            () =>
                                                update(() => hidden = !hidden),
                                            color: muted,
                                          ),
                                        ],
                                      ),
                                    ]),
                                    Padding(
                                      padding: EdgeInsets.fromLTRB(
                                        12,
                                        9,
                                        10,
                                        19,
                                      ),
                                      child: Text(
                                        'Ключ хранится на телефоне. OpenRouter получает сообщения, фото, текст вложений и результаты функций. Бесплатные модели могут сохранять данные.',
                                        style: TextStyle(
                                          color: muted,
                                          height: 1.4,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),

                                    group([
                                      Padding(
                                        padding: EdgeInsets.only(top: 14),
                                        child: Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                'Громкость голоса',
                                                style: TextStyle(
                                                  fontSize: 16,
                                                  fontWeight: FontWeight.w500,
                                                ),
                                              ),
                                            ),
                                            if (!speak)
                                              MotionIcon(
                                                I.speaker_slash,
                                                color: Colors.redAccent,
                                                size: 22,
                                              )
                                            else
                                              AnimatedSwitcher(
                                                duration: Duration(
                                                  milliseconds: 130,
                                                ),
                                                child: Text(
                                                  '${(level * 100).round()}%',
                                                  key: ValueKey(
                                                    (level * 100).round(),
                                                  ),
                                                  style: TextStyle(
                                                    color: blue,
                                                    fontFeatures: [
                                                      FontFeature.tabularFigures(),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                      ExcludeSemantics(
                                        excluding: !speak,
                                        child: IgnorePointer(
                                          ignoring: !speak,
                                          child: AnimatedOpacity(
                                            duration: Duration(
                                              milliseconds: 220,
                                            ),
                                            opacity: speak ? 1 : .36,
                                            child: Column(
                                              children: [
                                                Row(
                                                  children: [
                                                    iconTap(
                                                      'Тише',
                                                      I.speaker_1,
                                                      speak
                                                          ? () => adjust(
                                                              level - .1,
                                                            )
                                                          : null,
                                                      color: muted,
                                                    ),
                                                    Expanded(
                                                      child: Liquid(
                                                        speak ? level : 0,
                                                        (x) {
                                                          if (speak) adjust(x);
                                                        },
                                                      ),
                                                    ),
                                                    iconTap(
                                                      'Громче',
                                                      I.speaker_2,
                                                      speak
                                                          ? () => adjust(
                                                              level + .1,
                                                            )
                                                          : null,
                                                      color: muted,
                                                    ),
                                                  ],
                                                ),
                                                Divider(height: 1),
                                                SideFade(
                                                  TextFormField(
                                                    enabled: speak,
                                                    initialValue: v,
                                                    onChanged: (a) =>
                                                        v = a.trim(),
                                                    decoration: InputDecoration(
                                                      border: InputBorder.none,
                                                      hintText: 'ID голоса Fish Audio (необязательно)',
                                                      hintStyle: TextStyle(
                                                        fontSize: 14,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                      Divider(height: 1),
                                      toggle(
                                        'Отправлять голосом',
                                        'Сразу после распознавания',
                                        auto,
                                        (a) => update(() => auto = a),
                                      ),
                                    ]),
                                    SizedBox(height: 16),
                                    group([
                                      Padding(
                                        padding: EdgeInsets.only(
                                          top: 16,
                                          bottom: 13,
                                        ),
                                        child: Align(
                                          alignment: Alignment.centerLeft,
                                          child: Text(
                                            'Оформление',
                                            style: TextStyle(
                                              fontSize: 17,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ),
                                      ThemePicker(
                                        mode,
                                        (v) => update(() => mode = v),
                                      ),
                                      SizedBox(height: 16),
                                    ]),
                                    SizedBox(height: 16),
                                    group([
                                      Press(
                                        () => update(
                                          () => choosingName = !choosingName,
                                        ),
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                'Имя ассистента',
                                                style: TextStyle(
                                                  fontWeight: FontWeight.w500,
                                                  fontSize: 16,
                                                ),
                                              ),
                                            ),
                                            AnimatedSwitcher(
                                              duration: Duration(
                                                milliseconds: 230,
                                              ),
                                              child: Text(
                                                selectedName,
                                                key: ValueKey(selectedName),
                                                style: TextStyle(
                                                  color: blue,
                                                  fontSize: 15,
                                                ),
                                              ),
                                            ),
                                            SizedBox(width: 8),
                                            AnimatedRotation(
                                              turns: choosingName ? .5 : 0,
                                              duration: Duration(
                                                milliseconds: 370,
                                              ),
                                              curve: bounce,
                                              child: Mark(
                                                I.chevron_down,
                                                color: muted,
                                                size: 17,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (choosingName)
                                        for (final (i, name) in names.indexed)
                                          PopIn(
                                            delay: i * 25,
                                            child: Press(
                                              () => update(() {
                                                selectedName = name;
                                                choosingName = false;
                                              }),
                                              Row(
                                                children: [
                                                  Expanded(
                                                    child: Text(
                                                      name,
                                                      style: TextStyle(
                                                        color:
                                                            selectedName == name
                                                            ? blue
                                                            : ink,
                                                        fontSize: 16,
                                                      ),
                                                    ),
                                                  ),
                                                  if (selectedName == name)
                                                    Mark(
                                                      I.done,
                                                      color: blue,
                                                      size: 20,
                                                    ),
                                                ],
                                              ),
                                            ),
                                          ),
                                      Divider(height: 1),
                                      Press(
                                        () async {
                                          try {
                                            await phone.invokeMethod(
                                              'assistant',
                                            );
                                          } catch (_) {
                                            notify(
                                              'Откройте настройки приложений по умолчанию в Android',
                                            );
                                          }
                                        },
                                        Center(
                                          child: Text(
                                            'Ассистент по умолчанию',
                                            style: TextStyle(
                                              color: blue,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ]),
                                    SizedBox(height: 16),
                                    group([
                                      PromptPreview(
                                        basePrompt.replaceFirst(
                                          'Джарвис',
                                          selectedName,
                                        ),
                                      ),
                                      Padding(
                                        padding: EdgeInsets.only(
                                          top: 16,
                                          bottom: 10,
                                        ),
                                        child: Align(
                                          alignment: Alignment.centerLeft,
                                          child: Text(
                                            'Мои инструкции',
                                            style: TextStyle(
                                              fontSize: 17,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ),
                                      Divider(height: 1),
                                      Padding(
                                        padding: EdgeInsets.only(bottom: 14),
                                        child: TextFormField(
                                          initialValue: instructions,
                                          textAlignVertical:
                                              TextAlignVertical.top,
                                          onChanged: (a) =>
                                              instructions = a.trim(),
                                          minLines: 3,
                                          maxLines: 6,
                                          maxLength: 1500,
                                          decoration: InputDecoration(
                                            isDense: true,
                                            contentPadding:
                                                EdgeInsets.symmetric(
                                                  vertical: 12,
                                                ),
                                            hintStyle: TextStyle(
                                              color: muted,
                                              fontSize: 15,
                                            ),
                                            counterStyle: TextStyle(
                                              color: muted,
                                              fontSize: 12,
                                            ),
                                            hintText: 'Как к вам обращаться, стиль ответов…',
                                            border: InputBorder.none,
                                          ),
                                        ),
                                      ),
                                    ]),
                                    SizedBox(height: 16),
                                    group([
                                      Padding(
                                        padding: EdgeInsets.symmetric(
                                          vertical: 14,
                                        ),
                                        child: Text(
                                          'Доступ к функциям',
                                          style: TextStyle(
                                            fontSize: 18,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        '0 — выполнять сразу. 1 — спрашивать перед каждым вызовом.',
                                        style: TextStyle(color: muted),
                                      ),
                                      Press(
                                        () async {
                                          try {
                                            await phone.invokeMethod(
                                              'overlaySettings',
                                            );
                                          } catch (_) {
                                            notify(
                                              'Нет доступа к настройкам Android',
                                            );
                                          }
                                        },
                                        Center(
                                          child: Text(
                                            'Подтверждения поверх приложений',
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              color: blue,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        ),
                                      ),
                                      for (final e in labels.entries)
                                        if (e.key != 'remember') ...[
                                          toggle(
                                            e.value,
                                            levels[e.key]!
                                                ? '1 · Подтверждение'
                                                : '0 · Сразу',
                                            levels[e.key]!,
                                            (a) =>
                                                update(() => levels[e.key] = a),
                                          ),
                                          Divider(height: 1),
                                        ],
                                    ]),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          top: 0,
                          left: 0,
                          right: 0,
                          child: AnimatedContainer(
                            duration: Duration(milliseconds: 180),
                            height: 76,
                            decoration: BoxDecoration(
                              color: paper,
                              boxShadow: [
                                BoxShadow(
                                  color: paper.withValues(
                                    alpha: scrolled ? .88 : .65,
                                  ),
                                  blurRadius: 18,
                                  offset: Offset(0, 7),
                                ),
                              ],
                            ),
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                Positioned(
                                  top: 8,
                                  child: Container(
                                    width: 38,
                                    height: 4,
                                    decoration: BoxDecoration(
                                      color: muted.withValues(alpha: .32),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                  ),
                                ),
                                Positioned(
                                  top: 31,
                                  child: Text(
                                    factsOnly ? 'Память' : 'Настройки',
                                    style: TextStyle(
                                      fontSize: 19,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -.55,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  paper.withValues(alpha: 0),
                                  paper.withValues(alpha: .95),
                                  paper,
                                ],
                                stops: [0, .48, 1],
                              ),
                            ),
                            child: Padding(
                              padding: EdgeInsets.only(top: 6, bottom: 10),
                              child: Center(
                                child: Press(
                                  () => Navigator.pop(c, true),
                                  Container(
                                    height: 48,
                                    padding: EdgeInsets.symmetric(
                                      horizontal: 28,
                                    ),
                                    decoration: BoxDecoration(
                                      color: cobalt,
                                      borderRadius: BorderRadius.circular(26),
                                      boxShadow: [
                                        BoxShadow(
                                          color: cobalt.withValues(alpha: .21),
                                          offset: Offset(0, 5),
                                          blurRadius: 14,
                                        ),
                                      ],
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Mark(
                                          I.done,
                                          color: Colors.white,
                                          size: 20,
                                        ),
                                        SizedBox(width: 8),
                                        Text(
                                          'Сохранить',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w600,
                                            fontSize: 16,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  tip: 'Сохранить',
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
    if (ok != true || !mounted) {
      await player?.setVolume(volume);
      return;
    }
    if (factsOnly) {
      if (original != null) {
        final next = Memory.fromDraft(
          enabled,
          learn,
          entries.values,
          continuity: continuity,
          conversations: past,
        );
        if (next.encode() != original.encode()) {
          try {
            await saveMemory(next);
          } catch (_) {
            notify('Не удалось записать память');
          }
        }
      }
      if (access['remember'] != levels['remember']) {
        await widget.prefs.setBool('confirm.remember', levels['remember']!);
        access['remember'] = levels['remember']!;
      }
      return;
    }
    await widget.prefs.setString('assistantName', selectedName);
    if (mounted) setState(() => assistant = selectedName);
    await widget.prefs.setDouble('volume', level);
    await widget.prefs.setString('appearance', mode);
    await widget.prefs.setBool('autoSend', auto);
    await widget.prefs.setString('prompt', instructions);
    for (final e in levels.entries) {
      if (access[e.key] != e.value) {
        await widget.prefs.setBool('confirm.${e.key}', e.value);
      }
    }
    access.addAll(levels);
    autoSend = auto;
    prompt = instructions;
    dark.value = mode == 'system'
        ? WidgetsBinding.instance.platformDispatcher.platformBrightness ==
              Brightness.dark
        : mode == 'dark';
    volume = level;

    try {
      if (secret != keyValue && secret.isEmpty) {
        await vault.delete(key: 'openrouter');
      } else if (secret != keyValue) {
        await vault.write(key: 'openrouter', value: secret);
      }
      await widget.prefs.setString('voice', v);
      if (secret != keyValue) await stop();
      if (mounted) {
        setState(() {
          keyValue = secret;
          voice = v;
        });
      }
    } catch (_) {
      notify('Не удалось сохранить настройки');
    }
  }

  Future<void> stop() async {
    audioId++;
    if (mounted) setState(() => playing = null);
    await player?.stop();
  }

  Future<void> read(int index) async {
    if (!speak) return;
    final was = playing == index;
    await stop();
    if (was || !mounted) return;
    if (keyValue.isEmpty) return settings();
    final id = audioId;
    setState(() => playing = index);
    try {
      final api = Router(keyValue);
      player ??= AudioPlayer();
      var rest = rows[index]['text'] as String;
      while (rest.isNotEmpty && audioId == id) {
        var end = min(rest.length, 900);
        if (rest.length > end) {
          final i = rest.lastIndexOf(' ', end);
          if (i > 450) end = i;
          if (rest.codeUnitAt(end - 1) >> 10 == 54) end--;
        }
        final bytes = await api.speech(rest.substring(0, end), voice);
        if (audioId != id) return;
        final done = player!.onPlayerComplete.first;
        await player!.play(
          BytesSource(bytes, mimeType: 'audio/mpeg'),
          volume: volume,
        );
        await done.timeout(Duration(minutes: 4));
        rest = rest.substring(end).trimLeft();
      }
    } catch (e) {
      if (id == audioId) {
        notify(e is String ? e : 'Не удалось воспроизвести Fish Audio');
      }
    } finally {
      if (mounted && audioId == id) setState(() => playing = null);
    }
  }

  void bottom() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (scroll.hasClients) scroll.jumpTo(scroll.position.maxScrollExtent);
  });
  void add(Json row) {
    if (!mounted) return;
    setState(() => rows.add(row));
    persist();
    bottom();
  }

  Future<String> run(String name, Json a, String question) async {
    if (!mounted) return 'Отменено';
    if (name == 'remember') {
      a = {...a, 'fact': Memory.contextualFact(a['fact'], question)};
    }
    final detail = switch (name) {
      'set_volume' => "Мультимедиа · ${a['percent']}%",
      'sms_draft' => "${a['number']}\n${a['text']}",
      'create_event' =>
        "${a['title']}\n${a['start'].replaceAll('T', ' ')} · ${a['minutes']} мин.",
      'random_number' => "От ${a['min']} до ${a['max']}",
      'alarm' =>
        '${a['hour'].toString().padLeft(2, '0')}:${a['minute'].toString().padLeft(2, '0')}',
      'timer' => '${a['seconds']} сек.',
      _ => a.values.join(' '),
    };
    final row = <String, dynamic>{
      'role': 'tool',
      'name': name,
      'text': detail,
      'status': 'Вызов…',
    };
    add(row);
    String finish(String s) {
      if (mounted) setState(() => row['status'] = s);
      persist();
      bottom();
      return s;
    }

    try {
      if (name == 'remember') {
        if (memory == null || editing) {
          return finish('Память сейчас недоступна');
        }
        final reason = memory!.check(a['fact'], question);
        if (reason != null) return finish(reason);
      }
      if (access[name] ?? true) {
        bool? decision;
        if (WidgetsBinding.instance.lifecycleState ==
            AppLifecycleState.paused) {
          try {
            decision = await phone.invokeMethod<bool>(
              'backgroundConfirm',
              '${labels[name]} · $name()\n$detail',
            );
          } catch (_) {}
        }
        if (!mounted) return finish('Отменено');
        final yes =
            decision ??
            await confirm(
              context,
              labels[name]!,
              'Разрешить вызов $name()?\n$detail',
              'Разрешить',
            );
        if (yes != true || !mounted) return finish('Отменено пользователем');
      }
      if (name == 'remember') {
        final book = memory!;
        if (editing) return finish('Открыты настройки, запись отменена');
        final reason = book.check(a['fact'], question);
        if (reason != null) return finish(reason);
        await saveMemory(book.remember(a['fact']));
        return finish('Сохранено в памяти');
      }
      if (name == 'random_number') {
        final int low = a['min'], high = a['max'];
        return finish((low + Random().nextInt(high - low + 1)).toString());
      }
      if (name == 'calculate') return finish(calc(a));
      if (name == 'clock') {
        return finish(DateTime.now().toLocal().toString().split('.').first);
      }
      return finish(await phone.invokeMethod<String>(name, a) ?? 'Нет данных');
    } catch (_) {
      return finish('Действие недоступно на телефоне');
    }
  }

  Future<void> send() async {
    if (busy || listening || picking || clearing || editing) return;
    final document = file;
    final image = photo;
    final question = input.text.trim().isNotEmpty
        ? input.text.trim()
        : document != null
        ? 'Кратко изложи содержание файла'
        : image != null
        ? 'Что на фото?'
        : '';
    if (question.isEmpty) return;
    final explicitName = image == null && document == null
        ? Memory.requestedName(question)
        : null;
    if (keyValue.isEmpty && explicitName == null) {
      await settings();
      if (keyValue.isEmpty || !mounted) return;
    }
    busy = true;
    await stop();
    if (!mounted) return;
    FocusScope.of(context).unfocus();
    input.clear();
    photo = null;
    file = null;
    attaching = false;
    add({
      'role': 'user',
      'text': question,
      'image': image,
      if (document != null) 'file': document['name'],
    });
    try {
      final api = Router(
        keyValue,
        prompt,
        memory ?? const Memory(enabled: false),
        assistant,
      );
      if (image != null || document != null) vision = api;
      final answer = explicitName != null
          ? await run('remember', {'fact': explicitName}, question)
          : vision == null
          ? await api.ask(
              [
                ...history,
                {'role': 'user', 'content': question},
              ],
              true,
              (name, args) => run(name, args, question),
            )
          : await api.describe(
              history,
              question,
              image,
              document: document?['text'],
            );
      if (!mounted) return;
      history.addAll([
        {'role': 'user', 'content': question},
        {'role': 'assistant', 'content': answer},
      ]);
      if (history.length > 16) history.removeRange(0, 2);
      add({'role': 'assistant', 'text': answer});
      if (speak && keyValue.isNotEmpty) read(rows.length - 1);
    } catch (e) {
      if (!mounted) return;
      if (image != null || document != null) {
        file = document;
        photo = image;
        if (input.text.trim().isEmpty) input.text = question;
      }
      add({
        'role': 'error',
        'text': e is String
            ? e
            : 'Не удалось получить ответ. Проверьте подключение к интернету.',
      });
    } finally {
      vision = null;
      if (mounted) setState(() => busy = false);
    }
  }

  bool overlay = false, listening = false;
  String voiceState = '', draft = '';
  double amplitude = 0;
  late String prompt = widget.prefs.getString('prompt') ?? '';
  late bool autoSend = widget.prefs.getBool('autoSend') ?? false;
  late final access = {
    for (final n in labels.keys)
      n:
          widget.prefs.getBool('confirm.$n') ??
          ![
            'clock',
            'battery',
            'calculate',
            'get_volume',
            'storage',
            'random_number',
          ].contains(n),
  };
  Future<void> saving = Future.value();
  void persist() {
    final json = jsonEncode([
      for (final r in rows.skip(max(0, rows.length - 150)))
        Map.of(r)..remove('image'),
    ]);
    saving = saving
        .then((_) => vault.write(key: 'chat', value: json))
        .catchError((Object e) {
          notify('Не удалось сохранить историю');
        });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    overlay = widget.assist;
    if (overlay) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) settle(resting);
      });
    }
    try {
      for (final r in (jsonDecode(widget.saved) as List).cast<Json>()) {
        if (r['status'] == 'Вызов…') r['status'] = 'Прервано';
        rows.add(r);
        if (r['role'] == 'user' || r['role'] == 'assistant') {
          history.add({'role': r['role'], 'content': r['text']});
        }
      }
      while (history.length > 16) {
        history.removeAt(0);
      }
    } catch (_) {}
    if (rows.isNotEmpty) bottom();
    phone.setMethodCallHandler((call) async {
      if (!mounted) return;
      if (call.method == 'overlay') {
        Navigator.of(context).popUntil((route) => route.isFirst);
        present(call.arguments == true);
        bottom();
        return;
      }
      if (!listening) return;
      switch (call.method) {
        case 'ready':
          setState(() => voiceState = 'Слушаю…');
          break;
        case 'processing':
          setState(() => voiceState = 'Распознаю…');
          break;
        case 'level':
          setState(
            () => amplitude = ((call.arguments as double) / 10).clamp(0, 1),
          );
          break;
        case 'partial':
        case 'final':
          final text = call.arguments as String;
          if (text.isNotEmpty) {
            input.text = [draft, text].where((s) => s.isNotEmpty).join(' ');
          }
          if (call.method == 'final') {
            setState(() => listening = false);
            if (autoSend && text.isNotEmpty) send();
          }
          break;
        case 'failure':
          setState(() => listening = false);
          notify(call.arguments.toString(), voice: true);
          break;
      }
    });
  }

  Future<void> cancelSpeech() async {
    input.text = draft;
    setState(() => listening = false);
    await phone.invokeMethod('cancel');
  }

  Future<void> dictate() async {
    if (listening || busy || picking || clearing) return;
    await stop();
    if (!mounted) return;
    attaching = false;
    draft = input.text;
    FocusScope.of(context).unfocus();
    setState(() {
      noticeTimer?.cancel();
      notice = null;
      listening = true;
      voiceState = 'Подключаю микрофон…';
      amplitude = 0;
    });
    try {
      await phone.invokeMethod('dictate');
    } catch (_) {
      if (mounted) setState(() => listening = false);
      notify('Микрофон недоступен', voice: true);
    }
  }

  Future<void> pick([ImageSource? source]) async {
    if (picking || busy || listening || clearing) return;
    setState(() {
      attaching = false;
      picking = true;
    });
    try {
      if (source == null) {
        final selected = await phone.invokeMapMethod<String, String>(
          'document',
        );
        if (selected != null && mounted) {
          setState(() {
            photo = null;
            file = selected;
          });
        }
        return;
      }
      final f = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1280,
        maxHeight: 1280,
        imageQuality: 95,
      );
      if (f == null) return;
      final original = await f.readAsBytes();
      if (original.length > 18000000) {
        notify('Выберите фото меньшего размера');
        return;
      }
      final bytes = await phone
          .invokeMethod<Uint8List>('jpeg', original)
          .timeout(const Duration(seconds: 12));
      if (bytes == null || bytes.isEmpty) throw FormatException();
      if (bytes.length > 6000000) {
        notify('Выберите фото до 6 МБ');
        return;
      }
      if (mounted) {
        setState(() {
          file = null;
          photo = bytes;
        });
      }
    } catch (e) {
      if (mounted) {
        notify(
          source == null
              ? (e is PlatformException
                    ? e.message ?? 'Не удалось прочитать файл'
                    : 'Не удалось прочитать файл')
              : 'Не удалось открыть фото',
        );
      }
    } finally {
      if (mounted) setState(() => picking = false);
    }
  }

  late int deck =
      (widget.prefs.getInt('suggestions') ?? 0) % suggestions.length;
  Future<void> clear() async {
    if (busy || picking || clearing || editing) return;
    clearing = true;
    try {
      if (await confirm(
                context,
                'Очистить чат и память?',
                'Удалятся переписка, все факты и сохранённые разговоры на телефоне. Настройки останутся. Отменить удаление нельзя.',
                'Очистить',
              ) !=
              true ||
          !mounted) {
        return;
      }
      if (listening) await cancelSpeech();
      await stop();
      await saving;
      await pendingMemory;
      final book = memory;
      await saveMemory(
        Memory(
          enabled: book?.enabled ?? true,
          learn: book?.learn ?? true,
          continuity: book?.continuity ?? true,
        ),
      );
      await vault.delete(key: 'chat');
      if (!mounted) return;
      forgetCopies();
      setState(() {
        deck = (deck + 1) % suggestions.length;
        unawaited(widget.prefs.setInt('suggestions', deck));
        rows.clear();
        history.clear();
        input.clear();
        draft = '';
        photo = null;
        file = null;
        attaching = false;
        notice = null;
      });
    } catch (_) {
      if (mounted) {
        notify('Не удалось полностью очистить данные. Повторите попытку.');
      }
    } finally {
      clearing = false;
    }
  }

  Widget attachmentTray() => AnimatedSize(
    duration: Duration(milliseconds: reduced ? 0 : 380),
    reverseDuration: Duration(milliseconds: reduced ? 0 : 260),
    alignment: Alignment.bottomCenter,
    curve: bounce,
    child: attaching
        ? Container(
            key: Key('attachment-tray'),
            margin: EdgeInsets.symmetric(horizontal: 18),
            decoration: surfaceStyle(24),
            padding: EdgeInsets.symmetric(vertical: 12, horizontal: 6),
            child: Row(
              children: [
                for (final (i, option) in <(String, String, ImageSource?)>[
                  (I.photo, 'Галерея', ImageSource.gallery),
                  (I.camera, 'Камера', ImageSource.camera),
                  (I.file, 'Файл', null),
                ].indexed)
                  Expanded(
                    child: PopIn(
                      delay: i * 48,
                      child: Press(
                        () => pick(option.$3),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: blue.withValues(alpha: .11),
                              ),
                              child: Mark(option.$1, size: 21, color: blue),
                            ),
                            SizedBox(height: 5),
                            Text(
                              option.$2,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          )
        : SizedBox(width: double.infinity, height: 0),
  );

  Widget welcome() => LayoutBuilder(
    builder: (c, box) {
      final small = overlay || box.maxHeight < 450;
      return SingleChildScrollView(
        physics: BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.maxHeight),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (!small)
                Press(
                  dictate,
                  SizedBox.square(
                    dimension: min(box.maxHeight * .41, 267),
                    child: Orb(),
                  ),
                ),
              Text(
                'Чем помочь?',
                style: TextStyle(
                  fontSize: 33,
                  letterSpacing: -1.35,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (keyValue.isEmpty)
                Press(
                  settings,
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Mark(I.lock, color: blue, size: 17),
                      SizedBox(width: 7),
                      Text(
                        'Подключить OpenRouter',
                        style: TextStyle(
                          color: blue,
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                )
              else if (!small)
                Padding(
                  padding: EdgeInsets.only(top: 8, bottom: 13),
                  child: Text(
                    'Коснитесь сферы, чтобы говорить',
                    style: TextStyle(color: muted, fontSize: 15),
                  ),
                ),
              SizedBox(height: small ? 8 : 24),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 20),
                child: LayoutBuilder(
                  builder: (c, b) => Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      for (final (i, entry) in suggestions[deck].indexed)
                        SizedBox(
                          width: (b.maxWidth - 12) / 2,
                          child: SuggestionCard(
                            key: ValueKey('$deck/$i'),
                            entry: entry,
                            index: i,
                            onTap: () {
                              input.text = entry.$4;
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              SizedBox(height: 14),
            ],
          ),
        ),
      );
    },
  );
  Widget item(int i) {
    final row = rows[i], text = row['text'] as String;
    if (row['role'] == 'user') {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          margin: EdgeInsets.only(left: 35, top: 18, bottom: 15),
          padding: EdgeInsets.symmetric(horizontal: 17, vertical: 12),
          decoration: BoxDecoration(
            color: cobalt,
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(23),
              topRight: Radius.circular(23),
              bottomLeft: Radius.circular(23),
              bottomRight: Radius.circular(7),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (row['file'] != null)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Mark(I.file, color: Colors.white, size: 18),
                    SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        row['file'],
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              if (row['image'] != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.memory(row['image'], height: 130),
                ),
              SelectableText(
                text,
                style: TextStyle(fontSize: 16, color: Colors.white),
              ),
            ],
          ),
        ),
      );
    }
    if (row['role'] == 'tool') {
      return Container(
        margin: EdgeInsets.symmetric(vertical: 6),
        decoration: surfaceStyle(19),
        padding: EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Mark(I.bolt, color: blue, size: 21),
            SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${labels[row['name']]}  ·  ${row['name']}()',
                    style: TextStyle(color: blue, fontWeight: FontWeight.w600),
                  ),
                  if (text.isNotEmpty) Text(text),
                  Text(
                    row['status'],
                    style: TextStyle(color: muted, height: 1.45),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }
    if (row['role'] == 'error') {
      return Text(text, style: TextStyle(color: Color(0xffac3930)));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Mark(I.waveform, color: blue, size: 21),
            Text(
              '  $assistant',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
            ),
            Spacer(),
            iconTap(
              'Копировать',
              copies.containsKey(row) ? I.done : I.doc_on_doc,
              () => copyAnswer(row),
              color: copies.containsKey(row) ? blue : muted,
            ),
            iconTap(
              playing == i ? 'Остановить' : 'Озвучить',
              playing == i ? I.stop_circle : I.speaker_2,
              speak ? () => read(i) : null,
              color: blue,
            ),
          ],
        ),
        SelectableText(
          text,
          style: TextStyle(fontSize: 17, height: 1.45, letterSpacing: -.22),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !overlay && !menuOpen && !attaching,
    onPopInvokedWithResult: (didPop, result) {
      if (!didPop) {
        if (attaching) {
          setState(() => attaching = false);
        } else if (menuOpen) {
          changeMenu(false);
        } else if (overlay) {
          settle(0);
        }
      }
    },
    child: Scaffold(
      backgroundColor: overlay ? Colors.transparent : paper,
      body: LayoutBuilder(
        builder: (context, b) => AnimatedBuilder(
          animation: sheet,
          builder: (context, child) {
            final h = b.maxHeight;
            final amount = sheet.value.clamp(0.0, 1.0);
            final expansion = ((amount - resting) / (1 - resting)).clamp(
              0.0,
              1.0,
            );
            final insetTop = MediaQuery.paddingOf(context).top;
            return ColoredBox(
              color: Colors.black.withValues(
                alpha: .34 * min(1.0, amount / resting),
              ),
              child: Align(
                alignment: Alignment.bottomCenter,
                child: Transform.translate(
                  offset: Offset(0, h * max(0.0, resting - amount)),
                  child: SizedBox(
                    height: h * max(resting, amount),
                    width: double.infinity,
                    child: ClipRRect(
                      key: Key('assistant-panel'),
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(
                          36 * ((1 - amount) / (1 - resting)).clamp(0, 1),
                        ),
                      ),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: dark.value
                                ? [
                                    Color(0xff0c151f),
                                    Color(0xff173655),
                                    paper,
                                    Color(0xff101c2a),
                                  ]
                                : [
                                    Color(0xfffbfdff),
                                    Color(0xffe6f1ff),
                                    paper,
                                    Color(0xffeef3fa),
                                  ],
                            stops: [0, .32, .71, 1],
                          ),
                        ),
                        child: CustomPaint(
                          child: SafeArea(
                            top: !overlay,
                            child: Column(
                              children: [
                                if (overlay)
                                  SizedBox(
                                    height:
                                        36 * (1 - expansion) +
                                        insetTop * expansion,
                                    child: Opacity(
                                      opacity: 1 - expansion,
                                      child: handle(h),
                                    ),
                                  ),
                                Expanded(
                                  child: Center(
                                    child: ConstrainedBox(
                                      constraints: BoxConstraints(
                                        maxWidth: 620,
                                      ),
                                      child: Stack(
                                        fit: StackFit.expand,
                                        children: [
                                          Column(
                                            children: [
                                              Padding(
                                                padding: EdgeInsets.fromLTRB(
                                                  18,
                                                  10,
                                                  18,
                                                  4,
                                                ),
                                                child: Row(
                                                  children: [
                                                    if (rows.isNotEmpty)
                                                      menuButton()
                                                    else
                                                      iconTap(
                                                        speak
                                                            ? 'Отключить озвучку'
                                                            : 'Включить озвучку',
                                                        speak
                                                            ? I.speaker_2
                                                            : I.speaker_slash,
                                                        mute,
                                                        circle: true,
                                                      ),
                                                    if (rows.isEmpty &&
                                                        MediaQuery.sizeOf(
                                                              context,
                                                            ).width >=
                                                            370)
                                                      SizedBox(width: 54),
                                                    Expanded(
                                                      child: Column(
                                                        children: [
                                                          Text(
                                                            assistant,
                                                            style: TextStyle(
                                                              fontSize: 19,
                                                              letterSpacing:
                                                                  -.55,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w700,
                                                            ),
                                                          ),
                                                          Text(
                                                            MediaQuery.sizeOf(
                                                                      context,
                                                                    ).width <
                                                                    370
                                                                ? 'Nemotron VL'
                                                                : 'Nemotron 3.5 Super VL',
                                                            textAlign: TextAlign
                                                                .center,
                                                            style: TextStyle(
                                                              fontSize: 12,
                                                              color: muted,
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                    if (rows.isEmpty) ...[
                                                      iconTap(
                                                        'Память',
                                                        I.memory,
                                                        () => openPanel(true),
                                                        circle: true,
                                                      ),
                                                      SizedBox(width: 8),
                                                    ],
                                                    iconTap(
                                                      'Настройки',
                                                      I.slider_horizontal_3,
                                                      settings,
                                                      circle: true,
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              Expanded(
                                                child: rows.isEmpty
                                                    ? welcome()
                                                    : EdgeFade(
                                                        ListView.builder(
                                                          physics:
                                                              BouncingScrollPhysics(
                                                                parent:
                                                                    AlwaysScrollableScrollPhysics(),
                                                              ),
                                                          keyboardDismissBehavior:
                                                              ScrollViewKeyboardDismissBehavior
                                                                  .onDrag,
                                                          controller: scroll,
                                                          padding:
                                                              EdgeInsets.all(
                                                                20,
                                                              ),
                                                          itemCount:
                                                              rows.length +
                                                              (busy ? 1 : 0),
                                                          itemBuilder: (_, i) =>
                                                              i == rows.length
                                                              ? Padding(
                                                                  padding:
                                                                      EdgeInsets.symmetric(
                                                                        vertical:
                                                                            16,
                                                                      ),
                                                                  child: Row(
                                                                    children: [
                                                                      CupertinoActivityIndicator(),
                                                                      Text(
                                                                        vision ==
                                                                                null
                                                                            ? '   Думаю…'
                                                                            : rows.last['file'] != null
                                                                            ? '   Читаю файл…'
                                                                            : '   Рассматриваю фото…',
                                                                        style: TextStyle(
                                                                          color:
                                                                              muted,
                                                                        ),
                                                                      ),
                                                                    ],
                                                                  ),
                                                                )
                                                              : PopIn(
                                                                  key:
                                                                      ObjectKey(
                                                                        rows[i],
                                                                      ),
                                                                  child: item(
                                                                    i,
                                                                  ),
                                                                ),
                                                        ),
                                                      ),
                                              ),
                                              voiceBar(),
                                              attachmentTray(),
                                              if (picking)
                                                Padding(
                                                  padding: EdgeInsets.all(8),
                                                  child:
                                                      CupertinoActivityIndicator(),
                                                ),
                                              if (file != null && !attaching)
                                                PopIn(
                                                  child: Padding(
                                                    padding:
                                                        EdgeInsets.symmetric(
                                                          horizontal: 18,
                                                        ),
                                                    child: Row(
                                                      children: [
                                                        Mark(
                                                          I.file,
                                                          color: blue,
                                                          size: 20,
                                                        ),
                                                        SizedBox(width: 8),
                                                        Expanded(
                                                          child: SideFade(
                                                            SingleChildScrollView(
                                                              scrollDirection:
                                                                  Axis.horizontal,
                                                              child: Text(
                                                                file!['name']!,
                                                                maxLines: 1,
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                        iconTap(
                                                          'Убрать файл',
                                                          I.xmark_circle,
                                                          () => setState(
                                                            () => file = null,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ),
                                              if (photo != null && !attaching)
                                                Row(
                                                  mainAxisAlignment:
                                                      MainAxisAlignment.center,
                                                  children: [
                                                    ClipRRect(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            12,
                                                          ),
                                                      child: Image.memory(
                                                        photo!,
                                                        height: 52,
                                                      ),
                                                    ),
                                                    iconTap(
                                                      'Убрать фото',
                                                      I.xmark_circle,
                                                      () => setState(
                                                        () => photo = null,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              Container(
                                                margin: EdgeInsets.fromLTRB(
                                                  16,
                                                  10,
                                                  16,
                                                  14,
                                                ),
                                                child: SurfaceClip(
                                                  radius: 31,
                                                  child: Container(
                                                    padding: EdgeInsets.all(6),
                                                    decoration: surfaceStyle(
                                                      31,
                                                    ),
                                                    child: Row(
                                                      children: [
                                                        iconTap(
                                                          'Вложения',
                                                          attaching
                                                              ? I.close
                                                              : I.attach,
                                                          busy ||
                                                                  listening ||
                                                                  picking
                                                              ? null
                                                              : () {
                                                                  FocusScope.of(
                                                                    context,
                                                                  ).unfocus();
                                                                  setState(
                                                                    () => attaching =
                                                                        !attaching,
                                                                  );
                                                                },
                                                          color: muted,
                                                        ),
                                                        Expanded(
                                                          child: TextField(
                                                            controller: input,
                                                            onTap: () {
                                                              if (attaching) {
                                                                setState(
                                                                  () =>
                                                                      attaching =
                                                                          false,
                                                                );
                                                              }
                                                            },
                                                            readOnly: listening,
                                                            minLines: 1,
                                                            maxLines: 4,
                                                            textInputAction:
                                                                TextInputAction
                                                                    .send,
                                                            onTapOutside: (_) =>
                                                                FocusScope.of(
                                                                  context,
                                                                ).unfocus(),
                                                            onSubmitted: (_) =>
                                                                send(),
                                                            decoration:
                                                                InputDecoration(
                                                                  hintText: 'Сообщение',
                                                                  hintStyle:
                                                                      TextStyle(
                                                                        color:
                                                                            muted,
                                                                      ),
                                                                  border:
                                                                      InputBorder
                                                                          .none,
                                                                ),
                                                          ),
                                                        ),
                                                        if ((photo != null ||
                                                                file != null) &&
                                                            !listening &&
                                                            !busy)
                                                          PopIn(
                                                            child: iconTap(
                                                              'Диктовать',
                                                              I.mic_fill,
                                                              dictate,
                                                              color: blue,
                                                            ),
                                                          ),
                                                        ValueListenableBuilder(
                                                          valueListenable:
                                                              input,
                                                          builder: (_, val, _) {
                                                            final ready =
                                                                val.text
                                                                    .trim()
                                                                    .isNotEmpty ||
                                                                photo != null ||
                                                                file != null;
                                                            return Press(
                                                              listening
                                                                  ? () => phone
                                                                        .invokeMethod(
                                                                          "stop",
                                                                        )
                                                                  : busy
                                                                  ? vision
                                                                        ?.cancel
                                                                  : ready
                                                                  ? send
                                                                  : dictate,
                                                              Container(
                                                                width: 46,
                                                                height: 46,
                                                                decoration:
                                                                    BoxDecoration(
                                                                      color:
                                                                          cobalt,
                                                                      shape: BoxShape
                                                                          .circle,
                                                                    ),
                                                                child: MotionIcon(
                                                                  listening ||
                                                                          vision !=
                                                                              null
                                                                      ? I.stop_fill
                                                                      : ready
                                                                      ? I.arrow_up
                                                                      : I.mic_fill,
                                                                  color: Colors
                                                                      .white,
                                                                  size: 24,
                                                                ),
                                                              ),
                                                              tip:
                                                                  vision != null
                                                                  ? 'Остановить анализ'
                                                                  : listening
                                                                  ? 'Остановить запись'
                                                                  : ready
                                                                  ? 'Отправить'
                                                                  : 'Диктовать',
                                                            );
                                                          },
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          if (menuOpen)
                                            Positioned.fill(
                                              top: 60,
                                              child: GestureDetector(
                                                behavior:
                                                    HitTestBehavior.opaque,
                                                onTap: () => changeMenu(false),
                                              ),
                                            ),
                                          if (rows.isNotEmpty) dropdown(),
                                        ],
                                      ),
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
          },
        ),
      ),
    ),
  );
}
