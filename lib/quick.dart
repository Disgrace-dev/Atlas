import 'outgoing.dart';
import 'router.dart' show Json, valid;

// Only complete, single instructions may bypass the language model.
(String, Json)? quickCommand(String raw) {
  final q = raw
      .toLowerCase()
      .trim()
      .replaceFirst(RegExp(r'^(?:атлас[, ]+)?(?:пожалуйста[, ]+)?'), '')
      .replaceFirst(RegExp(r'[.!]$'), '');
  final actions = <String, (String, Json)>{
    'отклони звонок': ('reject_call', {}),
    'сбрось входящий': ('reject_call', {}),
    'отклони вызов': ('reject_call', {}),
    'где мои наушники': ('headphones', {}),
    'покажи последние скачанные файлы': ('downloads', {}),
    'открой загрузки': ('downloads', {}),
    'покажи загрузки': ('downloads', {}),
    'отмени таймер сна': ('sleep_timer', {'minutes': 0}),
    'отмени удержание экрана': ('keep_screen', {'minutes': 0}),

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
  if (RegExp(
    r'^(?:вытащи|извлеки|достань|сохрани) (?:аудио|звук|аудиодорожку) из (?:этого )?видео$',
  ).hasMatch(normalized)) {
    return ('extract_audio', {});
  }
  if (RegExp(
    r'^(?:сделай|создай|собери|объедини) (?:из )?(?:этих )?(?:(?:фото|фотографий|фотографии|картинок) (?:в )?(?:pdf|пдф)|(?:pdf|пдф) из (?:фото|фотографий))$',
  ).hasMatch(normalized)) {
    return ('make_pdf', {});
  }
  if (RegExp(
    r'^(прочитай|отсканируй|распознай) (?:этот )?(qr|куар|кьюар)(?:[- ]?код)?$',
  ).hasMatch(normalized)) {
    return ('read_qr', {});
  }
  if (RegExp(
    r'^(?:какие разрешения запрашивает (?:это )?приложение|проверь (?:разрешения )?(?:apk|апк)|разрешения apk)$',
  ).hasMatch(normalized)) {
    return ('apk_info', {});
  }
  final clear = RegExp(
    r'^(?:убери|очисти|удали) уведомления (?:из |от )?(telegram|телеграм(?:а)?|whatsapp|ватсап(?:а)?|вк|vk|макс|max)$',
  ).firstMatch(normalized);
  if (clear != null) {
    return (
      'dismiss_messages',
      {
        'app': switch (clear[1]) {
          'вк' || 'vk' => 'VK',
          'макс' || 'max' => 'MAX',
          'ватсап' || 'ватсапа' || 'whatsapp' => 'WhatsApp',
          _ => 'Telegram',
        },
      },
    );
  }
  final clip = RegExp(
    r'^переведи (?:скопированный текст|буфер обмена|текст из буфера обмена)(?: на ([а-яёa-z -]{2,36}))?$',
  ).firstMatch(normalized);
  if (clip != null) {
    return ('translate_clip', {'language': clip[1] ?? 'русский'});
  }
  final delay = RegExp(
    r'^(не выключай экран|останови музыку|поставь музыку на паузу|таймер сна) (?:через |на )?(полчаса|час|(\d{1,4}) (минут[уы]?|час[аов]*))$',
  ).firstMatch(normalized);
  if (delay != null) {
    final minutes = delay[2] == 'полчаса'
        ? 30
        : delay[2] == 'час'
        ? 60
        : int.parse(delay[3]!) * (delay[4]!.startsWith('час') ? 60 : 1);
    final name = delay[1] == 'не выключай экран'
        ? 'keep_screen'
        : 'sleep_timer';
    if (minutes > 0 && valid(name, {'minutes': minutes})) {
      return (name, {'minutes': minutes});
    }
  }
  final photos = RegExp(r'^найди (?:фото|фотографии|снимки) (.{1,140})$')
      .firstMatch(normalized);
  if (photos != null) return ('photo_match', {'query': photos[1]!});
  final control = RegExp(
    r'^открой (поиск|меню) в (telegram|телеграме?|ватсапе?|whatsapp)$',
  ).firstMatch(q);
  if (control != null) {
    return (
      'chat_control',
      {
        'app': control[2]!.startsWith('т') || control[2] == 'telegram'
            ? 'Telegram'
            : 'WhatsApp',
        'control': control[1] == 'поиск' ? 'search' : 'menu',
      },
    );
  }
  final device = RegExp(
    r'^подключи (?:наушники|колонку|блютуз|bluetooth) (.{1,60})$',
  ).firstMatch(q);
  if (device != null) {
    return ('connect_audio', {'device': device[1]!});
  }
  final track = RegExp(
    r'^(?:включи (?:трек|песню|композицию)|найди и включи) (.{1,120})$',
  ).firstMatch(q);
  if (track != null) return ('play_track', {'query': track[1]!});
  final from = RegExp(
    r'^(?:прочитай (?:последние )?сообщения от|что (?:написал|написала)) (.{1,60})$',
  ).firstMatch(normalized);
  if (from != null) return ('recent_messages', {'sender': from[1]!});
  final share = RegExp(
    r'^(?:поделись|отправь) (?:фото|фотографией|документом|файлом|файл|документ)(?: (?:в|через) (телеграм|telegram|whatsapp|ватсап|вк|vk|макс|max))?$',
  ).firstMatch(q);
  if (share != null) {
    return (
      'share_document',
      {
        'app': switch (share[1]) {
          'вк' || 'vk' => 'VK',
          'макс' || 'max' => 'MAX',
          'ватсап' || 'whatsapp' => 'WhatsApp',
          null => 'Выбрать',
          _ => 'Telegram',
        },
      },
    );
  }
  final launch = RegExp(r'^(?:открой|запусти) (.{2,125})$').firstMatch(q);
  if (launch != null) {
    final apps = launch[1]!.split(RegExp(r',\s*| и (?:затем )?'));
    if (apps.length >= 2 &&
        apps.length <= 4 &&
        apps.every(
          (a) =>
              a.isNotEmpty &&
              !RegExp('включи|поставь|позвони|отправь|напиши').hasMatch(a),
        )) {
      return ('open_group', {'apps': apps.join(', ')});
    }
  }
  if (RegExp('^подключи (?:наушники|колонку|блютуз|bluetooth)').hasMatch(q)) {
    return ('bluetooth', {});
  }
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
  final chat = delivery(raw);
  if (chat != null && !chat.compose) return chat.command;
  final contact = RegExp(
    r'^(?:позвони|набери) (?:контакту )?([а-яёa-z-]+(?: [а-яёa-z-]+){0,2})$',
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
    r'^(?:позвони|набери)(?: (?:по номеру|на номер|номер))? (\+?[\d(][\d ()-]*\d)$',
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
