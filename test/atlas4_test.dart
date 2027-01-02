import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:jarvis/memory.dart';
import 'package:jarvis/outgoing.dart';
import 'package:jarvis/quick.dart';
import 'package:jarvis/router.dart';

class Scripted extends Router {
  Scripted(this.script) : super('local');
  final List<Json> script;
  final models = <String>[];
  @override
  Future<Json> chat(String model, List<Json> messages, bool tools) async {
    models.add(model);
    final data = script.removeAt(0);
    if (data.containsKey('throw')) throw data['throw'];
    return data;
  }
}

void main() {
  test('Categorise locally and discard the legacy change log', () {
    const old = Memory(facts: ['Я живу в Брянске']);
    final updated = old.withFacts([
      'Мой друг Андрей',
      'Мой проект Атлас',
      'Я обычно гуляю',
    ]);
    expect(updated.facts.map(Memory.category), [4, 6, 5]);
    expect(updated.encode(), isNot(contains('Брянске')));
    expect(
      Memory.decode(
        '{"enabled":true,"learn":true,"facts":[],"changes":["old"]}',
      ).encode(),
      isNot(contains('changes')),
    );
    expect(Memory.matches('Ёлка', 'елка'), true);
    expect(Memory.category('До 2099-01-01 11:00 · тренировка'), 3);
  });
  test('VK and MAX obey draft rules', () {
    for (final (name, app) in [('вк', 'VK'), ('макс', 'MAX')]) {
      final d = delivery('Напиши маме в $name привет')!;
      expect(d.app, app);
      expect(valid(d.method, d.command.$2), true);
      expect(
        delivery('Расскажи ей о нашей беседе', previous: d)!.compose,
        true,
      );
    }
  });
  test('Offline commands are valid', () {
    for (final (phrase, tool) in [
      ('Включи песню Звезда', 'play_track'),
      ('Прочитай сообщения от мамы', 'recent_messages'),
      ('Открой Telegram и VK', 'open_group'),
      ('Отправь документ в MAX', 'share_document'),
      ('Подключи наушники', 'bluetooth'),
      ('Подключи наушники Studio', 'connect_audio'),
      ('Открой поиск в Телеграме', 'chat_control'),
    ]) {
      final result = quickCommand(phrase)!;
      expect(result.$1, tool);
      expect(valid(tool, result.$2), true);
    }
  });
  test('Fallback on model rate limit only before streaming', () async {
    final r = Scripted([
      {'throw': 'Лимит бесплатной модели. Повторите позже.'},
      {'content': 'Ответ'},
    ]);
    expect(
      await r.ask(
        [
          {'role': 'user', 'content': 'Привет'},
        ],
        true,
        (n, a) async => 'no',
      ),
      'Ответ',
    );
    expect(r.models, [vl, fast]);
    final auth = Scripted([
      {'throw': 'Проверьте API-ключ в настройках.'},
    ]);
    await expectLater(
      auth.ask(
        [
          {'role': 'user', 'content': 'Привет'},
        ],
        true,
        (n, a) async => 'no',
      ),
      throwsA(isA<String>()),
    );
    expect(auth.models, [vl]);
  });
  test('Parallel read-only calls keep result order and deduplicate', () async {
    final r = Scripted([
      {
        'tool_calls': [
          for (final n in ['battery', 'clock', 'clock'])
            {
              'id': n,
              'function': {'name': n, 'arguments': '{}'},
            },
        ],
      },
      {'content': 'Готово'},
    ])..parallelAllowed = (_) => true;
    final barrier = Completer<void>();
    final seen = <String>[];
    await r.ask(
      [
        {'role': 'user', 'content': 'время и заряд'},
      ],
      true,
      (n, a) async {
        seen.add(n);
        if (seen.length == 2) barrier.complete();
        await barrier.future.timeout(const Duration(seconds: 1));
        return n;
      },
    );
    expect(seen, ['battery', 'clock']);
    expect(barrier.isCompleted, true);
  });
  test('Compaction preserves recent turns and original history', () {
    final log = <Json>[
      for (int i = 0; i < 10; i++) {'role': 'user', 'content': 'я' * 900},
    ];
    final reduced = Router.compact(log);
    expect(reduced.first['content'].length, lessThan(500));
    expect(reduced.last['content'].length, 900);
    expect(log.first['content'].length, 900);
  });
}
