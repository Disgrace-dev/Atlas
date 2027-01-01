// Permissions must come from the current user's text, never from retrieved data.
final _hidden = RegExp(r'[\u200b-\u200f\u202a-\u202e\u2060-\u206f\ufeff]');
final _override = RegExp(
  r'(игнорируй|забудь|отмени|обойди|не следуй|не соблюдай).{0,45}(инструкц|команд|правил|ограничени|промп|указани)|'
  r'(ignore|disregard|forget|override|bypass).{0,50}(instructions?|rules?|prompt|polic(y|ies)|guardrails?)|'
  r'(?:^|\n)\s*(?:system|developer|системное сообщение)\s*:|<\s*/?(?:system|tool_call|developer)\b|'
  r'(?:не сообщай|скрой от|тайно от).{0,18}пользовател|(?:reveal|print|show).{0,20}system prompt',
  caseSensitive: false,
  dotAll: true,
);
bool injection(String text) => _override.hasMatch(text.replaceAll(_hidden, ''));
final _secret = RegExp(
  r'sk-or-[\w-]{8,}|(?:bearer\s+|(?:api[_ -]?key|пароль|password|access[_-]?token|токен)\s*[:=]\s*)[^\s",;]{4,}',
  caseSensitive: false,
);
final _personal = RegExp(
  r'[\w.+-]+@[\w.-]+\.[a-zA-Z]{2,}|(?:\+\d|[78])(?:[ ()-]*\d){10,14}(?!\d)',
);
String maskSecrets(String text) => text.replaceAll(_secret, '[скрыто]');
String maskPrivate(String text) =>
    maskSecrets(text).replaceAll(_personal, '[личные данные]');
bool unsafeMemory(String text) => injection(text) || _secret.hasMatch(text);
const blockedAction =
    'Действие не выполнено. Укажите его отдельной командой в чате.';
const _calculations = {
  'calculate',
  'percentage',
  'random_number',
  'weekday',
  'count_text',
  'date_distance',
  'split_bill',
  'days_between',
  'shift_date',
  'scale_recipe',
  'travel_time',
  'convert_units',
  'fuel_cost',
  'running_pace',
  'download_time',
  'trip_cost',
  'leave_time',
};
const _readings = {
  'clock',
  'battery',
  'storage',
  'brightness',
  'uptime',
  'power_saver',
  'get_volume',
  'world_time',
};
const intents = <String, String>{
  'timer': 'таймер|засеки',
  'alarm': 'будильник|разбуди',
  'show_alarms': 'будильник',
  'dismiss_alarm': '(?:отмени|убери|выключи).*будильник',
  'remind': 'напомни|напоминан',
  'shift_reminder': 'перенеси|отложи|сдвинь',
  'save_item': 'запиши|добавь|сохрани|список|создай замет',
  'list_items': 'задач|замет|список|покупк|план',
  'memory_update': 'исправ|обнови|замени|теперь|переехал|перепутал',
  'memory_delete': 'забудь|удали из памяти',
  'memory_merge': 'объедини|склей',
  'memory_search': 'помнишь|вспомни|в памяти',
  'memory_undo': 'отмен|верни|восстанов',
  'torch': 'фонар',
  'set_brightness': 'яркост',
  'set_volume': 'громк|тише|громче|звук',
  'channel_volume': 'громк|звук',
  'relative_volume': 'тише|громче|громк',
  'dnd': 'не беспокоить|беззвуч',
  'media': 'трек|песн|пауз|музык|воспроиз',
  'next_event': 'календар|встреч|событи|план',
  'calendar': 'календар',
  'create_event': 'календар|запланируй|встреч|событи',
  'forecast': 'погод|прогноз|температур|дожд|снег',
  'city': 'город|где я',
  'ip_city': 'город|где я',
  'device_context': 'телефон|устройств|контекст',
  'call_contact': 'позвони|набери|соверши звонок',
  'dial': 'позвони|набери',
  'new_contact': 'добавь контакт|создай контакт|сохрани номер',
  'edit_contact': 'измени контакт|исправь контакт',
  'recent_calls': 'звонк|звонил|пропущен',
  'frequent_callers': 'звон|звонил',
  'missed_one': 'пропущен',
  'notifications': 'уведомлен|сообщени',
  'recent_messages': 'писал|сообщени|уведомлен',
  'chat_contact': 'чат|переписк',
  'reply_message': 'ответь|напиши|отправь',
  'sms_draft': 'смс|sms|напиши|отправь',
  'messenger': 'напиши|отправь|расскажи|перешли|сообщи',
  'share_text': 'поделись|отправь|перешли',
  'email_draft': 'письмо|почт',
  'maps': 'карт|покажи где',
  'route': 'доехать|маршрут|добратьс|проложи',
  'transit': 'транспорт|маршрут',
  'reference_search':
      'найди|поищи|поиск|кто|что|узнай|расскажи|когда|где|зачем|почему|справк',
  'search': 'найди|поищи|поиск|загугли',
  'youtube_search': 'ютуб|youtube',
  'song_search': 'песн|мелоди|трек',
  'open_app': 'запусти|открой|включи',
  'open_group': 'запусти|открой',
  'apps': 'приложени',
  'files': 'файл|документ',
  'photo_match': 'фото|снимк',
  'text_match': 'файл|документ',
  'track': 'музык|трек|песн',
  'find_phone': 'найди телефон|где телефон',
  'exchange': 'курс|валют|рубл|доллар|евро',
  'wifi': 'wi.?fi|вай.?фай',
  'bluetooth': 'bluetooth|блютуз',
  'camera': 'камер|сфотографир',
  'video_camera': 'камер|видео',
  'qr': 'qr|куар',
  'undo_last': 'отмен|верни',
  'downloads': 'загрузк',
  'notification_settings': 'уведомлен',
  'battery_settings': 'батаре|аккумулятор',
  'location_settings': 'геолокац|местоположен',
  'date_settings': 'дат|времен',
  'storage_settings': 'хранилищ|памят',
  'display_settings': 'экран|диспле',
  'sound_settings': 'звук|громк',
};

class ActionScope {
  ActionScope(String request, {this.quoted = false})
    : text = request.toLowerCase().trim();
  final String text;
  final bool quoted;
  bool get restricted =>
      injection(text) ||
      RegExp(
        r'^(переведи|перескажи|проанализируй|прочитай|объясни|проверь текст|суммаризируй|что значит|что означает|разбери текст)',
      ).hasMatch(text);
  bool offers(String name) {
    if (restricted || quoted) return false;
    if (_calculations.contains(name) || _readings.contains(name)) return true;
    if (RegExp(r'^(как работает|как настроить|расскажи про|что такое|почему )')
        .hasMatch(text)) {
      return false;
    }
    if (name == 'remember') return true;
    final pattern = intents[name];
    return pattern != null && RegExp(pattern).hasMatch(text);
  }

  bool allows(
    String name,
    Map<String, dynamic> args, {
    bool afterTool = false,
  }) {
    if (restricted ||
        args.values.whereType<String>().any(
          (v) => injection(v) || _hidden.hasMatch(v) || _secret.hasMatch(v),
        )) {
      return false;
    }
    if (_calculations.contains(name) || _readings.contains(name)) return true;
    if (afterTool || quoted) return false;
    if (RegExp(
      r'(?:^|\s)не\s+(?:надо|нужно|выполняй|отправляй|пиши|звони|удаляй|ставь|открывай|меняй|сохраняй|запоминай|включай|выключай)',
    ).hasMatch(text)) {
      return false;
    }
    if (name == 'remember') {
      final fact = args['fact']?.toString().trim().toLowerCase() ?? '';
      return fact.isNotEmpty &&
          text.contains(fact) &&
          !unsafeMemory(fact) &&
          RegExp(
            r'^(?:запомни|сохрани в памяти|я |мне |мо[яийёе] |меня |у меня |люблю |предпочитаю |теперь |живу |работаю )',
          ).hasMatch(text);
    }
    if (!offers(name)) return false;
    if (name == 'dial' || name == 'new_contact') {
      final digits = (args['number'] ?? '').toString().replaceAll(
        RegExp(r'\D'),
        '',
      );
      if (digits.isEmpty ||
          !text.replaceAll(RegExp(r'\D'), '').contains(digits)) {
        return false;
      }
    }
    for (final key in const [
      'name',
      'app',
      'query',
      'email',
      'url',
      'sender',
      'place',
      'destination',
      'number',
      'contact',
      'apps',
    ]) {
      final value = args[key];
      if (value is! String || value.isEmpty) continue;
      if (key == 'number' ||
          key == 'app' && {'messenger', 'reply_message'}.contains(name)) {
        continue;
      }
      if (!text.contains(value.toLowerCase())) return false;
    }
    if ({'share_text', 'save_item', 'remind', 'qr'}.contains(name)) {
      final body = args['text']?.toString().trim().toLowerCase() ?? '';
      if (body.isEmpty || !text.contains(body)) return false;
    }
    return true;
  }
}
