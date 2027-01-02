import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'guard.dart';

String memoryId(String text) =>
    sha256.convert(utf8.encode(text.trim())).toString();
String pairId(String a, String b) => a.compareTo(b) < 0 ? '$a:$b' : '$b:$a';

// Keys contain only content IDs. A removed record must never leave a dangling link.
Map<String, String> pruneGraph(
  Map<String, String> graph,
  Iterable<String> records,
) {
  if (graph.isEmpty) return const {};
  final live = records.map(memoryId).toSet();
  return {
    for (final e in graph.entries)
      if (e.key == 'auto' ||
          e.key == 'snapshot' ||
          e.key.split(':').every(live.contains))
        e.key: e.value,
  };
}

Map<String, String> readGraph(Object? map) {
  if (map is! Map) return {};
  return {
    for (final e in map.entries)
      if (e.key is String &&
          e.value is String &&
          e.value.length <= 90 &&
          (e.key == 'auto' ||
              e.key == 'snapshot' ||
              RegExp(r'^[a-f0-9]{64}(?::[a-f0-9]{64})?$').hasMatch(e.key)))
        e.key as String: e.value as String,
  };
}

// A title supplied by the model is display-only, never part of a prompt or command.
Map<String, String> parseTopics(String response, List<String> records) {
  final result = <String, String>{};
  try {
    final start = response.indexOf('['), end = response.lastIndexOf(']');
    final groups = jsonDecode(response.substring(start, end + 1));
    for (final group in groups as List) {
      if (group is! Map || group['title'] is! String || group['ids'] is! List) {
        continue;
      }
      final label = (group['title'] as String).trim().replaceAll(
        RegExp(r'\s+'),
        ' ',
      );
      if (label.length < 2 ||
          label.length > 32 ||
          unsafeMemory(label) ||
          maskPrivate(label) != label ||
          !RegExp(r'^[a-zA-Zа-яА-ЯёЁ0-9 .+\-]+$').hasMatch(label)) {
        continue;
      }
      final ids = (group['ids'] as List)
          .whereType<int>()
          .where((i) => i >= 0 && i < records.length)
          .toSet();
      if (ids.length < 2) continue;
      for (final i in ids) {
        result[memoryId(records[i])] = label;
      }
    }
  } catch (_) {
    return {};
  }
  return result;
}

void moveEdges(Map<String, String> graph, String before, String after) {
  if (graph.isEmpty || before == after || before.trim().isEmpty) return;
  final old = memoryId(before), next = memoryId(after);
  if (old == next) return;
  for (final key in graph.keys.where((s) => s.contains(old)).toList()) {
    final value = graph.remove(key)!;
    if (!key.contains(':') || after.trim().isEmpty) continue;
    final other = key.split(':').firstWhere((s) => s != old, orElse: () => '');
    if (other.isNotEmpty && other != next) graph[pairId(next, other)] = value;
  }
}
