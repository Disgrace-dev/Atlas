part of 'message_text.dart';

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
  if (n >= 1000) {
    final millions = n >= 1000000,
        base = millions ? 1000000 : 1000,
        top = n ~/ base;
    final forms = millions
        ? ['миллион', 'миллиона', 'миллионов']
        : ['тысяча', 'тысячи', 'тысяч'];
    final form = _form(top);
    return [
      if (top != 1 || millions) _int(top, gen, feminine: !millions),
      forms[gen ? (form == 0 ? 1 : 2) : form],
      if (n % base != 0) _int(n % base, gen, feminine: feminine),
    ].join(' ');
  }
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
  if (n > 0 && int.parse(p.last) * 2 == [1, 10, 100, 1000][p.last.length]) {
    return '$sign${_int(n, gen, feminine: feminine)} с половиной';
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
  '€': ['евро', 'евро', 'евро', ''],
  r'$': ['доллар', 'доллара', 'долларов', ''],
  '£': ['фунт', 'фунта', 'фунтов', ' стерлингов'],
  'вт': ['ватт', 'ватта', 'ватт', ''],
  'в': ['вольт', 'вольта', 'вольт', ''],
  'мгц': ['мегагерц', 'мегагерца', 'мегагерц', ''],
  'ггц': ['гигагерц', 'гигагерца', 'гигагерц', ''],
  'тб': ['терабайт', 'терабайта', 'терабайтов', ''],
  'ма·ч': ['миллиампер-час', 'миллиампер-часа', 'миллиампер-часов', ''],
  '₽': ['рубль', 'рубля', 'рублей', ''],
  '%': ['процент', 'процента', 'процентов', ''],
};
const _number = r'[+−-]?\d{1,8}(?:[.,]\d{1,3})?';
const _unit =
    r'°\s*[сcf]|℃|℉|°|[сc]|км\s*/\s*ч|km/h|м/мин|км/с|квт|гц|л|мбит/с|м\s*/\s*с|m/s|км|мм(?!\s*рт)|см|мг|мл|мин|сек|мб|гб|кг|час(?:а|ов)?|ч|м|%|₽|€|\$|£|вт|мгц|ггц|тб|ма·ч';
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
String _measures(String plain) {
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
          'час' || 'часа' || 'часов' => 'ч',
          'km/h' => 'км/ч',
          'm/s' => 'м/с',
          _ => key,
        };
        final u = _units[unit];
        if (u == null) return m[0]!;
        final parts = b.split(RegExp('[.,]'));
        final gen = a != null || pre != null;
        final singular = _form(
          int.parse(parts.first.replaceFirst('−', '-')).abs(),
        );
        final form =
            parts.length > 1 &&
                int.parse(parts.last) != 0 &&
                !(int.parse(parts.first.replaceFirst('−', '-')) != 0 &&
                    int.parse(parts.last) * 2 ==
                        [1, 10, 100, 1000][parts.last.length])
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
      .trim();
}

const _months = [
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
const _ordinal = [
  '',
  'перв',
  'втор',
  'треть',
  'четвёрт',
  'пят',
  'шест',
  'седьм',
  'восьм',
  'девят',
  'десят',
  'одиннадцат',
  'двенадцат',
  'тринадцат',
  'четырнадцат',
  'пятнадцат',
  'шестнадцат',
  'семнадцат',
  'восемнадцат',
  'девятнадцат',
  'двадцат',
  'тридцат',
  'сороков',
  'пятидесят',
  'шестидесят',
  'семидесят',
  'восьмидесят',
  'девяност',
];
String _order(int n, bool year) {
  final last = n % 100;
  if (last == 0) {
    if (n == 2000) return 'двухтысячного';
    if (n == 1900) return 'тысяча девятисотого';
    return '$n-го';
  }
  final suffix = last < 20 || last % 10 == 0 ? last : last % 10;
  final stem = _ordinal[suffix < 20 ? suffix : 18 + suffix ~/ 10];
  return [
    if (n > suffix) _int(n - suffix, false),
    stem + (suffix == 3 ? (year ? 'его' : 'е') : (year ? 'ого' : 'ое')),
  ].join(' ');
}

final _dates = RegExp(
  r'(?<![\d.])(?:(\d{1,2})\.(\d{1,2})\.(\d{4})|(\d{4})-(\d\d)-(\d\d))(?!\d)(?:\s+г\.(?!\p{L}))?',
  unicode: true,
);
String _date(Match m) {
  final day = int.parse(m[1] ?? m[6]!),
      month = int.parse(m[2] ?? m[5]!),
      year = int.parse(m[3] ?? m[4]!);
  if (month < 1 ||
      month > 12 ||
      day < 1 ||
      day > DateTime.utc(year, month + 1, 0).day ||
      year < 1) {
    return m[0]!;
  }
  if (m[4] != null &&
      m.input.substring(m.end).startsWith(RegExp(r':\s*[+−\d-]'))) {
    return '$day ${_months[month - 1]}';
  }
  return '${_order(day, false)} ${_months[month - 1]} ${_order(year, true)} года';
}

final _clock = RegExp(
  r'(?<![\d:])([01]?\d|2[0-3]):([0-5]\d)(?::([0-5]\d))?(?![\d:])',
);
String _time(Match m) {
  final h = int.parse(m[1]!), min = int.parse(m[2]!);
  String pair(int n) => n == 0
      ? 'ноль ноль'
      : n < 10
      ? 'ноль ${_int(n, false)}'
      : _int(n, false);
  if (m[3] != null) return _measures('$h ч $min мин ${int.parse(m[3]!)} сек');
  if (min == 0) return _measures('$h ч');
  return '${_int(h, false)} ${pair(min)}';
}

const _operators = {
  '−': 'минус',
  '-': 'минус',
  '+': 'плюс',
  '×': 'умножить на',
  '*': 'умножить на',
  '÷': 'разделить на',
  '/': 'разделить на',
  '=': 'равно',
  '≠': 'не равно',
  '≤': 'меньше или равно',
  '≥': 'больше или равно',
  '≈': 'приблизительно',
  '∞': 'бесконечность',
  '>': 'больше',
  '<': 'меньше',
  '±': 'плюс-минус',
  'π': 'пи',
  '²': 'в квадрате',
  '³': 'в кубе',
  '√': 'квадратный корень из',
};
final _math = RegExp(
  r'(?<![\p{L}\d.,:/])(?:√\s*)?[+−-]?\d{1,8}(?:[.,]\d{1,3})?[²³]?(?:\s*(?:[+×*÷/=≠≥≤≈<>−]|\s-\s)\s*(?:√\s*)?[+−-]?\d{1,8}(?:[.,]\d{1,3})?[²³]?)*(?![\p{L}\d])',
  unicode: true,
);
final _tokens = RegExp(r'\d+(?:[.,]\d+)?|[^\s]');
String _formula(Match m) {
  final expr = m[0]!;
  if (!expr.contains(RegExp(r'[√²³+×*÷/=≠≥≤≈<>−-]'))) return expr;
  if (RegExp('^$_number\$').hasMatch(expr)) return expr;
  if (RegExp(r'^\d{3,5}\s*×\s*\d{3,5}$').hasMatch(expr)) {
    return expr.split('×').map((v) => _say(v.trim(), false)).join(' на ');
  }
  final fraction = RegExp(r'^(\d{1,3})/([2-9])$').firstMatch(expr);
  if (fraction != null) {
    final a = int.parse(fraction[1]!), b = int.parse(fraction[2]!);
    final one = _form(a) == 0;
    return '${_int(a, false, feminine: true)} ${_ordinal[b]}${b == 3 ? (one ? "я" : "их") : (one ? "ая" : "ых")}';
  }
  var root = false;
  return _tokens
      .allMatches(expr)
      .map((token) {
        final v = token[0]!;
        if (_operators.containsKey(v)) {
          if (v == '√') root = true;
          return _operators[v]!;
        }
        final word = _say(v, root);
        root = false;
        return word;
      })
      .join(' ');
}

final _names = <String, String>{
  'Bluetooth': 'блютус',
  'Wi-Fi': 'вай-фай',
  'USB': 'ю эс би',
  'GPS': 'джи пи эс',
  'CPU': 'си пи ю',
  'GPU': 'джи пи ю',
  'SSD': 'эс эс ди',
  'RAM': 'рэм',
  'API': 'эй пи ай',
  'NFC': 'эн эф си',
  'PDF': 'пи ди эф',
  'AI': 'эй ай',
  'ИИ': 'искусственный интеллект',
  'H₂O': 'аш два о',
  'H2O': 'аш два о',
  'CO₂': 'цэ о два',
  'CO2': 'цэ о два',
  'O₂': 'о два',
  'NaCl': 'хлорид натрия',
  '½': 'одна вторая',
  '¼': 'одна четверть',
  '¾': 'три четверти',
}.map((k, v) => MapEntry(k.toLowerCase(), v));
final _terms = RegExp(
  r'(?<![\p{L}\d_])(' +
      _names.keys.map(RegExp.escape).join('|') +
      r')(?![\p{L}\d_])',
  unicode: true,
  caseSensitive: false,
);
final _skip = RegExp(
  r'(?:https?://|www\.)[^\s]+|[\u{1F000}-\u{1FAFF}\u2600-\u27BF\uFE0F\u200D]',
  unicode: true,
  caseSensitive: false,
);
final _groups = RegExp(r'(?<!\d)\d{1,3}(?:[ \u00a0\u202f]\d{3}){1,2}(?!\d)');
final _prefix = RegExp(r'([$€£₽])\s*(' + _number + r')');
String spokenText(String raw) {
  final source = raw
      .replaceAllMapped(
        RegExp(r'\[([^\]\n]+)\]\(https?://[^)\n]+\)'),
        (m) => m[1]!,
      )
      .replaceAll(_skip, ' ');
  final plain = _Format(speech: true)
      .parse(source, 0)
      .toPlainText()
      .replaceAllMapped(_dates, _date)
      .replaceAllMapped(_clock, _time)
      .replaceAllMapped(_groups, (m) => m[0]!.replaceAll(RegExp(r'\s'), ''))
      .replaceAllMapped(_prefix, (m) => '${m[2]} ${m[1]}')
      .replaceAllMapped(_terms, (m) => _names[m[0]!.toLowerCase()] ?? m[0]!)
      .replaceAll(
        RegExp(r'(?<=\d)\s*мА[⋅·*]?ч(?!\p{L})', unicode: true),
        ' ма·ч',
      )
      .replaceAllMapped(
        RegExp(r'(?<![\d.])(\d{1,8})\s*В(?!\p{L})', unicode: true),
        (m) =>
            '${_int(int.parse(m[1]!), false)} ${_units["в"]![_form(int.parse(m[1]!))]}',
      )
      .replaceAllMapped(
        RegExp(r'^(\d{1,3})\.\s+', multiLine: true),
        (m) => '${_int(int.parse(m[1]!), false)}. ',
      );
  return _measures(plain)
      .replaceAllMapped(_math, _formula)
      .replaceAllMapped(
        RegExp(r'[≠≥≤≈∞±π√²³=]'),
        (m) => ' ${_operators[m[0]]} ',
      )
      .replaceAllMapped(
        RegExp(
          r'(?<![\p{L}\d])([+−-]?\d{1,8}(?:[.,]\d{1,3})?)(?= (?:больше|меньше|приблизительно|не равно|равно))',
          unicode: true,
        ),
        (m) => _say(m[1]!, false),
      )
      .replaceAll(RegExp(r'[ \t]+'), ' ')
      .replaceAll(RegExp(r' +(?=[,.!?])'), '')
      .trim();
}
