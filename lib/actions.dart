// The only extra actions exposed to the language model.
const moreLabels = {
  'fuel_cost': 'Расходы на топливо',
  'running_pace': 'Темп бега',
  'download_time': 'Время скачивания',
  'scale_recipe': 'Пересчёт порций',
  'reference_search': 'Поиск с источниками',
  'weekday': 'День недели',
  'travel_time': 'Время в пути',
  'count_text': 'Статистика текста',
  'notification_settings': 'Настройки уведомлений',
  'date_settings': 'Дата и время',
  'storage_settings': 'Управление хранилищем',
  'downloads': 'Загрузки',
  'convert_units': 'Перевод единиц',
  'percentage': 'Проценты',
  'split_bill': 'Разделить счёт',
  'days_between': 'Дни между датами',
  'shift_date': 'Дата со сдвигом',
  'world_time': 'Время в другом городе',
  'uptime': 'Время работы телефона',
  'power_saver': 'Энергосбережение',
  'brightness': 'Яркость экрана',
  'route': 'Построить маршрут',
  'video_camera': 'Видеокамера',
  'email_draft': 'Черновик письма',
  'youtube_search': 'Поиск на YouTube',
  'display_settings': 'Настройки экрана',
  'location_settings': 'Настройки геолокации',
  'battery_settings': 'Настройки батареи',
};
const moreDescriptions = {
  'fuel_cost': 'Рассчитать литры и стоимость топлива по расстоянию в км, расходу в л/100 км и цене за литр',
  'running_pace': 'Средний темп бега в минутах на км по дистанции в километрах и длительности в минутах',
  'download_time': 'Оценить длительность загрузки файла в десятичных мегабайтах при скорости в мегабитах в секунду',
  'scale_recipe': 'Пересчитать количество одного ингредиента с исходного числа порций на новое, единицы сохраняются',
  'reference_search': 'Найти справку в интернете через Википедию, вернуть выдержки и ссылки. Для фактов и определений. Не для новостей или цен. Поисковый запрос без личных данных.',
  'weekday': 'Определить день недели по дате',
  'travel_time': 'Оценить длительность поездки по расстоянию в километрах и скорости в км/ч без остановок',
  'count_text': 'Подсчёт слов и символов в короткой фразе до 180 символов',
  'notification_settings': 'Открыть управление уведомлениями Android',
  'date_settings': 'Открыть системные настройки даты и времени',
  'storage_settings': 'Открыть управление хранилищем Android',
  'downloads': 'Открыть папку Загрузки, без чтения файлов',
  'convert_units': 'Перевести между единицами длины, массы, объёма, времени или температуры. Коды единиц строго из списка.',
  'percentage': 'Процент от числа, скидка (discount) или увеличение (increase)',
  'split_bill': 'Разделить счёт поровну с учётом чаевых в процентах. Если не указаны, tip равен 0.',
  'days_between': 'Число дней между датами, без включения конечного дня',
  'shift_date': 'Прибавить или вычесть количество календарных дней. Для вычитания укажи отрицательное число.',
  'world_time': 'Текущее время в городе. Используй IANA-идентификатор часового пояса, например Europe/Moscow',
  'uptime': 'Время с последней перезагрузки телефона',
  'power_saver': 'Проверить, включён ли режим энергосбережения',
  'brightness':
      'Узнать системную настройку яркости экрана и автоматическую регулировку',
  'route': 'Открыть в Google Картах маршрут до места с указанным способом передвижения. По умолчанию driving.',
  'video_camera': 'Открыть камеру в режиме видео, без записи',
  'email_draft': 'Открыть черновик письма в почтовом приложении по указанному адресу. Пользователь отправляет сам.',
  'youtube_search':
      'Открыть поиск видео на YouTube, результаты модели недоступны',
  'display_settings': 'Открыть настройки дисплея Android',
  'location_settings':
      'Открыть настройки геолокации Android, без чтения местоположения',
  'battery_settings': 'Открыть экран использования батареи Android',
};
const _text = {'type': 'string', 'maxLength': 180};
const _date = {'type': 'string', 'description': 'Дата YYYY-MM-DD'};
const _number = {'type': 'number', 'minimum': -1e12, 'maximum': 1e12};
const _unit = {
  'type': 'string',
  'enum': [
    'mm',
    'cm',
    'm',
    'km',
    'in',
    'ft',
    'mi',
    'g',
    'kg',
    'lb',
    'oz',
    'ml',
    'l',
    's',
    'min',
    'h',
    'day',
    'C',
    'F',
    'K',
  ],
};
const _positive = {'type': 'number', 'minimum': .0001, 'maximum': 10000000};
const moreSpecs = <String, Map<String, dynamic>>{
  'fuel_cost': {
    'km': _positive,
    'litersPer100km': _positive,
    'pricePerLiter': _positive,
  },
  'running_pace': {'km': _positive, 'minutes': _positive},
  'download_time': {'megabytes': _positive, 'megabitsPerSecond': _positive},
  'scale_recipe': {
    'amount': _positive,
    'oldServings': _positive,
    'newServings': _positive,
  },
  'reference_search': {'query': _text},
  'weekday': {'start': _date},
  'travel_time': {
    'km': {'type': 'number', 'minimum': 0, 'maximum': 1000000},
    'speed': {'type': 'number', 'minimum': .01, 'maximum': 100000},
  },
  'count_text': {'text': _text},
  'notification_settings': {},
  'date_settings': {},
  'storage_settings': {},
  'downloads': {},
  'convert_units': {'value': _number, 'from': _unit, 'to': _unit},
  'percentage': {
    'value': _number,
    'percent': _number,
    'mode': {
      'type': 'string',
      'enum': ['part', 'discount', 'increase'],
    },
  },
  'split_bill': {
    'total': {'type': 'number', 'minimum': 0, 'maximum': 1000000000},
    'people': {'type': 'integer', 'minimum': 1, 'maximum': 10000},
    'tip': {'type': 'number', 'minimum': 0, 'maximum': 100},
  },
  'days_between': {'start': _date, 'end': _date},
  'shift_date': {
    'start': _date,
    'days': {'type': 'integer', 'minimum': -365000, 'maximum': 365000},
  },
  'world_time': {'zone': _text},
  'uptime': {},
  'power_saver': {},
  'brightness': {},
  'route': {
    'destination': _text,
    'mode': {
      'type': 'string',
      'enum': ['walking', 'driving', 'bicycling', 'transit'],
    },
  },
  'video_camera': {},
  'email_draft': {'email': _text, 'subject': _text, 'body': _text},
  'youtube_search': {'query': _text},
  'display_settings': {},
  'location_settings': {},
  'battery_settings': {},
};

const immediateActions = {
  'read_qr',
  'make_pdf',
  'extract_audio',
  'apk_info',
  'keep_screen',
  'sleep_timer',
  'fuel_cost',
  'running_pace',
  'download_time',
  'scale_recipe',
  'weekday',
  'travel_time',
  'count_text',
  'notification_settings',
  'date_settings',
  'storage_settings',
  'downloads',
  'clock',
  'battery',
  'storage',
  'calculate',
  'random_number',
  'get_volume',
  'convert_units',
  'percentage',
  'split_bill',
  'days_between',
  'shift_date',
  'world_time',
  'uptime',
  'power_saver',
  'brightness',
  'show_alarms',
  'calendar',
  'camera',
  'video_camera',
  'display_settings',
  'location_settings',
  'battery_settings',
  'sound_settings',
  'wifi',
  'bluetooth',
  'call_contact',
  'dial',
  'sms_draft',
  'messenger',
  'reply_message',
};
bool askByDefault(String name) => !immediateActions.contains(name);

const _units = <String, (int, double)>{
  'mm': (0, .001),
  'cm': (0, .01),
  'm': (0, 1.0),
  'km': (0, 1000.0),
  'in': (0, .0254),
  'ft': (0, .3048),
  'mi': (0, 1609.344),
  'g': (1, 1.0),
  'kg': (1, 1000.0),
  'lb': (1, 453.59237),
  'oz': (1, 28.349523125),
  'ml': (2, 1.0),
  'l': (2, 1000.0),
  's': (3, 1.0),
  'min': (3, 60.0),
  'h': (3, 3600.0),
  'day': (3, 86400.0),
  'C': (4, 1.0),
  'F': (4, 1.0),
  'K': (4, 1.0),
};

bool validMore(String name, Map<String, dynamic> a) {
  if (name == 'convert_units') {
    return _units[a['from']]!.$1 == _units[a['to']]!.$1;
  }
  if (name == 'weekday' || name == 'days_between' || name == 'shift_date') {
    for (final k in ['start', if (name == 'days_between') 'end']) {
      final raw = a[k];
      if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(raw)) return false;
      final date = DateTime.tryParse('${raw}T00:00:00Z');
      if (date == null || date.toIso8601String().split('T').first != raw) {
        return false;
      }
    }
  }
  if (name == 'email_draft') {
    return RegExp(r'^[A-Za-z0-9._+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$')
            .hasMatch(a['email']) &&
        !RegExp(r'[\r\n]').hasMatch(a['subject']);
  }
  return true;
}

String _format(num n) =>
    double.parse(n.toStringAsPrecision(11))
        .toString()
        .replaceFirst(RegExp(r'\.0$'), '');
String? runLocal(String name, Map<String, dynamic> a) {
  switch (name) {
    case 'fuel_cost':
      final litres = a['km'] * a['litersPer100km'] / 100;
      return '${_format(litres)} л · стоимость ${_format(litres * a['pricePerLiter'])}';
    case 'running_pace':
      final seconds = (60 * a['minutes'] / a['km']).round();
      return "${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')} мин/км";
    case 'download_time':
      final secs = (8 * a['megabytes'] / a['megabitsPerSecond']).ceil();
      return '${secs ~/ 3600} ч ${secs ~/ 60 % 60} мин ${secs % 60} с без учёта накладных расходов';
    case 'scale_recipe':
      return _format(a['amount'] * a['newServings'] / a['oldServings']);
    case 'weekday':
      return const [
        'Понедельник',
        'Вторник',
        'Среда',
        'Четверг',
        'Пятница',
        'Суббота',
        'Воскресенье',
      ][DateTime.parse(a['start']).weekday - 1];
    case 'travel_time':
      final minutes = (60 * a['km'] / a['speed']).round();
      return '${minutes ~/ 60} ч ${minutes % 60} мин без остановок';
    case 'count_text':
      final String text = a['text'];
      return 'Слов: ${text.trim().split(RegExp(r'\s+')).length}, символов с пробелами: ${text.runes.length}';
    case 'convert_units':
      final from = _units[a['from']]!, to = _units[a['to']]!;
      final num x = a['value'];
      num result = x * from.$2 / to.$2;
      if (from.$1 == 4) {
        final c = switch (a['from']) {
          'K' => x - 273.15,
          'F' => (x - 32) * 5 / 9,
          _ => x,
        };
        result = switch (a['to']) {
          'K' => c + 273.15,
          'F' => c * 9 / 5 + 32,
          _ => c,
        };
      }
      return "${_format(result)} ${a['to']}";
    case 'percentage':
      final num x = a['value'], p = x * a['percent'] / 100;
      return _format(switch (a['mode']) {
        'discount' => x - p,
        'increase' => x + p,
        _ => p,
      });
    case 'split_bill':
      final int cents = (a['total'] * (100 + a['tip'])).round(),
          count = a['people'];
      final rest = cents % count, share = cents ~/ count;
      String money(int amount) => (amount / 100).toStringAsFixed(2);
      return 'Всего ${money(cents)}. ${rest == 0 ? 'По ${money(share)} на человека' : '${count - rest} чел. по ${money(share)}, $rest чел. по ${money(share + 1)}'}';
    case 'days_between':
    case 'shift_date':
      final start = DateTime.parse("${a['start']}T00:00:00Z");
      if (name == 'days_between') {
        return DateTime.parse("${a['end']}T00:00:00Z")
            .difference(start)
            .inDays
            .abs()
            .toString();
      }
      return start
          .add(Duration(days: a['days']))
          .toIso8601String()
          .split('T')
          .first;
  }
  return null;
}
