import 'package:flutter_test/flutter_test.dart';
import 'package:jarvis/extras.dart';
import 'package:jarvis/quick.dart';
import 'package:jarvis/memory.dart';
import 'package:jarvis/router.dart';

void main() {
  test('Only newer stable releases qualify', () {
    expect(newer('3.10.0', '3.9.9'), isTrue);
    expect(newer('3.3.0', currentVersion), isFalse);
    expect(newer('4.0.0-rc', '3.3.0'), isFalse);
    expect(changes('## Title\n- **Списки**\n<img>\n* Чат'), ['Списки', 'Чат']);
  });
  test('Only complete speech segments play once', () {
    final p = Phrases();
    const first = 'Это первая достаточно длинная фраза для озвучивания. ';
    expect(
      p.take(
        '$first'
        'Продолжение',
      ),
      first,
    );
    expect(
      p.take(
        '$first'
        'Продолжение',
      ),
      isEmpty,
    );
    expect(
      p.take(
        '$first'
        'Продолжение',
        finalPart: true,
      ),
      'Продолжение',
    );
    expect(
      Phrases().take(
        'Очень длинная строка для проверки ||скрытый текст. Не читать',
      ),
      isEmpty,
    );
    expect(
      pronounce('Атлас и робот Атласик', 'атлас = Атла́с'),
      'Атла́с и робот Атласик',
    );
  });
  test('Links exclude script and userinfo', () {
    expect(
      linksIn(
        'javascript:alert(1) https://foo@bar.org https://example.org/page.',
      ),
      ['https://example.org/page'],
    );
  });
  test('Temporary fact expires at a defined minute', () {
    final at = DateTime(2030, 1, 1, 11, 30);
    final fact = Memory.temporary('Запомни на 2 часа: я на встрече', at)!;
    expect(Memory.current(fact, at), isTrue);
    expect(
      const Memory().archive([
        {'role': 'user', 'content': 'Запомни на 2 часа: я на встрече'},
      ]).conversations,
      isEmpty,
    );
    expect(
      const Memory(facts: ['До 2000-01-01 10:00 · старая запись'])
          .fresh()
          .facts,
      isEmpty,
    );
    expect(Memory.current(fact, at.add(const Duration(hours: 2))), isFalse);
    expect(
      const Memory().statement('Запомни, что моя мама — Оля'),
      'моя мама — Оля',
    );
    expect(
      const Memory(facts: ['Я работаю в школе'])
          .remember('Я работаю в банке')
          .facts,
      ['Я работаю в банке'],
    );
  });
  test('New commands validate and preserve messenger text', () {
    for (final s in [
      'Найди наушники',
      'Найди на фото отпуск',
      'Найди в файлах отчёт',
      'Перенеси на завтра',
      'Потише',
      'Отмени последнее действие',
      'Напиши в Telegram Мама: Буду в 10!',
    ]) {
      final v = quickCommand(s)!;
      expect(valid(v.$1, v.$2), isTrue, reason: s);
    }
    expect(
      quickCommand('Напиши в Telegram Мама: Буду в 10!')!.$2['text'],
      'Буду в 10!',
    );
    expect(quickCommand('не отправь в WhatsApp Папа: привет'), isNull);
  });
}
