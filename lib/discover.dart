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

class SourceCards extends StatelessWidget {
  const SourceCards(this.items, {super.key});
  final List items;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final (i, r) in items.indexed)
        Padding(
          padding: const EdgeInsets.only(top: 9),
          child: Press(
            () async {
              final url = r['url'] as String;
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
              width: double.infinity,
              decoration: surfaceStyle(18),
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${i + 1}  ·  ${Uri.parse(r['url']).host}',
                    style: TextStyle(color: blue, fontWeight: FontWeight.w600),
                  ),
                  Text(
                    r['title'],
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: ink),
                  ),
                  if (r['price'] != null)
                    Text(r['price'], style: TextStyle(color: blue)),
                ],
              ),
            ),
          ),
        ),
    ],
  );
}
