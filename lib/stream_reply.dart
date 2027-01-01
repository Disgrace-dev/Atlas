import 'dart:convert';

// Only completed events may supply executable tool arguments.
Future<Map<String, dynamic>> readReply(
  Stream<List<int>> bytes,
  void Function(String) update, [
  void Function(Map)? usage,
  String Function(int)? failure,
]) async {
  final text = StringBuffer();
  final calls = <int, Map<String, dynamic>>{};
  final reasoning = <dynamic>[];
  bool finished = false;
  final elapsed = Stopwatch()..start();
  bool first = true;
  await for (final line
      in bytes.transform(utf8.decoder).transform(const LineSplitter())) {
    if (!line.startsWith('data:')) continue;
    final payload = line.substring(5).trim();
    if (payload == '[DONE]') {
      finished = true;
      break;
    }
    if (payload.isEmpty) continue;
    final event = jsonDecode(payload);
    if (event['usage'] is Map) usage?.call(event['usage']);
    final issue = event['error'];
    if (issue != null) {
      throw failure?.call(
            issue is Map ? int.tryParse('${issue['code']}') ?? 500 : 500,
          ) ??
          'Ошибка модели. Повторите запрос.';
    }
    final choices = event['choices'] as List?;
    if (choices == null || choices.isEmpty) continue;
    final choice = choices.first;
    final end = choice['finish_reason'];
    if (end == 'error' || end == 'content_filter') {
      throw 'Модель прервала ответ.';
    }
    if (end == 'length' && calls.isNotEmpty) {
      throw 'Команда оборвалась. Уточните запрос.';
    }
    if (end != null) finished = true;
    final delta = choice['delta'] ?? choice['message'];
    if (delta == null) continue;
    if (delta['reasoning_details'] is List) {
      reasoning.addAll(delta['reasoning_details']);
    }
    for (final item in delta['tool_calls'] ?? const []) {
      final index = item['index'] ?? 0;
      final call = calls.putIfAbsent(
        index,
        () => {
          'type': 'function',
          'function': {'name': '', 'arguments': ''},
        },
      );
      if (item['id'] != null) call['id'] = item['id'];
      final f = item['function'];
      for (final k in ['name', 'arguments']) {
        if (f?[k] != null) call['function'][k] += f[k];
      }
    }
    final part = delta['content'];
    if (part is String && part.isNotEmpty) {
      text.write(part);
      if (calls.isEmpty && (first || elapsed.elapsedMilliseconds >= 45)) {
        update(text.toString());
        first = false;
        elapsed.reset();
      }
    }
  }
  if (!finished) throw 'Связь прервалась до завершения ответа.';
  if (calls.isNotEmpty) {
    if (calls.values.any((c) => c['id'] == null)) throw 'Неполная команда.';
    update('');
  }
  return {
    'content': text.toString(),
    if (calls.isNotEmpty) 'tool_calls': calls.values.toList(),
    if (reasoning.isNotEmpty && calls.isNotEmpty)
      'reasoning_details': reasoning,
  };
}
