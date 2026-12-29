import 'package:material_ui/material_ui.dart';

// Parse complete pairs only. Literals, including URLs and identifiers, stay intact.
final _inline = RegExp(
  r'(?<![\p{L}\p{N}_])(```|`|\*\*|__|~~|\*|_|~)(?!\s)(.+?)(?<!\s)\1(?![\p{L}\p{N}_])',
  unicode: true,
  dotAll: true,
);

TextSpan markup(String raw, [int depth = 0]) {
  if (depth > 5 || !raw.contains(RegExp(r'[*_`~]'))) return TextSpan(text: raw);
  final parts = <TextSpan>[];
  int pos = 0;
  for (final m in _inline.allMatches(raw)) {
    if (m.start > pos) parts.add(TextSpan(text: raw.substring(pos, m.start)));
    final mark = m[1]!, value = m[2]!;
    final code = mark.startsWith('`');
    final style = switch (mark) {
      '*' || '**' => const TextStyle(fontWeight: FontWeight.w700),
      '_' || '__' => const TextStyle(fontStyle: FontStyle.italic),
      '~' || '~~' => const TextStyle(decoration: TextDecoration.lineThrough),
      _ => const TextStyle(fontFamily: 'monospace', letterSpacing: 0),
    };
    parts.add(
      TextSpan(
        style: style,
        children: [code ? TextSpan(text: value) : markup(value, depth + 1)],
      ),
    );
    pos = m.end;
  }
  if (pos == 0) return TextSpan(text: raw);
  if (pos < raw.length) parts.add(TextSpan(text: raw.substring(pos)));
  return TextSpan(children: parts);
}

Widget messageText(
  String source, {
  required TextStyle style,
  bool selectable = false,
}) {
  final parsed = markup(source);
  if (parsed.children == null) {
    return selectable
        ? SelectableText(source, style: style)
        : Text(source, style: style);
  }
  return selectable
      ? SelectableText.rich(parsed, style: style)
      : Text.rich(parsed, style: style);
}

const _ones = [
  [
    'ноль',
    'один',
    'два',
    'три',
    'четыре',
    'пять',
    'шесть',
    'семь',
    'восемь',
    'девять',
    'десять',
    'одиннадцать',
    'двенадцать',
    'тринадцать',
    'четырнадцать',
    'пятнадцать',
    'шестнадцать',
    'семнадцать',
    'восемнадцать',
    'девятнадцать',
  ],
  [
    'нуля',
    'одного',
    'двух',
    'трёх',
    'четырёх',
    'пяти',
    'шести',
    'семи',
    'восьми',
    'девяти',
    'десяти',
    'одиннадцати',
    'двенадцати',
    'тринадцати',
    'четырнадцати',
    'пятнадцати',
    'шестнадцати',
    'семнадцати',
    'восемнадцати',
    'девятнадцати',
  ],
];
const _tens = [
  [
    '',
    '',
    'двадцать',
    'тридцать',
    'сорок',
    'пятьдесят',
    'шестьдесят',
    'семьдесят',
    'восемьдесят',
    'девяносто',
  ],
  [
    '',
    '',
    'двадцати',
    'тридцати',
    'сорока',
    'пятидесяти',
    'шестидесяти',
    'семидесяти',
    'восьмидесяти',
    'девяноста',
  ],
];
const _hundreds = [
  [
    '',
    'сто',
    'двести',
    'триста',
    'четыреста',
    'пятьсот',
    'шестьсот',
    'семьсот',
    'восемьсот',
    'девятьсот',
  ],
  [
    '',
    'ста',
    'двухсот',
    'трёхсот',
    'четырёхсот',
    'пятисот',
    'шестисот',
    'семисот',
    'восьмисот',
    'девятисот',
  ],
];
int _form(int n) => n % 100 >= 11 && n % 100 <= 14
    ? 2
    : n % 10 == 1
    ? 0
    : n % 10 >= 2 && n % 10 <= 4
    ? 1
    : 2;
String _int(int n, bool gen, {bool feminine = false}) {
  if (n >= 1000) return n.toString();
  final c = gen ? 1 : 0;
  final low = n % 100 < 20 ? n % 100 : n % 10;
  return [
    if (n >= 100) _hundreds[c][n ~/ 100],
    if (n % 100 >= 20) _tens[c][(n % 100) ~/ 10],
    if (n == 0 || low != 0)
      if (feminine && low == 1)
        gen ? 'одной' : 'одна'
      else if (feminine && low == 2 && !gen)
        'две'
      else
        _ones[c][low],
  ].join(' ');
}

String _say(String value, bool gen, {bool feminine = false}) {
  final p = value.replaceAll(RegExp(r'[+−-]'), '').split(RegExp('[,.]'));
  final n = int.parse(p.first);
  final sign = value.startsWith('+')
      ? 'плюс '
      : value.startsWith(RegExp('[−-]'))
      ? 'минус '
      : '';
  if (p.length == 1 || int.parse(p.last) == 0) {
    return sign + _int(n, gen, feminine: feminine);
  }
  final unit = p.last.length == 1
      ? 'десят'
      : p.last.length == 2
      ? 'сот'
      : 'тысячн';
  final f = int.parse(p.last);
  String ending(int v) => _form(v) == 0 ? (gen ? 'ой' : 'ая') : 'ых';
  return '$sign${_int(n, gen, feminine: true)} цел${ending(n)} ${_int(f, gen, feminine: true)} $unit${ending(f)}';
}

// Nominative singular, genitive singular, genitive plural, optional suffix.
const _units = <String, List<String>>{
  '°c': ['градус', 'градуса', 'градусов', ' Цельсия'],
  '°f': ['градус', 'градуса', 'градусов', ' Фаренгейта'],
  '°': ['градус', 'градуса', 'градусов', ''],
  'км/ч': ['километр', 'километра', 'километров', ' в час'],
  'м/с': ['метр', 'метра', 'метров', ' в секунду'],
  'м/мин': ['метр', 'метра', 'метров', ' в минуту'],
  'км/с': ['километр', 'километра', 'километров', ' в секунду'],
  'квт': ['киловатт', 'киловатта', 'киловатт', ''],
  'гц': ['герц', 'герца', 'герц', ''],
  'л': ['литр', 'литра', 'литров', ''],
  'км': ['километр', 'километра', 'километров', ''],
  'см': ['сантиметр', 'сантиметра', 'сантиметров', ''],
  'м': ['метр', 'метра', 'метров', ''],
  'мм': ['миллиметр', 'миллиметра', 'миллиметров', ''],
  'кг': ['килограмм', 'килограмма', 'килограммов', ''],
  'мг': ['миллиграмм', 'миллиграмма', 'миллиграммов', ''],
  'мл': ['миллилитр', 'миллилитра', 'миллилитров', ''],
  'мин': ['минута', 'минуты', 'минут', ''],
  'сек': ['секунда', 'секунды', 'секунд', ''],
  'ч': ['час', 'часа', 'часов', ''],
  'гб': ['гигабайт', 'гигабайта', 'гигабайтов', ''],
  'мб': ['мегабайт', 'мегабайта', 'мегабайтов', ''],
  'мбит/с': ['мегабит', 'мегабита', 'мегабит', ' в секунду'],
  '₽': ['рубль', 'рубля', 'рублей', ''],
  '%': ['процент', 'процента', 'процентов', ''],
};
const _number = r'[+−-]?\d{1,8}(?:[.,]\d{1,3})?';
const _unit =
    r'°\s*[сcf]|℃|℉|°|[сc]|км\s*/\s*ч|km/h|м/мин|км/с|квт|гц|л|мбит/с|м\s*/\s*с|m/s|км|мм(?!\s*рт)|см|мг|мл|мин|сек|мб|гб|кг|ч|м|%|₽';
final _measure = RegExp(
  r'(?<![\p{L}\d.,:/-])(?:((?:от|до))\s+)?(?:(' +
      _number +
      r')\s*(?:°\s*[сcf]?|℃|℉)?\s*(?:\.{2,3}|…|–|—|-|до)\s*)?(' +
      _number +
      r')\s*(' +
      _unit +
      r')(?![\p{L}\d/])',
  unicode: true,
  caseSensitive: false,
);
String spokenText(String raw) {
  final plain = markup(raw).toPlainText().replaceAllMapped(
    RegExp(r'(?<!\d)(\d{4})-(\d{2})-(\d{2})(?=:\s*[+−\d-])'),
    (m) {
      final month = int.parse(m[2]!), day = int.parse(m[3]!);
      if (month < 1 || month > 12 || day < 1 || day > 31) return m[0]!;
      const months = [
        'января',
        'февраля',
        'марта',
        'апреля',
        'мая',
        'июня',
        'июля',
        'августа',
        'сентября',
        'октября',
        'ноября',
        'декабря',
      ];
      return '$day ${months[month - 1]}';
    },
  );
  return plain
      .replaceAllMapped(_measure, (m) {
        final a = m[2], b = m[3]!, pre = m[1]?.toLowerCase();
        final key = m[4]!.toLowerCase().replaceAll(RegExp(r'\s'), '');
        final unit = switch (key) {
          '℃' || '°с' || 'c' => '°c',
          'с' =>
            m[4] == 'С' || a != null || b.startsWith(RegExp('[+−-]'))
                ? '°c'
                : 'сек',
          '℉' => '°f',
          'km/h' => 'км/ч',
          'm/s' => 'м/с',
          _ => key,
        };
        final u = _units[unit]!;
        final parts = b.split(RegExp('[.,]'));
        final gen = a != null || pre != null;
        final singular = _form(
          int.parse(parts.first.replaceFirst('−', '-')).abs(),
        );
        final form = parts.length > 1 && int.parse(parts.last) != 0
            ? 1
            : gen
            ? (singular == 0 ? 1 : 2)
            : singular;
        final female = unit == 'мин' || unit == 'сек';
        final prefix = a != null
            ? 'от ${_say(a, true, feminine: female)} до '
            : pre != null
            ? '$pre '
            : '';
        return '$prefix${_say(b, gen, feminine: female)} ${u[form]}${u[3]}';
      })
      .replaceAll(
        RegExp(r'км\s*/\s*ч(?![а-я])', caseSensitive: false),
        'километров в час',
      )
      .replaceAll(
        RegExp(r'м/с(?![а-я])', caseSensitive: false),
        'метров в секунду',
      )
      .replaceAll(
        RegExp(r'мм\s*рт\.\s*ст\.', caseSensitive: false),
        'миллиметров ртутного столба',
      )
      .replaceAll(RegExp(r'\bGPS\b'), 'джи пи эс')
      .replaceAll(RegExp(r'\bWi-Fi\b', caseSensitive: false), 'вай-фай')
      .trim();
}
