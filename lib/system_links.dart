import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'orb.dart';
import 'setup.dart';

const _phone = MethodChannel('jarvis/actions');
const _items = [
  (
    'isAssistant',
    I.mic_fill,
    'Ассистент по умолчанию',
    'Вызывай Атлас системным жестом или кнопкой.',
  ),
  (
    'canDrawOverlays',
    I.apps,
    'Подтверждения поверх приложений',
    'Разрешай действия Атласа, не выходя из другого приложения.',
  ),
];

class SystemLinks extends StatefulWidget {
  const SystemLinks({super.key});
  @override
  State<SystemLinks> createState() => _SystemLinksState();
}

class _SystemLinksState extends State<SystemLinks> with WidgetsBindingObserver {
  Set<String>? complete;
  int revision = 0;
  bool failed = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) refresh();
  }

  Future<void> refresh() async {
    final id = ++revision;
    final values = await Future.wait(
      _items.map((e) async {
        try {
          return await _phone.invokeMethod<bool>(e.$1);
        } catch (_) {
          return null;
        }
      }),
    );
    if (!mounted || id != revision) return;
    setState(() {
      complete = {
        for (int i = 0; i < values.length; i++)
          if (values[i] == true ||
              (values[i] == null && complete?.contains(_items[i].$1) == true))
            _items[i].$1,
      };
    });
  }

  Future<void> open(String key) async {
    setState(() => failed = false);
    if (key == 'isAssistant') {
      await openAssistantSettings(context);
    } else {
      try {
        await _phone.invokeMethod('overlaySettings');
      } catch (_) {
        if (mounted) {
          setState(() => failed = true);
        }
      }
    }
    if (mounted) unawaited(refresh());
  }

  @override
  Widget build(BuildContext context) {
    final visible = _items
        .where((e) => !(complete?.contains(e.$1) ?? true))
        .toList();
    return FilterRow(
      visible: visible.isNotEmpty,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: tile,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Настройки Android',
                  style: TextStyle(
                    color: ink,
                    fontWeight: FontWeight.w600,
                    fontSize: 18,
                  ),
                ),
                const SizedBox(height: 5),
                for (final e in _items)
                  FilterRow(
                    key: ValueKey(e.$1),
                    visible: visible.contains(e),
                    child: Column(
                      children: [
                        if (visible.isNotEmpty && e != visible.first)
                          const Divider(height: 1),
                        Semantics(
                          button: true,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => open(e.$1),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              child: Row(
                                children: [
                                  Container(
                                    width: 38,
                                    height: 38,
                                    decoration: BoxDecoration(
                                      color: blue.withValues(alpha: .11),
                                      borderRadius: BorderRadius.circular(13),
                                    ),
                                    child: Mark(e.$2, color: blue, size: 21),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          e.$3,
                                          style: TextStyle(
                                            color: ink,
                                            fontSize: 15,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          e.$4,
                                          style: TextStyle(
                                            color: muted,
                                            fontSize: 13,
                                            height: 1.28,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  RotatedBox(
                                    quarterTurns: 3,
                                    child: Mark(
                                      I.chevron_down,
                                      color: muted,
                                      size: 16,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (failed)
                  Text(
                    'Открой настройки Android → Приложения → Специальный доступ → Поверх других приложений.',
                    style: TextStyle(color: muted, fontSize: 13),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
