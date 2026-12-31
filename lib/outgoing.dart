// An explicit local command is the only source of permission to send verbatim.
typedef Command = (String, Map<String, dynamic>);
const sendTools = {'sms_draft', 'messenger', 'reply_message'};

class Delivery {
  const Delivery(this.app, this.person, this.body, {this.compose = false});
  final String app, person, body;
  final bool compose;
  String get method => app == 'SMS'
      ? 'sms_draft'
      : app == 'Ответ'
      ? 'reply_message'
      : 'messenger';
  Command get command => (
    method,
    {
      if (method == 'messenger') 'app': app,
      if (method == 'sms_draft') 'number': person else 'sender': person,
      'text': body,
    },
  );
  factory Delivery.fromTool(String name, Map<String, dynamic> a) => Delivery(
    name == 'sms_draft'
        ? 'SMS'
        : name == 'reply_message'
        ? 'Ответ'
        : a['app'],
    a['sender'] ?? a['number'],
    a['text'],
  );
  bool same(Command other) =>
      method == other.$1 &&
      command.$2.entries.every((e) => other.$2[e.key] == e.value);
}

const _app =
    r'(?:telegram|телеграм(?:м)?(?:е|у)?|телегу|телеге|тг|whatsapp|ватсап(?:е|у)?|ватсапп|вацап(?:е)?|вотсап|вк|vk|макс(?:е)?|max|смс|sms)';
bool requestsDelivery(String text) =>
    RegExp(
      r'(^|[^а-яё])(?:напиши(?:те)?|отправ(?:ь|ить|ьте|ляй)|скинь|отошли|пошли|передай|сообщи|расскажи|ответь|поздравь|составь|скажи|объясни|придумай|написать|ответить|отослать)(?![а-яё])',
      caseSensitive: false,
    ).hasMatch(text) &&
    !RegExp(
      r'\bне\s+(?:пиши|отправ|надо)|(?:^|\s)не\s+(?:пиши|отправ|надо)',
      caseSensitive: false,
    ).hasMatch(text);
final _start = RegExp(
  r'^(?:(?:атлас|пожалуйста)[, ]+)?(напиши|отправь|скинь|отошли|пошли|передай|ответь|скажи|расскажи|объясни|сообщи|составь|придумай|поздравь)\s+(?:сообщение\s+)?',
  caseSensitive: false,
);
final _first = RegExp(
  '^(?:(?:в|через|по) +)?($_app)(?: +|: *)',
  caseSensitive: false,
);
final _after = RegExp(
  r'^(.{1,60}?)\s+(?:в\s+|через\s+|по\s+)?(' + _app + r')(?=\s|[:,]|$)',
  caseSensitive: false,
);
final _literal = RegExp(r'^([^\n:]{1,60}?)\s*:\s*([\s\S]+)$');
final _quoted = RegExp(r'^(.{1,60}?)\s*[, ]\s*[«"](.+)[»"]$');
final _instruction = RegExp(
  r'^(?:сам(?:а)?|от себя|своими словами|что (?:ты|сам|хочешь|захочешь|считаешь|угодно|мы обсуждали)|любой|на сво[йё]|по своему|в двух словах|сочини|приветствие|поздравление|пожелание|сообщение от себя|как (?:ты )?считаешь|о ч[её]м (?:мы|наш)|про наш|расскажи|напиши|придумай|составь|поздравь|объясни|извинись|пожелай|кратко|что-нибудь|что нибудь|любой текст|содержание|перескажи|итоги|резюме)(?:\s|[,.!?]|$)',
  caseSensitive: false,
);
String _channel(String v) => switch (v.toLowerCase()) {
  'вк' || 'vk' => 'VK',
  'макс' || 'максе' || 'max' => 'MAX',
  _ => switch (v.toLowerCase()[0]) {
    'т' || 't' => 'Telegram',
    's' || 'с' => 'SMS',
    _ => 'WhatsApp',
  },
};

Delivery? delivery(String raw, {Delivery? previous, bool choose = false}) {
  final text = raw.trim().replaceFirst(
    RegExp(
      r'^(?:атлас[, ]+)?(?:можешь|можно|прошу|попробуй)\s+(?:пожалуйста\s+)?(написать|отправить|ответить|отослать)\s+',
      caseSensitive: false,
    ),
    'составь ',
  );
  final verb = _start.firstMatch(text);
  if (verb == null) return null;
  var tail = text.substring(verb.end).trim();
  final action = verb[1]!.toLowerCase();
  var person = '', body = '', app = '';
  bool quoted = false, verbatim = false;
  final first = _first.firstMatch(tail);
  if (first != null) {
    app = _channel(first[1]!);
    tail = tail.substring(first.end);
  }
  tail = tail.replaceFirst(
    RegExp(
      r'^(?:контакту|на номер|по номеру|на(?=\s+\+?\d)|сообщение)\s+',
      caseSensitive: false,
    ),
    '',
  );
  final after = app.isEmpty ? _after.firstMatch(tail) : null;
  if (after != null && !after[1]!.contains(RegExp('[:,]'))) {
    person = after[1]!.trim();
    app = _channel(after[2]!);
    final rest = tail.substring(after.end).trim();
    quoted =
        rest.startsWith(':') || rest.startsWith('«') || rest.startsWith('"');
    body = rest.replaceFirst(RegExp(r'^[:,]\s*'), '');
  } else {
    final literal = _quoted.firstMatch(tail) ?? _literal.firstMatch(tail);
    verbatim = _quoted.hasMatch(tail);
    if (literal != null &&
        (!RegExp(r'\d$').hasMatch(literal[1]!) ||
            RegExp(r'^\+?[\d ()-]+$').hasMatch(literal[1]!))) {
      person = literal[1]!.trim();
      body = literal[2]!.trim();
      quoted = true;
    } else {
      final split = RegExp(r'^(\+?\d[\d ()-]{5,}\d|[^\s,:]+)[,\s]+([\s\S]+)$')
          .firstMatch(tail);
      if (split == null) return null;
      person = split[1]!;
      body = split[2]!.trim();
    }
  }
  if (person.isEmpty || body.isEmpty || person.length > 60) return null;
  if (RegExp(r'^(ему|ей|им|туда)$', caseSensitive: false).hasMatch(person)) {
    if (previous == null) return null;
    person = previous.person;
    if (app.isEmpty) app = previous.app;
  }
  if (app.isEmpty && action == 'ответь') app = 'Ответ';
  if (app.isEmpty &&
      previous != null &&
      previous.person.toLowerCase() == person.toLowerCase()) {
    app = previous.app;
  }
  if (app.isEmpty &&
      (!choose ||
          !RegExp(
                r'^(?:[а-яё]{3,}(?:ю|у|е)|маме|папе|мужу|жене|брату|сестре|бабушке|дедушке|\+?\d[\d ()-]+)$',
                caseSensitive: false,
              ).hasMatch(person) &&
              !quoted &&
              !{'передай', 'отправь'}.contains(action))) {
    return null;
  }
  if (RegExp(r'^["«].+[»"]$', dotAll: true).hasMatch(body)) {
    body = body.substring(1, body.length - 1);
    quoted = true;
    verbatim = true;
  }
  final authored =
      !verbatim &&
      (_instruction.hasMatch(body) ||
          !{
            'напиши',
            'отправь',
            'пошли',
            'скинь',
            'отошли',
            'передай',
            'ответь',
            'сообщи',
            'скажи',
          }.contains(action));
  if (!authored && !quoted && body.toLowerCase().startsWith('что ')) {
    body = body.substring(4);
  }
  if (RegExp(r'^\+?[\d ()-]+$').hasMatch(person)) {
    person = person.replaceAll(RegExp(r'[ ()-]'), '');
  }
  if (body.isEmpty ||
      body.length > 1200 ||
      RegExp(
        r'^(мне|нам|текст|письмо|программу|историю|сказку|песню|статью|сообщение|что|как|о|в|через|на)$',
        caseSensitive: false,
      ).hasMatch(person)) {
    return null;
  }
  return Delivery(app, person, body, compose: authored);
}
