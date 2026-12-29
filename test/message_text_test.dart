import 'package:flutter_test/flutter_test.dart';
import 'package:jarvis/message_text.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('WhatsApp markers apply styles and leave identifiers alone', () {
    final rich = markup('*Жирный* _курсив_ ~лишнее~ ```a_b```');
    expect(rich.toPlainText(), 'Жирный курсив лишнее a_b');
    final parts = rich.children!.cast<TextSpan>();
    expect(parts[0].style!.fontWeight, FontWeight.w700);
    expect(parts[2].style!.fontStyle, FontStyle.italic);
    expect(parts[4].style!.decoration, TextDecoration.lineThrough);
    expect(parts[6].style!.fontFamily, 'monospace');
    expect(markup('**два** *ещё _один_*').toPlainText(), 'два ещё один');
    expect(
      markup('data_file_key, 2 * 4 * 3, *открыто').toPlainText(),
      'data_file_key, 2 * 4 * 3, *открыто',
    );
  });
  test('Blocks, underline, accent and spoiler speech', () {
    final rich = markup('# Прогноз\n## Ветер\n- __Сила__\n> ==Тихо==');
    expect(rich.toPlainText(), 'Прогноз\nВетер\n• Сила\n«Тихо»');
    expect(
      markup('__слово__').children!.first.style!.decoration,
      TextDecoration.underline,
    );
    expect(
      markup('==важно==').children!.first.style!.backgroundColor,
      isNotNull,
    );
  });
  testWidgets('Spoilers reveal individually on tap', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: messageText(
            '||Ответ|| и ||секрет||',
            style: const TextStyle(fontSize: 18),
            selectable: true,
          ),
        ),
      ),
    );
    final text = find.byType(Text);
    String content() => t.widget<Text>(text).textSpan!.toPlainText();
    expect(content(), isNot(contains('Ответ')));
    await t.tapAt(t.getTopLeft(text) + const Offset(18, 10));
    await t.pumpAndSettle();
    expect(content(), contains('Ответ'));
    expect(content(), isNot(contains('секрет')));
  });
  const cases = {
    '-1...0 С': 'от минус одного до нуля градусов Цельсия',
    '−1…0 °C': 'от минус одного до нуля градусов Цельсия',
    '-5 – -2°C': 'от минус пяти до минус двух градусов Цельсия',
    'от -3 до +5 °С': 'от минус трёх до плюс пяти градусов Цельсия',
    'Погода *+21°C*.': 'Погода плюс двадцать один градус Цельсия.',
    'Ветер 21 км/ч': 'Ветер двадцать один километр в час',
    '12–24 км/ч': 'от двенадцати до двадцати четырёх километров в час',
    '2 м/с': 'два метра в секунду',

    '11%': 'одиннадцать процентов',
    '31 мин': 'тридцать одна минута',
    '12:30, 01.01.2027, API_v3_name': 'двенадцать тридцать, первое января две тысячи двадцать седьмого года, API_v3_name',
    '25.12.2026': 'двадцать пятое декабря две тысячи двадцать шестого года',
    '03.03.2003': 'третье марта две тысячи третьего года',
    '31.02.2025': '31.02.2025',
    '07:05': 'семь ноль пять',
    '1 ч 5 мин': 'один час пять минут',
    '12 В': 'двенадцать вольт',
    '10:00': 'десять часов',
    '1 500 ₽': 'тысяча пятьсот рублей',
    r'$25': 'двадцать пять долларов',
    '3,5 кг': 'три с половиной килограмма',
    '4,5 км': 'четыре с половиной километра',
    '3,2 кг': 'три целых две десятых килограмма',
    '2²': 'два в квадрате',
    '√16': 'квадратный корень из шестнадцати',
    '2 × 3 = 6': 'два умножить на три равно шесть',
    '5 - 2': 'пять минус два',
    '3/4': 'три четвёртых',
    '≈ ≠ ≥ ∞': 'приблизительно не равно больше или равно бесконечность',
    '1920×1080': 'тысяча девятьсот двадцать на тысяча восемьдесят',
    'Wi-Fi Bluetooth GPS H₂O': 'вай-фай блютус джи пи эс аш два о',
    '256 ГБ, 120 Гц': 'двести пятьдесят шесть гигабайтов, сто двадцать герц',
    '5000 мАч': 'пять тысяч миллиампер-часов',
    '==Важно== ||секрет|| 😀 [источник](https://example.com)': 'Важно источник',
    '# День\n- **+8 °C**\n> __Дождь__':
        'День\nплюс восемь градусов Цельсия\nДождь',
    'См. https://example.com/a_1 😁': 'См.',
    '1 час, 22 мин, 100%': 'один час, двадцать две минуты, сто процентов',
    '2026-12-30: -2…+3 °C':
        '30 декабря: от минус двух до плюс трёх градусов Цельсия',
    '760 мм рт. ст.': '760 миллиметров ртутного столба',
  };
  for (final e in cases.entries) {
    test('Speech: ${e.key}', () => expect(spokenText(e.key), e.value));
  }
}
