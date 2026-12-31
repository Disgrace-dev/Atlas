import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'orb.dart';

typedef Message = Map<String, dynamic>;

class ChatShelf extends StatefulWidget {
  const ChatShelf(this.messages, this.changed, this.remove, {super.key});
  final List<Message> messages;
  final VoidCallback changed;
  final void Function(Set<Message>) remove;
  @override
  State<ChatShelf> createState() => _Shelf();
}

class _Shelf extends State<ChatShelf> {
  Future<void> export() async {
    final type = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: paper,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final ext in ['PDF', 'TXT'])
              ListTile(
                title: Text('Сохранить переписку · $ext'),
                onTap: () => Navigator.pop(c, ext.toLowerCase()),
              ),
          ],
        ),
      ),
    );
    if (type == null || !mounted) return;
    final text = widget.messages
        .where((m) => ['user', 'assistant'].contains(m['role']))
        .map((r) => '${r['role'] == 'user' ? 'Вы' : 'Атлас'}\n${r['text']}')
        .join('\n\n');
    if (text.length > 180000) {
      setState(() => notice = 'Чат слишком большой для экспорта.');
      return;
    }
    try {
      final result = await const MethodChannel('jarvis/actions')
          .invokeMethod<String>('chat_$type', {'text': text});
      if (mounted) setState(() => notice = result);
    } catch (_) {
      if (mounted) setState(() => notice = 'Не удалось сохранить файл');
    }
  }

  String? notice;
  String query = '';
  bool pins = false;
  final selection = <Message>{};
  @override
  Widget build(BuildContext context) {
    final items = widget.messages.reversed
        .where(
          (r) =>
              ['assistant', 'user'].contains(r['role']) &&
              (!pins || r['pinned'] == true) &&
              r['text'].toString().toLowerCase().contains(query),
        )
        .toList();
    return AnimatedPadding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      duration: const Duration(milliseconds: 170),
      curve: Curves.easeOutCubic,
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * .74,
          child: Column(
            children: [
              if (notice != null) Text(notice!, style: TextStyle(color: blue)),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 12, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        selection.isEmpty
                            ? 'Сообщения'
                            : 'Выбрано · ${selection.length}',
                        style: TextStyle(
                          color: ink,
                          fontWeight: FontWeight.w700,
                          fontSize: 21,
                        ),
                      ),
                    ),
                    if (selection.isEmpty)
                      IconButton(
                        tooltip: 'Экспорт переписки',
                        onPressed: export,
                        icon: Mark(I.share, size: 20, color: ink),
                      ),
                    if (selection.isEmpty)
                      IconButton(
                        tooltip: 'Закреплённые',
                        onPressed: () => setState(() => pins = !pins),
                        icon: Mark(I.pin, size: 22, color: pins ? blue : ink),
                      )
                    else ...[
                      IconButton(
                        tooltip: 'Скопировать',
                        onPressed: () async {
                          await Clipboard.setData(
                            ClipboardData(
                              text: widget.messages
                                  .where(selection.contains)
                                  .map((v) => v['text'])
                                  .join('\n\n'),
                            ),
                          );
                          if (mounted) setState(selection.clear);
                        },
                        icon: Mark(I.doc_on_doc, size: 21, color: blue),
                      ),
                      IconButton(
                        tooltip: 'Удалить',
                        onPressed: () {
                          Navigator.pop(context);
                          widget.remove(selection);
                        },
                        icon: const Mark(
                          I.trash,
                          size: 21,
                          color: Colors.redAccent,
                        ),
                      ),
                    ],
                    IconButton(
                      tooltip: 'Закрыть',
                      onPressed: () => Navigator.pop(context),
                      icon: Mark(I.close, size: 22, color: ink),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TextField(
                  onChanged: (s) =>
                      setState(() => query = s.trim().toLowerCase()),
                  style: TextStyle(color: ink),
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: muted.withValues(alpha: .09),
                    prefixIcon: Mark(I.search, size: 20, color: muted),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(26),
                      borderSide: BorderSide.none,
                    ),
                    hintText: 'Поиск по переписке',
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: items.isEmpty
                    ? Center(
                        child: Text(
                          pins
                              ? 'Нет закреплённых сообщений'
                              : 'Совпадений нет',
                          style: TextStyle(color: muted),
                        ),
                      )
                    : ListView.builder(
                        physics: const BouncingScrollPhysics(),
                        itemCount: items.length,
                        itemBuilder: (_, i) {
                          final r = items[i], yes = selection.contains(r);
                          return ListTile(
                            selected: yes,
                            selectedTileColor: blue.withValues(alpha: .08),
                            onTap: () => setState(() {
                              if (!selection.remove(r)) selection.add(r);
                            }),
                            title: Text(
                              r['role'] == 'user' ? 'Вы' : 'Атлас',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: blue,
                              ),
                            ),
                            subtitle: Text(
                              r['text'],
                              style: TextStyle(fontSize: 16, color: ink),
                            ),
                            trailing: IconButton(
                              tooltip: 'Закрепить',
                              onPressed: () {
                                setState(
                                  () => r['pinned'] = r['pinned'] != true,
                                );
                                widget.changed();
                              },
                              icon: Mark(
                                I.pin,
                                color: r['pinned'] == true ? blue : muted,
                                size: 19,
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ChatLine extends StatelessWidget {
  const ChatLine(this.row, this.child, this.deleting, {super.key});
  final Message row;
  final Widget child;
  final bool deleting;
  @override
  Widget build(BuildContext context) {
    final link = RegExp(r'https?://[^\s<>\])]+').firstMatch(row['text'])?[0];
    final uri = link == null ? null : Uri.tryParse(link);
    return TweenAnimationBuilder<double>(
      duration: Duration(
        milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 330,
      ),
      curve: Curves.easeInOutCubic,
      tween: Tween(begin: 1, end: deleting ? 0 : 1),
      builder: (_, v, w) => ClipRect(
        child: Align(
          heightFactor: v,
          child: Transform.translate(
            offset: Offset(38 * (1 - v), 0),
            child: Opacity(opacity: v, child: w),
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: row['role'] == 'user'
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          if (row['pinned'] == true)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Закреплено',
                style: TextStyle(
                  color: blue,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          child,
          if (uri != null && uri.host.isNotEmpty && uri.userInfo.isEmpty)
            Container(
              margin: const EdgeInsets.symmetric(vertical: 6),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: surfaceStyle(18),
              child: Row(
                children: [
                  Mark(I.link, size: 22, color: blue),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          uri.host,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: ink,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          uri.path.isEmpty ? 'Главная страница' : uri.path,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: muted, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Скопировать ссылку',
                    onPressed: () =>
                        Clipboard.setData(ClipboardData(text: link!)),
                    icon: Mark(I.doc_on_doc, size: 18, color: blue),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
