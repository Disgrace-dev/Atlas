import 'package:material_ui/material_ui.dart';

import 'orb.dart';

class Setup extends StatelessWidget {
  const Setup({
    super.key,
    required this.connected,
    required this.configure,
    required this.assistant,
    required this.close,
  });
  final bool connected;
  final VoidCallback configure, assistant, close;
  @override
  Widget build(BuildContext context) {
    Widget row(
      String symbol,
      String title,
      String subtitle,
      VoidCallback? action,
    ) {
      final body = Container(
        decoration: action == null ? null : surfaceStyle(23),
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 15),
        child: Row(
          children: [
            Mark(symbol, color: blue, size: 24),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: ink,
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -.42,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: TextStyle(color: muted, fontSize: 14, height: 1.32),
                  ),
                ],
              ),
            ),
            if (action != null)
              RotatedBox(
                quarterTurns: 3,
                child: Mark(I.chevron_down, color: muted, size: 17),
              ),
          ],
        ),
      );
      return action == null ? body : Press(action, body);
    }

    return Scaffold(
      backgroundColor: paper,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 510),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: PopIn(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Center(
                      child: SizedBox.square(dimension: 96, child: Orb()),
                    ),
                    Text(
                      'Знакомство с Атласом',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 27,
                        letterSpacing: -.85,
                        fontWeight: FontWeight.w700,
                        color: ink,
                      ),
                    ),
                    const SizedBox(height: 16),
                    row(
                      I.waveform,
                      'Нажми и говори',
                      'Касание сферы запускает диктовку. Удержание включает диалог с автоотправкой. В чате сфера остаётся наверху.',
                      null,
                    ),
                    row(
                      I.attach,
                      'Спроси о файле',
                      'Прикрепи фото, документ или запись и задай вопрос голосом или текстом.',
                      null,
                    ),
                    const SizedBox(height: 16),
                    row(
                      connected ? I.done : I.lock,
                      connected ? 'Ключ сохранён' : 'Подключить OpenRouter',
                      'Для ответов нужен свой API-ключ. Сообщения и вложения передаются через OpenRouter.',
                      configure,
                    ),
                    const SizedBox(height: 12),
                    row(
                      I.system,
                      'Вызов жестом',
                      'Выбери Атлас помощником по умолчанию в Android.',
                      assistant,
                    ),
                    const SizedBox(height: 26),
                    Press(
                      close,
                      Container(
                        alignment: Alignment.center,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: cobalt,
                          borderRadius: BorderRadius.circular(40),
                        ),
                        child: Text(
                          connected ? 'Открыть чат' : 'Пропустить',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
