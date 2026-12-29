import 'router.dart' show Json, valid;

// Only complete, single instructions may bypass the language model.
(String, Json)? quickCommand(String raw) {
  final q = raw
      .toLowerCase()
      .trim()
      .replaceFirst(RegExp(r'^(?:атлас[, ]+)?(?:пожалуйста[, ]+)?'), '')
      .replaceFirst(RegExp(r'[.!]$'), '');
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
