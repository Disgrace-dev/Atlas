part of 'main.dart';

class SearchOptions extends StatefulWidget {
  final String draft;
  const SearchOptions(this.prefs, this.draft, {super.key});
  final SharedPreferences prefs;
  @override
  State<SearchOptions> createState() => _SearchOptionsState();
}

class _SearchOptionsState extends State<SearchOptions> {
  late final term = TextEditingController(text: widget.draft);
  late final topics = widget.prefs.getStringList('topics55') ?? [];
  late final watch = (jsonDecode(
    widget.prefs.getString('watch55') ?? '[]',
  ) as List).cast<Json>().toList();
  late int depth = widget.prefs.getInt('depth55') ?? 1;
  String note = '';
  bool loading = false;
  @override
  void initState() {
    super.initState();
    if (watch.isNotEmpty) updatePrices();
  }

  @override
  void dispose() {
    term.dispose();
    super.dispose();
  }

  Future<void> save() async {
    await widget.prefs.setString('watch55', jsonEncode(watch));
  }

  Future<void> updatePrices([String? url]) async {
    if (loading) return;
    setState(() {
      loading = true;
      note = '';
    });
    try {
      if (url != null) {
        if (watch.length >= 12) throw 'Можно отслеживать до 12 товаров';
        if (!publicLink(Uri.parse(url))) throw 'Введите HTTPS-ссылку на товар';
        if (!watch.any((e) => e['url'] == url)) {
          watch.add({'url': url, 'title': Uri.parse(url).host});
        }
      }
      for (var i = 0; i < watch.length && mounted; i += 3) {
        await Future.wait(
          watch.skip(i).take(3).map((w) async {
            try {
              final info = await article(w['url']);
              if (info['price'] == null) throw const FormatException();
              if (w['price'] != info['price']) w['before'] = w['price'];
              w['price'] = info['price'];
              w['title'] = info['title'];
              w['ok'] = true;
              w['date'] = DateTime.now().toString().substring(0, 16);
            } catch (_) {
              w['ok'] = false;
            }
          }),
        );
      }
      await save();
    } catch (e) {
      note = e is String ? e : 'Не удалось проверить ссылку';
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void query(String command, [String? topic]) {
    final q = topic ?? term.text.trim();
    if (q.isEmpty || command == 'Перескажи' && !q.startsWith('https://')) {
      setState(() => note = 'Введите запрос или HTTPS-ссылку выше');
      return;
    }
    Navigator.pop(context, '$command: $q');
  }

  Widget title(String s) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 9),
    child: Text(
      s,
      style: TextStyle(color: ink, fontSize: 19, fontWeight: FontWeight.w700),
    ),
  );
  Widget row(String icon, String s, VoidCallback f) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: routeRow(icon, s, f),
  );
  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: AnimatedPadding(
      duration: const Duration(milliseconds: 210),
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .65,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(17, 4, 17, 40),
          children: [
            title('Поиск в сети'),
            TextField(
              controller: term,
              maxLines: 3,
              minLines: 1,
              style: TextStyle(color: ink),
              decoration: InputDecoration(
                filled: true,
                fillColor: choiceTrack,
                hintText: 'Запрос, тема или ссылка',
                hintStyle: TextStyle(color: muted),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(22),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            if (note.isNotEmpty) Text(note, style: TextStyle(color: blue)),
            const SizedBox(height: 18),
            OptionStrip('Глубина поиска', ['До 2', 'До 4', 'До 7'], depth, (i) {
              setState(() => depth = i);
              widget.prefs.setInt('depth55', i);
            }),
            Text(
              'Выберите число источников. Поисковый сайт получит запрос, а OpenRouter — фрагменты страниц для сводки.',
              style: TextStyle(color: muted),
            ),
            const SizedBox(height: 12),
            row(
              I.search,
              'Проверить по источникам',
              () => query('Проверь по источникам'),
            ),
            row(I.link, 'Пересказать статью', () => query('Перескажи')),
            row(I.search, 'Сравнить цены', () => query('Сравни цены')),
            title('Новости'),
            row(I.search, 'Найти новости', () => query('Новости')),
            row(I.add, 'Сохранить тему из поля', () {
              final v = term.text.trim();
              if (v.isEmpty || v.length > 100) {
                setState(() => note = 'Введите тему до 100 знаков');
                return;
              }
              setState(() {
                if (!topics.contains(v)) topics.add(v);
                term.clear();
              });
              widget.prefs.setStringList('topics55', topics);
            }),
            Wrap(
              spacing: 7,
              children: [
                for (final t in topics)
                  InputChip(
                    label: Text(t, overflow: TextOverflow.ellipsis),
                    onPressed: () => query('Новости', t),
                    onDeleted: () {
                      setState(() => topics.remove(t));
                      widget.prefs.setStringList('topics55', topics);
                    },
                  ),
              ],
            ),
            title('Отслеживание цен'),
            Text(
              'Цены проверяются при открытии этого раздела и вручную. Вставьте прямую ссылку на товар.',
              style: TextStyle(color: muted),
            ),
            if (loading)
              LinearProgressIndicator(color: blue)
            else ...[
              row(
                I.add,
                'Следить за товаром',
                () => updatePrices(term.text.trim()),
              ),
              if (watch.isNotEmpty)
                row(I.search, 'Проверить цены', () => updatePrices()),
            ],
            for (final w in watch)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(w['title'], style: TextStyle(color: ink)),
                subtitle: Text(
                  [
                    if (w['before'] != null) "${w['before']} →",
                    w['price'],
                    w['date'],
                    if (w['ok'] == false) 'Нет свежей цены',
                  ].whereType<String>().join('  '),
                  style: TextStyle(color: blue),
                ),
                trailing: iconTap(
                  'Удалить',
                  I.trash,
                  loading
                      ? null
                      : () {
                          setState(() => watch.remove(w));
                          save();
                        },
                  color: muted,
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class AndroidActions extends StatefulWidget {
  const AndroidActions({super.key});
  @override
  State<AndroidActions> createState() => _AndroidActionsState();
}

class _AndroidActionsState extends State<AndroidActions> {
  String week = '';
  Future<void> android(String action) async {
    try {
      final v = await phone.invokeMethod(action);
      if (!mounted) return;
      setState(() {
        if (action == 'weekAgenda') {
          week = v?.toString() ?? 'Проверьте доступ к календарю';
        }
        if (action == 'tilePin') {
          week = switch (v) {
            1 || 2 => 'Плитка доступна в шторке Android.',
            -1 => 'Раскройте шторку и добавьте «Атлас» через редактирование плиток.',
            _ => 'Плитка не добавлена.',
          };
        }
      });
    } catch (_) {
      if (mounted) {
        setState(() => week = 'Действие недоступно на этом устройстве');
      }
    }
  }

  Widget title(String s) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 9),
    child: Text(
      s,
      style: TextStyle(color: ink, fontSize: 19, fontWeight: FontWeight.w700),
    ),
  );
  Widget row(String icon, String s, VoidCallback f) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: routeRow(icon, s, f),
  );
  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(17, 4, 17, 25),
      children: [
        title('Android'),
        row(I.calendar, 'События на семь дней', () => android('weekAgenda')),
        row(I.add, 'Добавить событие', () => android('eventEditor')),
        row(I.calendar, 'Открыть календарь', () => android('calendarView')),
        row(I.system, 'Добавить плитку Атласа', () => android('tilePin')),
        if (week.isNotEmpty)
          Text(week, style: TextStyle(color: ink, height: 1.45)),
      ],
    ),
  );
}

class ReplySequence extends StatefulWidget {
  const ReplySequence(
    this.row,
    this.text, {
    this.footer,
    super.key,
    required this.onStep,
    required this.fresh,
    required this.typing,
    required this.style,
    required this.prefs,
    required this.start,
  });
  final Widget? footer;
  final Json row;
  final String text;
  final bool fresh;
  final int typing, start;
  final TextStyle style;
  final Personal prefs;
  final VoidCallback onStep;
  @override
  State<ReplySequence> createState() => _ReplySequenceState();
}

class _ReplySequenceState extends State<ReplySequence>
    with SingleTickerProviderStateMixin {
  static final shown = Expando<bool>('revealed');
  late final bool fresh;
  late bool complete;
  late final List refs;
  late final AnimationController cards;
  @override
  void initState() {
    super.initState();
    refs = widget.row['refs'] ?? const [];
    fresh = widget.fresh && shown[widget.row] != true;
    shown[widget.row] = true;
    complete =
        !fresh ||
        widget.typing == 0 ||
        widget.text.isEmpty ||
        widget.start >= previewText(widget.text).length ||
        widget.text.contains('```') ||
        widget.text.contains('|') ||
        widget.text.contains(r'$');
    cards = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: 320 + max(0, refs.length - 1) * 155),
      value: fresh ? 0 : 1,
    );
    if (complete && fresh && (refs.isNotEmpty || widget.footer != null)) {
      cards.forward();
    }
    cards.addListener(widget.onStep);
  }

  void finish() {
    if (!mounted || complete) return;
    setState(() => complete = true);
    if (refs.isNotEmpty || widget.footer != null) cards.forward();
    widget.onStep();
  }

  @override
  void dispose() {
    cards.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final words = widget.typing == 2;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!complete)
          WordAnswer(
            widget.text,
            widget.style,
            onStep: widget.onStep,
            done: finish,
            byWord: words,
            interval: widget.prefs.interval(words),
            budget: widget.prefs.budget(words),
            start: widget.start,
          )
        else
          Answer(widget.text, style: widget.style),
        if (complete && refs.isNotEmpty)
          SourceCards(refs, progress: cards)
        else if (complete)
          Sources(widget.text),
        if (complete && widget.footer != null)
          AnimatedBuilder(
            animation: cards,
            child: Align(alignment: Alignment.centerLeft, child: widget.footer),
            builder: (_, child) {
              final t = Curves.easeOutCubic.transform(cards.value);
              return ClipRect(
                child: Align(
                  alignment: Alignment.topLeft,
                  heightFactor: t,
                  child: Opacity(
                    opacity: t,
                    child: Transform.translate(
                      offset: Offset(0, 7 * (1 - t)),
                      child: child,
                    ),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}

class SourceCards extends StatelessWidget {
  const SourceCards(this.items, {super.key, required this.progress});
  final List items;
  final Animation<double> progress;
  @override
  Widget build(BuildContext context) {
    final total = 320 + 155 * (items.length - 1);
    return Column(
      children: [
        for (final (i, item) in items.indexed)
          _SourceTile(
            i,
            item,
            progress.drive(
              CurveTween(
                curve: Interval(
                  i * 155 / total,
                  (i * 155 + 320) / total,
                  curve: Curves.easeOutCubic,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _SourceTile extends StatelessWidget {
  const _SourceTile(this.index, this.r, this.t);
  final int index;
  final Json r;
  final Animation<double> t;
  @override
  Widget build(BuildContext context) {
    final url = r['url'] as String;
    final host = Uri.parse(url).host.replaceFirst(RegExp(r'^www\.'), '');
    return AnimatedBuilder(
      animation: t,
      builder: (_, child) => t.value == 0
          ? const SizedBox.shrink()
          : SizeTransition(
              sizeFactor: t,
              alignment: Alignment.topCenter,
              child: FadeTransition(
                opacity: t,
                child: SlideTransition(
                  position: t.drive(
                    Tween(begin: const Offset(0, .35), end: Offset.zero),
                  ),
                  child: child,
                ),
              ),
            ),
      child: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Press(
          () async {
            if (await confirm(context, 'Открыть источник?', url, 'Открыть') ==
                true) {
              try {
                await phone.invokeMethod('browse', url);
              } catch (_) {
                if (context.mounted) {
                  ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                    const SnackBar(content: Text('Браузер недоступен')),
                  );
                }
              }
            }
          },
          Container(
            decoration: BoxDecoration(
              color: ink.withValues(alpha: .055),
              borderRadius: BorderRadius.circular(15),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            child: Row(
              children: [
                Text(
                  '${index + 1}',
                  style: TextStyle(
                    color: blue,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        r['title'],
                        style: TextStyle(
                          color: ink,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                      ),
                      Text(
                        [host, if (r['price'] != null) r['price']].join(' · '),
                        style: TextStyle(color: muted, fontSize: 12),
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Mark(I.link, color: blue, size: 15),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
