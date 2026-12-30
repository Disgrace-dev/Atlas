import 'router.dart' show Json, valid;

// Only complete, single instructions may bypass the language model.
(String, Json)? quickCommand(String raw) {
  final q = raw
      .toLowerCase()
      .trim()
      .replaceFirst(RegExp(r'^(?:атлас[, ]+)?(?:пожалуйста[, ]+)?'), '')
      .replaceFirst(RegExp(r'[.!]$'), '');
  final actions = <String, (String, Json)>{
    'найди наушники': ('headphones', {}),
    'распознай песню': ('song_search', {}),
    'что за песня': ('song_search', {}),
    'подключенные устройства': ('audio_devices', {}),
    'подключённые устройства': ('audio_devices', {}),
    'выбери наушники': ('audio_output', {}),
    'сделай потише': ('relative_volume', {'direction': 'down'}),
    'потише': ('relative_volume', {'direction': 'down'}),
    'сделай погромче': ('relative_volume', {'direction': 'up'}),
    'погромче': ('relative_volume', {'direction': 'up'}),
    'отмени последнее действие': ('undo_last', {}),
    'перенеси на завтра': ('shift_reminder', {'minutes': 1440}),
    'найди телефон': ('find_phone', {}),
    'что играет': ('track', {}),
    'пропущенные звонки': ('recent_calls', {}),
    'мои приложения': ('apps', {}),
    'отключи следующий будильник': ('dismiss_alarm', {}),
    'включи фонарик': ('torch', {'state': 'on'}),
    'выключи фонарик': ('torch', {'state': 'off'}),
    'где я': ('city', {}),
    'в каком я городе': ('city', {}),
    'город по ip': ('ip_city', {}),
    'следующий трек': ('media', {'operation': 'next'}),
    'предыдущий трек': ('media', {'operation': 'previous'}),
    'пауза': ('media', {'operation': 'pause'}),
    'включи музыку': ('media', {'operation': 'play'}),
    'что мне написали': ('notifications', {}),
    'включи не беспокоить': ('dnd', {'state': 'on'}),
    'выключи не беспокоить': ('dnd', {'state': 'off'}),
    'отмени изменение памяти': ('memory_undo', {}),
    'мой список покупок': ('list_items', {'kind': 'Покупка'}),
    'покажи задачи': ('list_items', {'kind': 'Задача'}),
  };
  final normalized = q.replaceFirst(RegExp(r'\?$'), '');
  if (actions.containsKey(normalized)) return actions[normalized];
  if (q.startsWith('создай qr ') && q.length > 10 && q.length <= 190) {
    return ('qr', {'text': raw.trim().substring(10)});
  }
  final search = RegExp(
    r'^найди (?:на|в) (фото|фотографиях|файлах|документах) (.{1,180})$',
  ).firstMatch(q);
  if (search != null) {
    return (
      search[1]!.startsWith('фо') ? 'photo_match' : 'text_match',
      {'query': search[2]!},
    );
  }
  final chat = RegExp(
    r'^(?:напиши|отправь) в (telegram|телеграм|whatsapp|ватсап) ([^:]{1,60}):\s*(.{1,180})$',
    caseSensitive: false,
  ).firstMatch(raw.trim());
  if (chat != null) {
    return (
      'messenger',
      {
        'app': RegExp(r'^т|^t', caseSensitive: false).hasMatch(chat[1]!)
            ? 'Telegram'
            : 'WhatsApp',
        'sender': chat[2]!.trim(),
        'text': chat[3]!.trim(),
      },
    );
  }
  final contact = RegExp(
    r'^позвони (?:контакту )?([а-яёa-z-]+(?: [а-яёa-z-]+){0,2})$',
  ).firstMatch(q);
  if (contact != null && !contact[1]!.contains(' и ')) {
    return ('call_contact', {'name': contact[1]!});
  }
  final reminder = RegExp(
    r'^напомни (?:мне )?через (\d{1,4}) (минут[уы]?|мин|час|часа|часов) (.{1,180})$',
  ).firstMatch(q);
  if (reminder != null) {
    final mins =
        int.parse(reminder[1]!) * (reminder[2]!.startsWith('час') ? 60 : 1);
    if (mins > 0 && mins <= 525600) {
      return (
        'remind',
        {'minutes': mins, 'text': reminder[3]!, 'repeat': 'once'},
      );
    }
  }
  for (final entry in {
    'добавь в список покупок ': 'Покупка',
    'добавь задачу ': 'Задача',
    'запиши заметку ': 'Заметка',
    'добавь привычку ': 'Привычка',
  }.entries) {
    if (q.startsWith(entry.key) &&
        q.length > entry.key.length &&
        q.length <= 180) {
      return (
        'save_item',
        {'text': q.substring(entry.key.length), 'kind': entry.value},
      );
    }
  }
  final brightness = RegExp(
    r'^(?:установи |поставь )?яркость (?:на )?(\d{1,3})%$',
  ).firstMatch(q);
  if (brightness != null) {
    final n = int.parse(brightness[1]!);
    if (n > 0 && n <= 100) return ('set_brightness', {'percent': n});
  }
  final phone = RegExp(
    r'^(?:позвони|набери|вызови)(?: (?:по номеру|на номер|номер))? (\+?[\d(][\d ()-]*\d)$',
  ).firstMatch(q);
  if (phone != null) {
    final a = {'number': phone[1]!.replaceAll(RegExp(r'[ ()-]'), '')};
    if (valid('dial', a)) return ('dial', a);
  }
  final time = RegExp(
    r'^(?:(?:поставь|установи|заведи|включи) )?будильник (?:на |в )?(\d{1,2})[:. ](\d\d)$',
  ).firstMatch(q);
  if (time != null) {
    final a = {'hour': int.parse(time[1]!), 'minute': int.parse(time[2]!)};
    if (valid('alarm', a)) return ('alarm', a);
  }
  final timer = RegExp(
    r'^(?:(?:поставь|установи|запусти|включи|заведи) )?таймер (?:на )?(\d{1,5}) *(ч|час|часа|часов|мин|минуту|минуты|минут|сек|секунд|секунду|секунды)$',
  ).firstMatch(q);
  if (timer != null) {
    final a = {
      'seconds':
          int.parse(timer[1]!) *
          switch (timer[2]![0]) {
            'ч' => 3600,
            'м' => 60,
            _ => 1,
          },
    };
    if (valid('timer', a)) return ('timer', a);
  }
  final volume = RegExp(
    r'^(?:(?:поставь|установи|сделай) )?громкость (?:на )?(\d{1,3}) *(?:%|процентов|процент|процента)$',
  ).firstMatch(q);
  if (volume != null) {
    final a = {'percent': int.parse(volume[1]!)};
    if (valid('set_volume', a)) return ('set_volume', a);
  }
  return null;
}
