import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

Future<Map<String, dynamic>> fetchJson(Uri uri) async =>
    (await fetchFeed(uri)) as Map<String, dynamic>;
Future<dynamic> fetchFeed(Uri uri) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
  try {
    final req = await client.getUrl(uri);
    req.followRedirects = false;
    req.headers.set(
      'User-Agent',
      'AtlasAndroid/2.2 (https://github.com/Disgrace-dev/Atlas)',
    );
    final res = await req.close().timeout(const Duration(seconds: 8));
    if (res.statusCode != 200) throw const FormatException();
    final data = <int>[];
    await for (final chunk in res.timeout(const Duration(seconds: 6))) {
      if (data.length + chunk.length > 6000000) throw const FormatException();
      data.addAll(chunk);
    }
    return jsonDecode(utf8.decode(data));
  } finally {
    client.close(force: true);
  }
}

Future<String> referenceSearch(String query) async {
  try {
    final data = await fetchJson(
      Uri.https('ru.wikipedia.org', '/w/api.php', {
        'action': 'query',
        'format': 'json',
        'formatversion': '2',
        'generator': 'search',
        'gsrsearch': query,
        'gsrlimit': '3',
        'prop': 'extracts',
        'exintro': '1',
        'explaintext': '1',
        'exchars': '550',
        'exlimit': '3',
      }),
    ).timeout(const Duration(seconds: 14));
    final pages = (data['query']?['pages'] as List? ?? []).cast<Map>().toList()
      ..sort((a, b) => (a['index'] as int).compareTo(b['index'] as int));
    if (pages.isEmpty) return 'В Википедии ничего не найдено.';
    return pages
        .map(
          (p) =>
              "${p['title']}\n${p['extract'] ?? ''}\nhttps://ru.wikipedia.org/?curid=${p['pageid']}",
        )
        .join('\n\n');
  } catch (_) {
    return 'Википедия не ответила. Поиск не выполнен.';
  }
}

String? chooseFreeAudio(List models) {
  String? fallback;
  for (final entry in models.whereType<Map>()) {
    final id = entry['id'];
    final modalities = entry['architecture']?['input_modalities'];
    if (id is String &&
        id.endsWith(':free') &&
        modalities is List &&
        modalities.contains('audio') &&
        (entry['architecture']?['output_modalities'] as List? ?? []).contains(
          'text',
        )) {
      if (id.startsWith('nvidia/nemotron')) return id;
      fallback ??= id;
    }
  }
  return fallback;
}

List<int> nearest(List<List<double>> vectors) {
  final q = vectors.first;
  double norm(List<double> v) =>
      math.sqrt(v.fold<double>(0, (n, x) => n + x * x));
  final scores = <(int, double)>[];
  final qn = norm(q);
  for (int i = 1; i < vectors.length; i++) {
    final v = vectors[i];
    if (q.isEmpty || v.length != q.length) continue;
    double dot = 0;
    for (int k = 0; k < q.length; k++) {
      dot += v[k] * q[k];
    }
    final score = dot / (qn * norm(v));
    if (score.isFinite && score > .38) scores.add((i - 1, score));
  }
  scores.sort((a, b) => b.$2.compareTo(a.$2));
  return scores.take(2).map((e) => e.$1).toList();
}
