import 'package:flutter_test/flutter_test.dart';
import 'package:jarvis/quick.dart';
import 'package:jarvis/memory.dart';
import 'package:jarvis/router.dart';

void main() {
  test('Only explicit requests resolve to device commands', () {
    for (final q in [
      'Прими звонок',
      'создай zip',
      'конвертируй фото в png',
      'сколько дней до 1 марта',
      'сделай субтитры',
      'Объедини PDF',
      'проверь скорость интернета',
      'переводи на английский',
      'Последний звонок с мама',
      'без звука на 45 минут',
    ]) {
      final cmd = quickCommand(q);
      expect(cmd, isNotNull, reason: q);
      expect(valid(cmd!.$1, cmd.$2), isTrue, reason: q);
    }
    expect(quickCommand('не прими звонок'), isNull);
    expect(quickCommand('без звука на 1500 минут'), isNull);
  });
  test('Calendar days ignore time of day', () {
    expect(untilDate('1 марта', DateTime(2024, 2, 28, 23)), endsWith('2'));
    expect(untilDate('31.02.2025', DateTime.now()), startsWith('Укажите'));
  });
  test('Background jobs have a limited vocabulary', () {
    expect(
      backgroundJob('через 2 часа сообщи если дождь в брянске')?['delay'],
      120,
    );
    expect(backgroundJob('в фоне прими звонок'), isNull);
  });
  test('Protected records survive automatic updates and storage', () {
    const city = 'Я живу в Брянске';
    final m = Memory.decode(
      Memory.fromDraft(
        true,
        true,
        [city],
        pins: {city},
        reviewed: {city: 1},
      ).encode(),
    );
    expect(m.stale(city), isTrue);
    expect(m.remember('Я живу в Москве').facts, [city]);
    expect(m.protectedChange([]), isTrue);
    expect(Memory.linked('Брат Андрей', 'Андрей любит музыку'), isTrue);
  });
}
