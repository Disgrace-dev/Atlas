import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'orb.dart';
import 'sources.dart';

const _phone = MethodChannel('jarvis/actions');
const currentVersion = '4.1.0';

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
  bool Function() available,
) async {
  try {
    final info = await _phone.invokeMapMethod<String, dynamic>('edition');
    if (info == null || !context.mounted) return;
    final latest = await fetchJson(
      Uri.https('api.github.com', '/repos/Disgrace-dev/Atlas/releases/latest'),
    );
    final v = (latest['tag_name'] as String).replaceFirst(RegExp('^v'), '');
    if (!newer(v, info['version'] as String) ||
        latest['prerelease'] == true ||
        latest['draft'] == true) {
      return;
    }
    if ((prefs.getInt('later.$v') ?? 0) >
        DateTime.now().millisecondsSinceEpoch) {
      return;
    }
    final url =
        'https://github.com/Disgrace-dev/Atlas/releases/download/v$v/Atlas-$v.apk';
    if (!(latest['assets'] as List).any(
      (a) => a['browser_download_url'] == url,
    )) {
      return;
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
        pageBuilder: (c, _, _) => ReleaseView(v, lines, personal),
      ),
    );
    if (go == true) {
      await _phone.invokeMethod('browse', url);
    } else {
      await prefs.setInt(
        'later.$v',
        DateTime.now().add(const Duration(days: 1)).millisecondsSinceEpoch,
      );
    }
  } catch (_) {
    /* Offline startup stays silent. */
  }
}

class ReleaseView extends StatelessWidget {
  const ReleaseView(this.version, this.lines, this.personal, {super.key});
  final String version;
  final List<String> lines;
  final bool personal;
  @override
  Widget build(BuildContext context) => Scaffold(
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
                    'Доступна новая версия',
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
            for (final go in [true, false])
              Press(
                () => Navigator.pop(context, go),
                Container(
                  alignment: Alignment.center,
                  height: 52,
                  margin: const EdgeInsets.only(top: 10),
                  decoration: BoxDecoration(
                    color: go ? cobalt : tile,
                    borderRadius: BorderRadius.circular(28),
                  ),
                  child: Text(
                    go ? (personal ? 'Скачать с Inter' : 'Обновить') : 'Позже',
                    style: TextStyle(
                      color: go ? Colors.white : ink,
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
          ],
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
