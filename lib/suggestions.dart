import 'typography.dart';

import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'orb.dart';

typedef Suggestion = (String, String, String, String);
const suggestions = <List<Suggestion>>[
  [
    (I.timer, 'Таймер', 'На 10 минут', 'Поставь таймер на 10 минут'),
    (I.battery_charging, 'Заряд', 'Проверить', 'Сколько заряда осталось?'),
    (I.alarm, 'Будильник', 'На 07:30', 'Поставь будильник на 07:30'),
    (I.location, 'Карты', 'Кофе рядом', 'Открой на карте ближайшую кофейню'),
  ],
  [
    (I.calendar, 'Календарь', 'На сегодня', 'Открой календарь на сегодня'),
    (I.music, 'Громкость', 'Узнать уровень', 'Какая сейчас громкость медиа?'),
    (
      I.storage,
      'Хранилище',
      'Свободное место',
      'Сколько места осталось на телефоне?',
    ),
    (I.random, 'Кубик', 'Бросить', 'Выбери случайное число от 1 до 6'),
  ],
  [
    (I.camera, 'Камера', 'Открыть', 'Открой камеру'),
    (I.apps, 'Приложения', 'Telegram', 'Открой Telegram'),
    (I.bolt, 'Расчёт', 'Чаевые 10%', 'Посчитай 10% от 1450 рублей'),
    (I.share, 'Поделиться', 'Текстом', 'Поделись текстом «Буду через 5 минут»'),
  ],
];

class SuggestionCard extends StatefulWidget {
  const SuggestionCard({
    super.key,
    required this.entry,
    required this.index,
    required this.onTap,
  });
  final Suggestion entry;
  final int index;
  final VoidCallback onTap;
  @override
  State<SuggestionCard> createState() => _CardState();
}

class _CardState extends State<SuggestionCard>
    with SingleTickerProviderStateMixin, Motion {
  final pressure = Spring(0);
  double elapsed = 0;
  @override
  void initState() {
    super.initState();
    start();
  }

  @override
  bool tick(double dt) {
    elapsed += dt;
    return pressure.step(dt, 480, .74) || elapsed < .82;
  }

  void press(double target) {
    pressure.target = target;
    if (target == 0 && pressure.x < .18) pressure.v = 3;
    start();
  }

  @override
  Widget build(BuildContext context) {
    final (icon, title, hint, _) = widget.entry;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final progress = reduced
        ? 1.0
        : ((elapsed - .048 * widget.index) / .54).clamp(0.0, 1.0);
    final t = progress == 1 ? 1.0 : 1 - exp(-7 * progress) * cos(6 * progress);
    final p = reduced ? 0.0 : pressure.x;
    final accent = [
      blue,
      dark.value ? const Color(0xffffb473) : const Color(0xffb65519),
      dark.value ? const Color(0xffff98a3) : const Color(0xffc33b53),
      dark.value ? const Color(0xff70d2ec) : const Color(0xff007894),
    ][widget.index];
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => press(1),
        onTapCancel: () => press(0),
        onTapUp: (_) => press(0),
        onTap: () {
          HapticFeedback.selectionClick();
          widget.onTap();
        },
        child: Opacity(
          opacity: (progress * 3.2).clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, 18 * (1 - t) - p * 2),
            child: Transform.scale(
              scale: 1 - .04 * (1 - t) + .025 * p,
              child: Frost(
                cacheWallpaper: progress == 1 && p.abs() < .001,
                radius: 22,
                child: Container(
                  decoration: surfaceStyle(
                    22,
                    accent.withValues(alpha: .09 * p.clamp(0, 1)),
                  ),
                  padding: EdgeInsets.fromLTRB(15, 13, 10, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Transform.rotate(
                        angle: -p * .11,
                        child: Transform.scale(
                          scale: 1 + p * .14,
                          child: Mark(icon, color: accent, size: 23),
                        ),
                      ),
                      SizedBox(height: 10),
                      Text(title, style: AtlasType.card),
                      Text(
                        hint,
                        style: AtlasType.detail.copyWith(color: muted),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
