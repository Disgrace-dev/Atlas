import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'orb.dart';
import 'sources.dart';

const _phone = MethodChannel('jarvis/actions');
const currentVersion = '5.1.0';

bool newer(String candidate, String current) {
  if (!RegExp(r'^\d{1,5}\.\d{1,5}\.\d{1,5}$').hasMatch(candidate)) return false;
  final a = candidate.split('.').map(int.parse).toList(),
      b = current.split('.').map(int.parse).toList();
  for (int i = 0; i < 3; i++) {
    if (a[i] != b[i]) return a[i] > b[i];
  }
  return false;
}

List<String> changes(String body) => body
    .split('\n')
    .where((s) => s.startsWith('- ') || s.startsWith('* '))
    .map((s) => s.substring(2).replaceAll(RegExp(r'[`*]'), ''))
    .take(16)
    .toList();

Future<void> checkRelease(
  BuildContext context,
  SharedPreferences prefs,
  bool Function() available, {
  ValueChanged<String>? report,
}) async {
  try {
    final info = await _phone.invokeMapMethod<String, dynamic>('edition');
    if (!context.mounted) return;
    if (info == null) {
      report?.call('Не удалось определить версию');
      return;
    }
    final beta = prefs.getBool('beta') == true;
    final latest = beta
        ? (await releaseHistory(true)).first
        : await fetchJson(
            Uri.https(
              'api.github.com',
              '/repos/Disgrace-dev/Atlas/releases/latest',
            ),
          );
    final v = (latest['tag_name'] as String).replaceFirst(RegExp('^v'), '');
    if (!newer(v, info['version'] as String) ||
        (!beta && latest['prerelease'] == true) ||
        latest['draft'] == true) {
      report?.call('Установлена последняя версия');
      return;
    }
    if (report == null &&
        (prefs.getInt('later.$v') ?? 0) >
            DateTime.now().millisecondsSinceEpoch) {
      return;
    }
    final asset = UpdateAsset.fromRelease(latest, v, beta: beta);
    if (asset == null || info['personal'] == true) {
      report?.call('Нет совместимого APK для этой сборки');
      return;
    }
    if (prefs.getBool('wifiUpdate') == true &&
        prefs.getString("skipAuto") != v) {
      try {
        await _phone.invokeMethod("updateSchedule", {
          "version": v,
          "sha": asset.sha,
          "bytes": asset.bytes,
          "wifi": true,
        });
      } catch (_) {}
    }
    final lines = changes(latest['body'] ?? '');
    if (!context.mounted || !available()) return;
    final personal = info['personal'] == true;
    final go = await Navigator.of(context).push<bool>(
      PageRouteBuilder(
        fullscreenDialog: true,
        transitionDuration: const Duration(milliseconds: 430),
        transitionsBuilder: (_, a, b, c) => SlideTransition(
          position: Tween(
            begin: const Offset(0, 1),
            end: Offset.zero,
          ).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
          child: c,
        ),
        pageBuilder: (c, _, _) => ReleaseView(
          v,
          lines,
          personal,
          asset: asset,
          prefs: prefs,
          beta: latest['prerelease'] == true,
        ),
      ),
    );
    if (go != true) {
      await prefs.setInt(
        'later.$v',
        DateTime.now().add(const Duration(days: 1)).millisecondsSinceEpoch,
      );
    }
  } catch (_) {
    report?.call('Не удалось проверить GitHub. Повторите позже.');
  }
}

class UpdateAsset {
  final String sha;
  final int bytes;
  const UpdateAsset(this.sha, this.bytes);
  static UpdateAsset? fromRelease(
    Map latest,
    String version, {
    bool beta = false,
  }) {
    if (!newer(version, '0.0.0') ||
        latest['tag_name'] != 'v$version' ||
        latest['draft'] == true ||
        (!beta && latest['prerelease'] == true) ||
        latest['assets'] is! List) {
      return null;
    }
    final name = 'Atlas-$version.apk';
    final url =
        'https://github.com/Disgrace-dev/Atlas/releases/download/v$version/$name';
    for (final a in (latest['assets'] as List).whereType<Map>()) {
      if (a['name'] != name ||
          a['browser_download_url'] != url ||
          a['state'] != 'uploaded') {
        continue;
      }
      final size = a['size'], digest = a['digest'];
      if (size is int &&
          size > 0 &&
          size <= 512 * 1024 * 1024 &&
          digest is String &&
          RegExp(r'^sha256:[a-f0-9]{64}$').hasMatch(digest)) {
        return UpdateAsset(digest.substring(7), size);
      }
    }
    return null;
  }
}

class ReleaseView extends StatefulWidget {
  const ReleaseView(
    this.version,
    this.lines,
    this.personal, {
    this.asset,
    this.prefs,
    this.beta = false,
    super.key,
  });
  final String version;
  final List<String> lines;
  final bool personal;
  final SharedPreferences? prefs;
  final bool beta;
  final UpdateAsset? asset;
  @override
  State<ReleaseView> createState() => _ReleaseState();
}

class _ReleaseState extends State<ReleaseView> with WidgetsBindingObserver {
  String get version => widget.version;
  List<String> get lines => widget.lines;
  bool get personal => widget.personal;
  Timer? timer;
  int transferred = 0;
  bool pending = false;
  bool foreground = true;
  bool resumePending = false;
  String phase = 'idle', problem = '';
  bool get loading => phase == 'loading' || phase == 'checking';
  bool get watching =>
      phase == 'idle' &&
      widget.prefs?.getBool('wifiUpdate') == true &&
      widget.prefs?.getString('skipAuto') != version;
  bool get installing => phase == 'installing' || phase == 'staging';
  bool get active => loading || installing;
  String mb(int n) => (n / 1048576).toStringAsFixed(1).replaceAll('.', ',');
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.asset != null && !personal) unawaited(command('probe'));
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);

    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    resumePending = foreground && pending;
    if (foreground &&
        !pending &&
        (active || watching || phase == 'permission')) {
      unawaited(command('resume'));
    }
  }

  Future<void> command(String op) async {
    final asset = widget.asset;
    if (asset == null || personal) return;
    if (pending && op != 'cancel') return;
    pending = true;
    timer?.cancel();
    try {
      final r = await _phone.invokeMapMethod<String, dynamic>('updateApk', {
        'version': version,
        'bytes': asset.bytes,
        'sha': asset.sha,
        'op': op,
      });
      if (op == 'download' &&
          widget.prefs != null &&
          r?['state'] == 'loading') {
        try {
          await _phone.invokeMethod('updateSchedule', {
            'version': version,
            'bytes': asset.bytes,
            'sha': asset.sha,
            'wifi': false,
          });
        } catch (_) {}
      }
      if (op == 'cancel') await widget.prefs?.setString('skipAuto', version);
      if (!mounted) return;
      setState(() {
        phase = r?['state'] as String? ?? 'failed';
        transferred = (r?['received'] as int? ?? 0).clamp(0, asset.bytes);
        problem = r?['error'] as String? ?? '';
        if (phase == 'busy') {
          problem = 'Дождитесь завершения текущей установки.';
        }
      });
      if ((active || watching) && foreground) {
        timer = Timer(
          Duration(milliseconds: watching ? 2500 : 240),
          () => command('poll'),
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          phase = 'failed';
          problem = 'Обновление недоступно. Повторите попытку.';
        });
      }
    } finally {
      pending = false;
      if (mounted && resumePending && foreground) {
        resumePending = false;
        if (phase == 'permission' || active) unawaited(command('resume'));
      }
    }
  }

  Widget control(String label, VoidCallback? action, {bool primary = true}) =>
      Press(
        action,
        AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          alignment: Alignment.center,
          height: 52,
          margin: const EdgeInsets.only(top: 10),
          decoration: BoxDecoration(
            color: primary ? cobalt : tile,
            borderRadius: BorderRadius.circular(28),
          ),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: Text(
              label,
              key: ValueKey(label),
              style: TextStyle(
                color: primary ? Colors.white : ink,
                fontSize: 17,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      );
  Widget controls() {
    final asset = widget.asset;
    final value = asset == null ? 0.0 : transferred / asset.bytes;
    final ready = phase == 'ready' || phase == 'permission';
    final label = switch (phase) {
      'loading' => 'Загрузка · ${(value * 100).floor()}%',
      'checking' => 'Проверяю подпись и файл…',
      'staging' => 'Подготовка к установке…',
      'installing' => 'Подтвердите обновление в Android',
      'permission' => 'Разрешите установку из Атласа',
      'ready' => 'Обновление загружено',
      'failed' => 'Не удалось загрузить обновление',
      _ =>
        watching ? 'Ожидание автозагрузки по Wi-Fi' : 'Обновление приложения',
    };
    return AnimatedSize(
      duration: const Duration(milliseconds: 260),
      alignment: Alignment.bottomCenter,
      curve: Curves.easeOutCubic,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (asset != null && !personal) ...[
            if (active || ready || watching || problem.isNotEmpty) ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      style: TextStyle(
                        color: ink,
                        fontWeight: FontWeight.w600,
                        fontSize: 15,
                      ),
                    ),
                  ),
                  if (phase == 'loading')
                    Text(
                      '${mb(transferred)} / ${mb(asset.bytes)} МБ',
                      style: TextStyle(color: muted, fontSize: 13),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              if (active || ready)
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: TweenAnimationBuilder<double>(
                    duration: const Duration(milliseconds: 220),
                    tween: Tween(end: value),
                    builder: (_, v, _) => LinearProgressIndicator(
                      value: phase == 'loading'
                          ? v
                          : ready
                          ? 1
                          : null,
                      minHeight: 6,
                      color: blue,
                      backgroundColor: tile,
                    ),
                  ),
                ),
              const SizedBox(height: 8),
            ],
            if (problem.isNotEmpty)
              Text(
                problem,
                textAlign: TextAlign.center,
                style: TextStyle(color: muted, fontSize: 14),
              )
            else if (!loading)
              Text(
                installing
                    ? 'Android закроет Атлас на время установки.'
                    : ready
                    ? 'Файл проверен. Android запросит подтверждение.'
                    : '${mb(asset.bytes)} МБ · загрузка внутри Атласа',
                style: TextStyle(color: muted, fontSize: 14),
                textAlign: TextAlign.center,
              ),
            if (loading)
              control(
                'Отменить загрузку',
                () => command('cancel'),
                primary: false,
              )
            else if (!installing)
              control(
                ready
                    ? 'Обновить'
                    : phase == 'failed'
                    ? 'Повторить загрузку'
                    : 'Установить обновление',
                () => command(
                  phase == 'permission'
                      ? 'resume'
                      : ready
                      ? 'install'
                      : 'download',
                ),
              ),
          ],
          if (!active)
            control(
              'Позже',
              () => Navigator.pop(context, false),
              primary: false,
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !installing,
    child: Scaffold(
      backgroundColor: paper,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 12, 22, 12),
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  children: [
                    const SizedBox(height: 24),
                    const Center(
                      child: SizedBox.square(dimension: 116, child: Orb()),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      'Атлас $version',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: ink,
                        fontSize: 32,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      widget.beta
                          ? 'Бета-версия · возможны ошибки'
                          : 'Доступна новая версия',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: muted, fontSize: 16),
                    ),
                    const SizedBox(height: 30),
                    Container(
                      decoration: surfaceStyle(24),
                      child: ExpansionTile(
                        iconColor: blue,
                        collapsedIconColor: muted,
                        trailing: MotionIcon(
                          I.chevron_down,
                          color: blue,
                          size: 20,
                        ),
                        initiallyExpanded: true,
                        shape: const Border(),
                        collapsedShape: const Border(),
                        title: Text(
                          'Что нового',
                          style: TextStyle(
                            color: ink,
                            fontWeight: FontWeight.w600,
                            fontSize: 18,
                          ),
                        ),
                        children: [
                          for (final line
                              in lines.isEmpty
                                  ? ['Подробности доступны в релизе на GitHub.']
                                  : lines)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(18, 4, 18, 16),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '•   ',
                                    style: TextStyle(color: blue, fontSize: 17),
                                  ),
                                  Expanded(
                                    child: Text(
                                      line,
                                      style: TextStyle(
                                        color: ink,
                                        fontSize: 16,
                                        height: 1.35,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    if (personal)
                      Text(
                        'У тебя личная сборка. Версия с Inter установится отдельно, без переноса чата и ключа. Для обновления текущего приложения нужен личный APK.',
                        style: TextStyle(color: muted, height: 1.4),
                      ),
                  ],
                ),
              ),
              controls(),
            ],
          ),
        ),
      ),
    ),
  );
}

Map<String, String> words(String raw) {
  final result = <String, String>{};
  for (final line in raw.split('\n')) {
    final i = line.indexOf('=');
    if (i <= 0) continue;
    final key = line.substring(0, i).trim(),
        value = line.substring(i + 1).trim();
    if (key.isNotEmpty &&
        key.length <= 48 &&
        value.isNotEmpty &&
        value.length <= 100) {
      result[key.toLowerCase()] = value;
    }
    if (result.length >= 50) break;
  }
  return result;
}

String pronounce(String text, String raw) {
  final map = words(raw);
  if (map.isEmpty) return text;
  final keys = map.keys.toList()..sort((a, b) => b.length.compareTo(a.length));
  return text.replaceAllMapped(
    RegExp(
      r'(?<![\p{L}\d])(?:' +
          keys.map(RegExp.escape).join('|') +
          r')(?![\p{L}\d])',
      unicode: true,
      caseSensitive: false,
    ),
    (m) => map[m[0]!.toLowerCase()] ?? m[0]!,
  );
}

class Phrases {
  String sent = '';
  String take(String input, {bool finalPart = false}) {
    final text = input.trimLeft();
    if (!text.startsWith(sent)) return '';
    final rest = text.substring(sent.length);
    if (finalPart) {
      sent = text;
      return rest;
    }
    if (rest.length < 42) return '';
    for (final m in RegExp(r'[.!?…]\s+').allMatches(rest)) {
      final part = rest.substring(0, m.end);
      if (m.end < 36 ||
          part.split('||').length.isEven ||
          part.split('```').length.isEven) {
        continue;
      }
      sent += part;
      return part;
    }
    return '';
  }
}

List<String> linksIn(String text) =>
    RegExp(r'https?://[^\s<>"\]]+', caseSensitive: false)
        .allMatches(text)
        .map((m) => m[0]!.replaceFirst(RegExp(r'[.,;!?)]+$'), ''))
        .where((s) {
          final uri = Uri.tryParse(s);
          return uri != null &&
              uri.host.isNotEmpty &&
              uri.userInfo.isEmpty &&
              s.length < 2048;
        })
        .toSet()
        .take(6)
        .toList();

class Sources extends StatelessWidget {
  const Sources(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) {
    final links = linksIn(text);
    if (links.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (i, url) in links.indexed)
            Press(
              () async {
                final yes = await confirm(
                  context,
                  'Открыть ссылку?',
                  url,
                  'Открыть',
                );
                if (yes == true) {
                  try {
                    await _phone.invokeMethod('browse', url);
                  } catch (_) {
                    if (context.mounted) {
                      await Clipboard.setData(ClipboardData(text: url));
                    }
                  }
                }
              },
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: surfaceStyle(24),
                child: Text(
                  '${i + 1}  ·  ${Uri.parse(url).host}',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: blue, fontWeight: FontWeight.w600),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

Future<List<Map>> releaseHistory(bool beta) async {
  final raw = await fetchFeed(
    Uri.https('api.github.com', '/repos/Disgrace-dev/Atlas/releases', {
      'per_page': '40',
    }),
  );
  final releases = (raw as List).whereType<Map>().where((r) {
    final v = r['tag_name'].toString().replaceFirst(RegExp('^v'), '');
    return UpdateAsset.fromRelease(r, v, beta: beta) != null;
  }).toList();
  releases.sort((a, b) {
    final x = a['tag_name'].substring(1) as String,
        y = b['tag_name'].substring(1) as String;
    return x == y
        ? 0
        : newer(x, y)
        ? -1
        : 1;
  });
  return releases;
}

Future<void> showNews(BuildContext c) async {
  await showModalBottomSheet<void>(
    context: c,
    backgroundColor: paper,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Атлас  $currentVersion',
              style: TextStyle(color: blue, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            Text(
              'Что нового',
              style: TextStyle(
                color: ink,
                fontSize: 28,
                fontWeight: FontWeight.w700,
              ),
            ),
            for (final (icon, t) in [
              (
                I.slider_horizontal_3,
                'Студия с палитрой, предпросмотром и темами по календарю',
              ),
              (
                I.past,
                'Фоновая загрузка, продолжение после обрыва и история версий',
              ),
              (I.mic_fill, 'Настройки пауз в диалоге и команды голосом'),
              (I.memory, 'Дополнения в памяти и сценариях'),
            ])
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Row(
                  children: [
                    Mark(icon, size: 22, color: blue),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Text(
                        t,
                        style: TextStyle(color: ink, fontSize: 16),
                      ),
                    ),
                  ],
                ),
              ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Продолжить'),
            ),
          ],
        ),
      ),
    ),
  );
}

class UpdateOptions extends StatefulWidget {
  const UpdateOptions(this.prefs, {super.key});
  final SharedPreferences prefs;
  @override
  State<UpdateOptions> createState() => _UpdateOptions();
}

class _UpdateOptions extends State<UpdateOptions> {
  @override
  Widget build(BuildContext context) {
    final prefs = widget.prefs;
    return DecoratedBox(
      decoration: surfaceStyle(20),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Обновления',
              style: TextStyle(
                color: ink,
                fontWeight: FontWeight.w700,
                fontSize: 18,
              ),
            ),
            for (final (key, label) in [
              ('wifiUpdate', 'Автозагрузка по Wi-Fi'),
              ('beta', 'Получать бета-версии'),
            ])
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(label, style: TextStyle(color: ink)),
                    ),
                    Liquid(prefs.getBool(key) == true ? 1 : 0, (v) async {
                      final enabled = v > .5;
                      if (enabled == (prefs.getBool(key) ?? false)) return;
                      await prefs.setBool(key, enabled);
                      if (!enabled) {
                        try {
                          await _phone.invokeMethod('updateSchedule', {
                            'off': true,
                          });
                        } catch (_) {}
                      }
                      if (mounted) setState(() {});
                    }, toggle: true),
                  ],
                ),
              ),
            Text(
              'После проверки версий · без автоматической установки',
              style: TextStyle(color: muted, fontSize: 13),
            ),
            const SizedBox(height: 10),
            FilledButton.tonal(
              onPressed: () {
                final list = releaseHistory(prefs.getBool('beta') == true);
                showModalBottomSheet<void>(
                  context: context,
                  backgroundColor: paper,
                  showDragHandle: true,
                  builder: (_) => FutureBuilder<List<Map>>(
                    future: list,
                    builder: (_, snapshot) {
                      if (snapshot.hasError) {
                        return const Center(
                          child: Text('Не удалось получить историю с GitHub'),
                        );
                      }
                      if (!snapshot.hasData) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      return ListView(
                        padding: const EdgeInsets.all(12),
                        children: [
                          for (final v in snapshot.data!)
                            ExpansionTile(
                              title: Text(v['name'] ?? v['tag_name']),
                              children: [
                                Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Text(
                                    changes(v['body'] ?? '').join('\n\n'),
                                  ),
                                ),
                              ],
                            ),
                        ],
                      );
                    },
                  ),
                );
              },
              child: const Text('История версий'),
            ),
          ],
        ),
      ),
    );
  }
}
