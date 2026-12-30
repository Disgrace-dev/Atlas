import 'package:flutter/semantics.dart' show CustomSemanticsAction;

import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'orb.dart';

class QuoteSwipe extends StatefulWidget {
  const QuoteSwipe({super.key, required this.quote, required this.child});
  final Widget child;
  final VoidCallback quote;
  @override
  State<QuoteSwipe> createState() => _QuoteSwipeState();
}

class _QuoteSwipeState extends State<QuoteSwipe> {
  double distance = 0;
  bool active = false;
  Offset? origin;
  Duration? down;
  void reset() => setState(() {
    active = false;
    distance = 0;
  });
  @override
  Widget build(BuildContext context) => Semantics(
    customSemanticsActions: {
      const CustomSemanticsAction(label: 'Цитировать'): widget.quote,
    },
    child: Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (e) {
        origin = e.position;
        down = e.timeStamp;
      },
      onPointerMove: (e) {
        if (origin == null) return;
        final delta = e.position - origin!;
        if (delta.dy.abs() > 24 && delta.dy.abs() > delta.dx.abs() ||
            (!active && (e.timeStamp - down!).inMilliseconds > 450)) {
          origin = null;
          reset();
          return;
        }
        if (delta.dx.abs() < 9 && !active) return;
        final before = distance.abs();
        setState(() {
          active = true;
          distance = delta.dx.clamp(-92.0, 92.0);
        });
        if (before < 54 && distance.abs() >= 54) {
          HapticFeedback.selectionClick();
        }
      },
      onPointerCancel: (_) {
        origin = null;
        reset();
      },
      onPointerUp: (_) {
        origin = null;
        if (distance.abs() >= 54) widget.quote();
        reset();
      },
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (distance != 0)
            Align(
              alignment: distance < 0
                  ? Alignment.centerRight
                  : Alignment.centerLeft,
              child: Opacity(
                opacity: (distance.abs() / 54).clamp(0, 1),
                child: Icon(Icons.reply_rounded, color: blue, size: 25),
              ),
            ),
          AnimatedContainer(
            duration: active || MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 380),
            curve: Curves.easeOutBack,
            transform: Matrix4.translationValues(distance * .84, 0, 0),
            child: widget.child,
          ),
        ],
      ),
    ),
  );
}

class QuoteStrip extends StatelessWidget {
  const QuoteStrip(this.quote, {super.key, this.remove, this.bubble = false});
  final Map quote;
  final VoidCallback? remove;
  final bool bubble;
  @override
  Widget build(BuildContext context) {
    final color = bubble ? Colors.white : blue;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: color.withValues(alpha: .115),
      ),
      margin: EdgeInsets.only(bottom: bubble ? 7 : 0),
      padding: const EdgeInsets.fromLTRB(12, 9, 8, 9),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 34,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  quote['author'],
                  style: TextStyle(
                    color: color,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  quote['text'],
                  maxLines: bubble ? 3 : 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: bubble ? Colors.white : ink,
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
          if (remove != null)
            Semantics(
              label: 'Убрать цитату',
              button: true,
              child: Press(
                remove!,
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: MotionIcon(I.xmark_circle, size: 22, color: muted),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

Future<void> showDocument(
  BuildContext context,
  Map<String, String> file,
) async {
  final pages = <Uint8List>[
    for (int i = 0; i < 6; i++)
      if (file['page$i'] != null) base64Decode(file['page$i']!),
  ];
  final text = file['text'];
  if (pages.isEmpty && text == null) return;
  var index = 0;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: paper,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
    ),
    builder: (ctx) => StatefulBuilder(
      builder: (c, update) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(c).height * .77,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 12, 10),
                child: Row(
                  children: [
                    MotionIcon(I.file, color: blue, size: 22),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        file['name'] ?? 'Документ',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: ink,
                          fontWeight: FontWeight.w600,
                          fontSize: 17,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pop(c),
                      child: const Text('Готово'),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: pages.isEmpty
                    ? SingleChildScrollView(
                        padding: const EdgeInsets.all(20),
                        child: SelectableText(
                          text!,
                          style: TextStyle(
                            color: ink,
                            fontSize: 17,
                            height: 1.55,
                          ),
                        ),
                      )
                    : PageView.builder(
                        itemCount: pages.length,
                        onPageChanged: (v) => update(() => index = v),
                        itemBuilder: (_, i) => Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: InteractiveViewer(
                            maxScale: 6,
                            child: Image.memory(pages[i], fit: BoxFit.contain),
                          ),
                        ),
                      ),
              ),
              if (pages.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    '${index + 1} из ${pages.length}',
                    style: TextStyle(color: muted),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

class ModeTransition extends StatelessWidget {
  const ModeTransition(this.child, {super.key});
  final Widget child;
  @override
  Widget build(BuildContext context) => AnimatedSize(
    duration: Duration(
      milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 390,
    ),
    curve: Curves.easeOutCubic,
    alignment: Alignment.bottomCenter,
    child: AnimatedSwitcher(
      duration: Duration(
        milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 310,
      ),
      transitionBuilder: (w, a) => FadeTransition(
        opacity: a,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, .28),
            end: Offset.zero,
          ).animate(CurvedAnimation(parent: a, curve: Curves.easeOutBack)),
          child: w,
        ),
      ),
      child: child,
    ),
  );
}
