import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'orb.dart';

const setupDone = 'atlas.setup.completed';
const _sphereTag = 'atlas.setup.sphere';

Widget sharedOrb(Widget child, [OrbLook look = const OrbLook()]) => Hero(
  tag: _sphereTag,
  createRectTween: (begin, end) => RectTween(begin: begin, end: end),
  flightShuttleBuilder: (_, animation, direction, from, to) => Orb(look: look),
  child: child,
);

Future<void> openAssistantSettings(BuildContext context) async {
  try {
    await const MethodChannel('jarvis/actions').invokeMethod('assistant');
  } catch (_) {
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Выбор помощника'),
        content: const Text(
          'Открой настройки Android → Приложения → Приложения по умолчанию → Цифровой помощник и выбери Атлас.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Понятно'),
          ),
        ],
      ),
    );
  }
}

Widget _button(String title, VoidCallback? tap, {bool primary = true}) => Press(
  tap,
  Container(
    alignment: Alignment.center,
    padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 14),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(40),
      color: primary ? cobalt : tile,
    ),
    child: Text(
      title,
      style: TextStyle(
        color: primary ? Colors.white : blue,
        fontWeight: FontWeight.w600,
        fontSize: 17,
      ),
    ),
  ),
);

Future<bool?> inviteSetup(BuildContext context) => showModalBottomSheet<bool>(
  context: context,
  backgroundColor: paper,
  showDragHandle: true,
  useSafeArea: true,
  isScrollControlled: true,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
  ),
  builder: (c) => SafeArea(
    top: false,
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Настроить Атлас?',
            style: TextStyle(
              fontSize: 25,
              letterSpacing: -.75,
              fontWeight: FontWeight.w700,
              color: ink,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Подключи OpenRouter и выбери, как вызывать помощника. Это можно сделать и позже в настройках.',
            style: TextStyle(fontSize: 16, height: 1.32, color: muted),
          ),
          const SizedBox(height: 22),
          _button('Настроить', () => Navigator.pop(c, true)),
          const SizedBox(height: 9),
          _button('Позже', () => Navigator.pop(c, false), primary: false),
        ],
      ),
    ),
  ),
);

Future<bool> keySheet(
  BuildContext context,
  bool connected,
  Future<void> Function(String) save,
) async {
  var draft = '';
  String? warning;
  bool sending = false, hidden = true;
  return await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: paper,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
        ),
        builder: (ctx) => StatefulBuilder(
          builder: (c, update) {
            Future<void> submit() async {
              if (sending) return;
              final value = draft.trim();
              if (!value.startsWith('sk-or-') ||
                  value.length < 12 ||
                  RegExp(r'\s').hasMatch(value)) {
                update(
                  () => warning = 'Проверь ключ OpenRouter. Он начинается с sk-or- и не содержит пробелов.',
                );
                return;
              }
              update(() {
                sending = true;
                warning = null;
              });
              try {
                await save(value);
                if (c.mounted && ModalRoute.of(c)?.isCurrent == true) {
                  Navigator.pop(c, true);
                }
              } catch (_) {
                if (c.mounted) {
                  update(() {
                    sending = false;
                    warning = 'Не удалось сохранить ключ. Попробуй ещё раз.';
                  });
                }
              }
            }

            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.viewInsetsOf(c).bottom,
              ),
              child: SafeArea(
                top: false,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        connected ? 'Заменить ключ' : 'Подключить OpenRouter',
                        style: TextStyle(
                          fontSize: 23,
                          letterSpacing: -.7,
                          fontWeight: FontWeight.w700,
                          color: ink,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Ключ сохраняется на телефоне. Запросы к моделям проходят через OpenRouter.',
                        style: TextStyle(
                          color: muted,
                          height: 1.35,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 18),
                      Container(
                        decoration: surfaceStyle(18),
                        padding: const EdgeInsets.only(left: 14, right: 4),
                        child: Row(
                          children: [
                            Mark(I.lock, color: blue, size: 20),
                            const SizedBox(width: 10),
                            Expanded(
                              child: SideFade(
                                TextField(
                                  autofocus: true,
                                  obscureText: hidden,
                                  autocorrect: false,
                                  enableSuggestions: false,
                                  enableIMEPersonalizedLearning: false,
                                  textInputAction: TextInputAction.done,
                                  onSubmitted: (_) => submit(),
                                  onChanged: (value) {
                                    draft = value;
                                    if (warning != null) {
                                      update(() => warning = null);
                                    }
                                  },
                                  decoration: const InputDecoration(
                                    hintText: 'API-ключ OpenRouter',
                                    border: InputBorder.none,
                                  ),
                                ),
                              ),
                            ),
                            Press(
                              () => update(() => hidden = !hidden),
                              Mark(
                                hidden ? I.eye : I.eye_slash,
                                color: muted,
                                size: 21,
                              ),
                              tip: 'Видимость ключа',
                            ),
                          ],
                        ),
                      ),
                      if (warning != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Text(
                            warning!,
                            style: const TextStyle(color: Colors.redAccent),
                          ),
                        ),
                      const SizedBox(height: 16),
                      _button(
                        sending ? 'Сохраняю…' : 'Сохранить ключ',
                        sending ? null : submit,
                      ),
                      const SizedBox(height: 8),
                      _button(
                        'Отмена',
                        sending ? null : () => Navigator.pop(c, false),
                        primary: false,
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ) ??
      false;
}

class Setup extends StatefulWidget {
  final OrbLook look;
  const Setup({
    super.key,
    this.look = const OrbLook(),
    required this.connected,
    required this.configure,
    this.permissions,
  });
  final VoidCallback? permissions;
  final bool connected;
  final Future<bool> Function(BuildContext) configure;
  @override
  State<Setup> createState() => _SetupState();
}

class _SetupState extends State<Setup> with WidgetsBindingObserver {
  late bool connected = widget.connected;
  bool chosen = false;
  bool shown=false;
  bool accessOpened=false;
  @override
  void didChangeDependencies(){
    super.didChangeDependencies();
    if(shown || widget.permissions==null)return;
    shown=true;
    final route=ModalRoute.of(context);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if(!mounted)return;
      await Future<void>.delayed(const Duration(milliseconds:700));
      if(mounted && route?.isCurrent==true && !accessOpened)openAccess();
    });
  }
  void openAccess() {
    accessOpened = true;
    widget.permissions?.call();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    refresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) refresh();
  }

  Future<void> refresh() async {
    try {
      final held = await const MethodChannel('jarvis/actions')
          .invokeMethod<bool>('isAssistant');
      if (mounted) setState(() => chosen = held == true);
    } catch (_) {}
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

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
      resizeToAvoidBottomInset: false,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 510),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 12, 22, 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: SizedBox.square(
                      dimension: 116,
                      child: sharedOrb(Orb(look: widget.look), widget.look),
                    ),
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
                    'Коснись сферы для диктовки или удерживай для диалога. В чате она остаётся наверху.',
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
                    connected
                        ? 'Нажми, чтобы заменить ключ.'
                        : 'Введи API-ключ для ответов и озвучки.',
                    () async {
                      final saved = await widget.configure(context);
                      if (mounted && saved) setState(() => connected = true);
                    },
                  ),
                  const SizedBox(height: 12),
                  row(
                    chosen ? I.done : I.system,
                    chosen ? 'Атлас выбран' : 'Помощник по умолчанию',
                    chosen
                        ? 'Изменить выбор в Android.'
                        : 'Открой «Цифровой помощник» и выбери Атлас.',
                    () => openAssistantSettings(context),
                  ),
                  if (widget.permissions != null) ...[
                    const SizedBox(height: 12),
                    row(
                      I.lock,
                      'Доступы',
                      'Выбери, к чему у Атласа будет доступ на телефоне.',
                      openAccess,
                    ),
                  ],
                  const SizedBox(height: 26),
                  _button(
                    connected || chosen ? 'Готово' : 'Пропустить',
                    () => Navigator.maybePop(context),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
