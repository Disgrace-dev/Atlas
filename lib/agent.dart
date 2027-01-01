import 'dart:convert';

import 'package:material_ui/material_ui.dart' hide Router;

import 'router.dart';
import 'orb.dart';

bool wantsPlan(String input) => RegExp(
  r'^(?:атлас[, ]+)?(?:агент(?:ный режим)?[,: ]|режим агента|подготовь (?:меня |всё |нас )?к |спланируй |организуй |составь план (?:на |для ))',
  caseSensitive: false,
).hasMatch(input.trim());

const planTools = {
  'departure',
  'clock',
  'battery',
  'next_event',
  'list_items',
  'forecast',
  'save_item',
  'remind',
  'alarm',
  'timer',
  'maps',
  'calculate',
  'world_time',
};
List<Json> parsePlan(String answer) {
  final clean = answer
      .trim()
      .replaceFirst(RegExp(r'^```(?:json)?\s*'), '')
      .replaceFirst(RegExp(r'\s*```$'), '');
  final data = jsonDecode(clean);
  if (data is! Map || data['steps'] is! List) throw const FormatException();
  final steps = data['steps'] as List;
  if (steps.isEmpty || steps.length > 7) throw const FormatException();
  final seen = <String>{};
  final safe = <Json>[];
  for (final row in steps) {
    if (row is! Map ||
        row['args'] is! Json ||
        !planTools.contains(row['name'])) {
      throw const FormatException();
    }
    final name = row['name'] as String;
    final args = row['args'] as Json;
    if ((name == 'departure' ? !validDeparture(args) : !valid(name, args)) ||
        args.values.any(
          (v) => v is String && RegExp(r'[\x00-\x1f\u202a-\u202e]').hasMatch(v),
        )) {
      throw const FormatException();
    }
    if (name == 'remind' && args['repeat'] != 'once') {
      throw const FormatException();
    }
    final id = jsonEncode([
      name,
      for (final k in (name == 'departure' ? departureArgs : specs[name]!).keys)
        args[k],
    ]);
    if (seen.add(id)) safe.add({'name': name, 'args': args, 'state': 'wait'});
  }
  return safe;
}

const departureArgs = {
  'arrival': 'HH:mm',
  'travel': 'минут в пути, от 1 до 1440',
  'buffer': 'минут запаса, от 0 до 180',
};
bool validDeparture(Json a) =>
    a.length == 3 &&
    a['arrival'] is String &&
    RegExp(r'^(?:[01]\d|2[0-3]):[0-5]\d$').hasMatch(a['arrival']) &&
    a['travel'] is int &&
    a['travel'] >= 1 &&
    a['travel'] <= 1440 &&
    a['buffer'] is int &&
    a['buffer'] >= 0 &&
    a['buffer'] <= 180;
String departure(Json a) {
  if (!validDeparture(a)) {
    throw const FormatException();
  }
  final parts = (a['arrival'] as String).split(':').map(int.parse).toList();
  final minutes =
      parts.first * 60 +
      parts.last -
      (a['travel'] as int) -
      (a['buffer'] as int);
  final time = minutes % 1440;
  final day = minutes < -1440
      ? ' за два дня'
      : minutes < 0
      ? ' накануне'
      : '';
  return 'Выйти$day в ${(time ~/ 60).toString().padLeft(2, '0')}:${(time % 60).toString().padLeft(2, '0')}.';
}

String stepTitle(Map step) {
  final a = step['args'] as Map;
  if (step['name'] == 'departure') {
    return 'К ${a["arrival"]} · в пути ${a["travel"]} мин · запас ${a["buffer"]} мин';
  }
  final suffix = switch (step['name']) {
    'alarm' =>
      "${a['hour'].toString().padLeft(2, '0')}:${a['minute'].toString().padLeft(2, '0')}",
    'timer' => "${a['seconds']} сек.",
    'remind' => "${a['text']} · через ${a['minutes']} мин",
    _ => a.values.join(' · '),
  };
  return [labels[step['name']]!, if (suffix.isNotEmpty) suffix].join(' · ');
}

class PlanQuestion implements Exception {
  const PlanQuestion(this.text);
  final String text;
}

class PlanAdvice implements Exception {
  const PlanAdvice(this.steps);
  final List<String> steps;
}

List<Json> readPlan(String raw) {
  final clean = raw
      .trim()
      .replaceFirst(RegExp(r'^```(?:json)?\s*', caseSensitive: false), '')
      .replaceFirst(RegExp(r'\s*```$'), '');
  final data = jsonDecode(clean);
  if (data is! Json) throw const FormatException();
  if (data.length == 1 &&
      data['question'] is String &&
      (data['question'] as String).trim().isNotEmpty) {
    throw PlanQuestion(data['question']);
  }
  final tips = data['advice'];
  if (data.length == 1 &&
      tips is List &&
      tips.isNotEmpty &&
      tips.length <= 7 &&
      tips.every(
        (t) => t is String && t.trim().isNotEmpty && t.length <= 1200,
      )) {
    throw PlanAdvice(tips.cast<String>());
  }
  return parsePlan(clean);
}

Future<List<Json>> requestPlan(
  Router api,
  String request, {
  List<Json> context = const [],
}) async {
  final rules =
      'Ты планировщик Атласа. Цель может быть обычным вопросом. Если человеку нужны объяснение, рекомендации или план, который нельзя полностью выполнить функциями телефона, верни {"advice":["конкретный первый шаг с пояснением","следующий шаг"]} из 1–7 полезных шагов. Не заявляй о выполнении. Не подменяй советы созданием заметок и не уточняй необязательные детали. Для явно запрошенных действий телефона используй формат steps. Сейчас ${DateTime.now()}. Для команд телефона верни JSON {"steps":[{"name":"clock","args":{}}]} из 1–7 независимых конкретных шагов в порядке исполнения. Проверки в начале. Не выдумывай адрес, город, время или дату. Не создавай будильник, таймер или напоминание без указанного времени. Для remind только repeat once. Если без уточнения нельзя составить даже полезную рекомендацию, верни {"question":"один уточняющий вопрос"}. Выбери ровно один формат из advice, steps или question. Только JSON. Схема функций: ${jsonEncode({
        for (final k in planTools) k: k == 'departure' ? ['Рассчитать время выхода. Используй только названное время прибытия и длительность поездки. Если запас не задан — ноль. Если не хватает времени прибытия или длительности, уточни.', departureArgs] : [descriptions[k], specs[k]],
      })}';
  final messages = <Json>[
    {'role': 'system', 'content': rules},
    ...context.skip(context.length > 6 ? context.length - 6 : 0),
    {'role': 'user', 'content': request},
  ];
  for (final model in [fast, vl]) {
    try {
      final reply = await api.chat(model, messages, false);
      final raw = reply['content'];
      if (raw is! String) throw const FormatException();
      return readPlan(api.redact(raw));
    } on PlanQuestion {
      rethrow;
    } on PlanAdvice {
      rethrow;
    } on FormatException {
      messages.add({
        'role': 'user',
        'content': 'Верни один JSON строго по схеме, без комментариев. Если подходящих функций нет, используй advice.',
      });
    } catch (e) {
      if (model == vl || e.toString().contains('API-ключ')) rethrow;
    }
  }
  throw 'Модель прислала некорректный план. Попробуйте ещё раз.';
}

class ProgressPlan extends StatelessWidget {
  const ProgressPlan(this.steps, {super.key, this.stop});
  final List steps;
  final VoidCallback? stop;
  @override
  Widget build(BuildContext context) => Container(
    decoration: surfaceStyle(24),
    padding: const EdgeInsets.fromLTRB(17, 15, 17, 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'План действий',
                style: TextStyle(
                  color: ink,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Text(
              '${steps.where((s) => s['state'] == 'ok').length} из ${steps.length}',
              style: TextStyle(color: blue),
            ),
          ],
        ),
        for (final (i, s) in steps.indexed)
          Padding(
            padding: const EdgeInsets.only(top: 13),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 25,
                  height: 24,
                  child: Center(
                    child: AnimatedSwitcher(
                      duration: Duration(
                        milliseconds: MediaQuery.disableAnimationsOf(context)
                            ? 0
                            : 260,
                      ),
                      child: switch (s['state']) {
                        'ok' => MotionIcon(
                          I.verified,
                          key: const ValueKey('ok'),
                          size: 21,
                          color: blue,
                        ),
                        'busy' => SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: blue,
                          ),
                        ),
                        'skip' => MotionIcon(I.close, size: 18, color: muted),
                        _ => Text('${i + 1}', style: TextStyle(color: muted)),
                      },
                    ),
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        stepTitle(s),
                        style: TextStyle(color: ink, fontSize: 15, height: 1.4),
                      ),
                      if (s['note'] != null)
                        Text(
                          s['note'],
                          style: TextStyle(
                            fontSize: 13,
                            color: muted,
                            height: 1.35,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        if (stop != null)
          TextButton(
            onPressed: stop,
            child: const Text('Остановить после шага'),
          ),
      ],
    ),
  );
}

class AgentDraft extends TextEditingController {
  final agent = ValueNotifier(false);
  static final prefix = RegExp(r'^\s*агент\s*,\s*', caseSensitive: false);
  @override
  set value(TextEditingValue next) {
    final match = prefix.firstMatch(next.text);
    if (match != null) {
      agent.value = true;
      next = next.replaced(TextRange(start: 0, end: match.end), '');
    }
    super.value = next;
  }

  @override
  void clear() {
    agent.value = false;
    super.clear();
  }

  @override
  void dispose() {
    agent.dispose();
    super.dispose();
  }
}

class AgentBadge extends StatelessWidget {
  const AgentBadge(this.remove, {super.key});
  final VoidCallback remove;
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Выйти из режима агента',
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: remove,
      child: Container(
        margin: const EdgeInsets.only(right: 6, top: 4, bottom: 4),
        padding: const EdgeInsets.fromLTRB(13, 9, 10, 9),
        decoration: BoxDecoration(
          color: blue.withValues(alpha: .14),
          borderRadius: BorderRadius.circular(26),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                'Агент',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: blue,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 6),
            MotionIcon(I.close, color: blue, size: 17),
          ],
        ),
      ),
    ),
  );
}
