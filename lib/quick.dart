import 'outgoing.dart';
import 'router.dart' show Json, valid;

// Only complete, single instructions may bypass the language model.
(String, Json)? quickCommand(String raw) {
  final q = raw
      .toLowerCase()
      .trim()
      .replaceFirst(RegExp(r'^(?:атлас[, ]+)?(?:пожалуйста[, ]+)?'), '')
      .replaceFirst(RegExp(r'[.!]$'), '');
  final advanced = phoneCommand(q, raw.trim(), DateTime.now());
  if (advanced != null) return advanced;
  final task = backgroundJob(q);
  if (task != null) return ('agent_job', task);
  for (final (pattern, name, key) in [
    (
      r'^(?:последний звонок с|когда я звонил) (.+)$',
      'last_contact_call',
      'contact',
    ),
    (
      r'^(?:переводчик на|переводи на|переводи всё на) (.+)$',
      'interpreter',
      'language',
    ),
    (r'^(?:сколько )?дней до (.+)$', 'date_distance', 'date'),
    (
      r'^(?:на общественном транспорте до|как доехать на автобусе до|маршрут на транспорте до) (.+)$',
      'transit',
      'destination',
    ),
    (
      r'^(?:без звука|выключи звук|тихий режим) на (\d{1,4}) мин(?:ут[ыу]?)?$',
      'quiet_for',
      'minutes',
    ),
    (
      r'^(?:конвертируй|переведи) (?:фото|картинку) в (png|jpeg|jpg)$',
      'convert_image',
      'format',
    ),
  ]) {
    final value = RegExp(pattern).firstMatch(q)?[1];
    if (value != null) {
      final args = <String, dynamic>{
        key: key == 'minutes'
            ? int.parse(value)
            : value == 'jpg'
            ? 'jpeg'
            : value,
      };
      if (valid(name, args)) return (name, args);
    }
  }
  final actions = <String, (String, Json)>{
    'прими звонок': ('answer_call', {}),
    'ответь на звонок': ('answer_call', {}),
    'что занимает место': ('storage_report', {}),
    'анализ хранилища': ('storage_report', {}),
    'найди дубликаты фото': ('duplicate_photos', {}),
    'сожми фото': ('compress_image', {}),
    'объедини pdf': ('merge_pdf', {}),
    'скопируй текст с фото': ('ocr_copy', {}),
    'сделай субтитры': ('subtitles', {}),
    'расшифруй аудио': ('transcript', {}),
    'включи диктофон': ('recorder', {'mode': 'start'}),
    'останови диктофон': ('recorder', {'mode': 'stop'}),
    'экспортируй контакты': ('export_vcf', {}),
    'создай zip': ('pack_zip', {}),
    'распакуй zip': ('unpack_zip', {}),
    'проверь скорость интернета': ('speed_test', {}),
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

Json? backgroundJob(String q) {
  final m = RegExp(
    r'^(?:агент[, ]+)?(?:в фоне |через (\d{1,5}) (минут[уы]?|мин|час(?:а|ов)?) )(.+)$',
  ).firstMatch(q);
  if (m == null) return null;
  final delay =
      int.parse(m[1] ?? '0') * ((m[2] ?? '').startsWith('час') ? 60 : 1);
  if (delay > 43200) return null;
  final goal = m[3]!;
  final city = RegExp(
    r'^(проверь погоду|сообщи если дождь|предупреди об осадках) в ([а-яёa-z -]{2,80})$',
  ).firstMatch(goal);
  final mode = city != null
      ? (city[1] == 'проверь погоду' ? 'weather' : 'rain')
      : goal == 'проверь заряд'
      ? 'battery'
      : goal == 'сводка по телефону'
      ? 'summary'
      : null;
  return mode == null
      ? null
      : {
          'delay': delay,
          'mode': mode,
          'city':
              const {
                'брянске': 'Брянск',
                'москве': 'Москва',
                'санкт-петербурге': 'Санкт-Петербург',
                'казани': 'Казань',
                'новосибирске': 'Новосибирск',
              }[city?[2]] ??
              city?[2] ??
              '—',
        };
}

String untilDate(String raw, DateTime now) {
  final parts = RegExp(r'^(\d{1,2})[./ ](\d{1,2}|[а-я]+)(?:[./ ](\d{4}))?$')
      .firstMatch(raw);
  final iso = RegExp(r'^\d{4}-\d\d-\d\d$').hasMatch(raw);
  const invalid = 'Укажите дату, например 15 марта или 15.03.2027.';
  if (parts == null && !iso) return invalid;
  final day = int.parse(parts?[1] ?? raw.substring(8));
  final month = parts == null
      ? int.parse(raw.substring(5, 7))
      : int.tryParse(parts[2]!) ??
            1 +
                'января февраля марта апреля мая июня июля августа сентября октября ноября декабря'
                    .split(' ')
                    .indexOf(parts[2]!);
  final year = iso
      ? int.parse(raw.substring(0, 4))
      : int.tryParse(parts?[3] ?? '');
  final today = DateTime.utc(now.year, now.month, now.day);
  var target = DateTime.utc(year ?? now.year, month, day);
  if (year == null && target.isBefore(today)) {
    target = DateTime.utc(now.year + 1, month, day);
  }
  if (target.day != day || target.month != month) return invalid;
  final days = target.difference(today).inDays;
  return days == 0
      ? 'Сегодня.'
      : days < 0
      ? 'Дней с этой даты — ${-days}'
      : 'Осталось дней — $days';
}

(String, Json)? phoneCommand(String q, String raw, DateTime now) {
  const simple = {
    'где я оставил машину': 'parking',
    'где моя машина': 'parking',
    'запомни где я припарковался': 'park',
    'запомни, где я припарковался': 'park',
    'запомни парковку': 'park',
    'включи режим кино': 'cinema',
    'режим кино': 'cinema',
    'что я пропустил': 'notifications',
    'кто мне чаще всего звонит': 'frequent_callers',
    'очисти старые скриншоты': 'old_captures',
    'сколько я сегодня сидел в телефоне': 'screen_today',
    'покажи экранное время': 'screen_today',
    'какие приложения я редко использую': 'rare_apps',
    'покажи последний пропущенный звонок': 'missed_one',
    'сделай коллаж': 'collage',
    'прочитай новые сообщения': 'read_new',
    'покажи расход интернета': 'traffic_today',
  };
  final action = simple[q];
  if (action != null) return (action, {});
  final wake = RegExp(
    r'^разбуди меня через (два|один|три|четыре|пять|шесть|семь|восемь|\d+) (час(?:а|ов)?|минут[уы]?)$',
  ).firstMatch(q);
  if (wake != null) {
    final amount =
        int.tryParse(wake[1]!) ??
        [
          '',
          'один',
          'два',
          'три',
          'четыре',
          'пять',
          'шесть',
          'семь',
          'восемь',
        ].indexOf(wake[1]!);
    final minutes = amount * (wake[2]!.startsWith('час') ? 60 : 1);
    if (minutes < 1 || minutes >= 1440) return null;
    final at = now.add(Duration(minutes: minutes));
    return ('alarm', {'hour': at.hour, 'minute': at.minute});
  }
  final match = RegExp(r'^найди (?:фото|фотографию) (.{1,160})$').firstMatch(q);
  if (match != null) return ('photo_match', {'query': match[1]!});
  if (RegExp('^(?:отправь мо[её] местоположение|поделись местоположением)')
      .hasMatch(q)) {
    return ('send_position', {});
  }
  final qr = RegExp(
    r'создай qr[- ]?код(?: для| из)?[: ]+(.{1,180})$',
    caseSensitive: false,
  ).firstMatch(raw);
  if (qr != null && q.startsWith('создай qr')) {
    return ('qr_create', {'text': qr[1]!});
  }
  final home = RegExp(
    r'^напомни(?: мне)?(?:,? когда я буду дома| дома)[,: ]+(.{1,140})$',
  ).firstMatch(q);
  if (home != null) return ('home_note', {'text': home[1]!});
  final charge = RegExp(r'^следи за зарядкой(?: до (\d{1,3}) ?%?)?$')
      .firstMatch(q);
  if (charge != null) {
    final v = int.parse(charge[1] ?? '80');
    if (v > 0 && v <= 100) return ('charge_watch', {'percent': v});
  }
  if (q.contains('стоимость поездки')) {
    final numbers = RegExp(r'\d+(?:[.,]\d+)?')
        .allMatches(q)
        .map((m) => double.parse(m[0]!.replaceAll(',', '.')))
        .toList();
    if (numbers.length == 3) {
      return (
        'trip_cost',
        {'km': numbers[0], 'litres': numbers[1], 'price': numbers[2]},
      );
    }
  }
  final go = RegExp(
    r'^когда (?:мне )?выходить.*?(\d\d?:\d\d).*?(\d+) мин(?:ут[ы]?)?(?:.*?(\d+) мин(?:ут[ы]?)?)?$',
  ).firstMatch(q);
  if (go != null) {
    final args = <String, dynamic>{
      'arrival': go[1],
      'ride': int.parse(go[2]!),
      'reserve': int.parse(go[3] ?? '0'),
    };
    if (valid('leave_time', args)) return ('leave_time', args);
  }
  return null;
}

String leaveAt(Json a) {
  final match = RegExp(r'^([01]?\d|2[0-3]):([0-5]\d)$')
      .firstMatch(a['arrival']);
  if (match == null) return 'Укажите время прибытия в формате ЧЧ:ММ.';
  final n =
      int.parse(match[1]!) * 60 +
      int.parse(match[2]!) -
      (a['ride'] as int) -
      (a['reserve'] as int);
  return 'Выйти в ${(n % 1440 ~/ 60).toString().padLeft(2, '0')}:${(n % 60).toString().padLeft(2, '0')}${n < 0 ? ' накануне.' : '.'}';
}
