import 'package:flutter_test/flutter_test.dart';
import 'package:jarvis/message_text.dart';
import 'package:flutter/widgets.dart';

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
  const cases = {
    '-1...0 С': 'от минус одного до нуля градусов Цельсия',
    '−1…0 °C': 'от минус одного до нуля градусов Цельсия',
    '-5 – -2°C': 'от минус пяти до минус двух градусов Цельсия',
    'от -3 до +5 °С': 'от минус трёх до плюс пяти градусов Цельсия',
    'Погода *+21°C*.': 'Погода плюс двадцать один градус Цельсия.',
    'Ветер 21 км/ч': 'Ветер двадцать один километр в час',
    '12–24 км/ч': 'от двенадцати до двадцати четырёх километров в час',
    '2 м/с': 'два метра в секунду',
    '4,5 км': 'четыре целых пять десятых километра',
    '11%': 'одиннадцать процентов',
    '31 мин': 'тридцать одна минута',
    '12:30, 01.01.2027, API_v3_name': '12:30, 01.01.2027, API_v3_name',
    '2026-12-30: -2…+3 °C':
        '30 декабря: от минус двух до плюс трёх градусов Цельсия',
    '760 мм рт. ст.': '760 миллиметров ртутного столба',
  };
  for (final e in cases.entries) {
    test('Speech: ${e.key}', () => expect(spokenText(e.key), e.value));
  }
}
