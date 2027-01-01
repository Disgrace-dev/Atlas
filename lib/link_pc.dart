part of 'main.dart';

bool privateHost(String s) {
  final ip = io.InternetAddress.tryParse(s);
  if (ip == null || ip.type != io.InternetAddressType.IPv4 || ip.address != s) {
    return false;
  }
  final b = ip.rawAddress;
  return b[0] == 10 ||
      b[0] == 192 && b[1] == 168 ||
      b[0] == 172 && b[1] >= 16 && b[1] <= 31;
}

class AtlasPeer {
  final String host, pin, token;
  AtlasPeer(this.host, this.pin, this.token);
  static Future<AtlasPeer?> load() async {
    final raw = await vault.read(key: 'atlas.link');
    if (raw == null) return null;
    final data = jsonDecode(raw);
    return AtlasPeer(data[0], data[1], data[2]);
  }

  Future<void> save() =>
      vault.write(key: 'atlas.link', value: jsonEncode([host, pin, token]));
  String get check =>
      sha256.convert(utf8.encode(token)).toString().substring(0, 8);
  Future<io.SecureSocket> connect() async {
    if (!privateHost(host) || !RegExp(r'^[0-9a-f]{24}$').hasMatch(pin)) {
      throw 'Проверьте локальный IP и 24 знака отпечатка';
    }
    bool matches(io.X509Certificate c) =>
        sha256.convert(c.der).toString().startsWith(pin);
    final socket = await io.SecureSocket.connect(
      io.InternetAddress(host),
      48761,
      timeout: const Duration(seconds: 6),
      onBadCertificate: matches,
    );
    if (socket.peerCertificate == null || !matches(socket.peerCertificate!)) {
      socket.destroy();
      throw 'Отпечаток компьютера изменился';
    }
    socket.setOption(io.SocketOption.tcpNoDelay, true);
    return socket;
  }

  Future<Json> call(String op, [Json args = const {}]) async {
    final socket = await connect();
    try {
      socket.writeln(jsonEncode({...args, 'token': token, 'op': op}));
      await socket.flush();
      final buf = BytesBuilder(copy: false);
      await for (final chunk in socket.timeout(const Duration(seconds: 100))) {
        if (buf.length + chunk.length > 18000000) {
          throw 'Превышен размер данных';
        }
        final end = chunk.indexOf(10);
        buf.add(end < 0 ? chunk : chunk.sublist(0, end));
        if (end >= 0) {
          final result = jsonDecode(utf8.decode(buf.takeBytes())) as Json;
          if (result['error'] != null) throw result['error'].toString();
          return result;
        }
      }
      throw 'Соединение прервано';
    } finally {
      socket.destroy();
    }
  }
}

String linkError(Object e) => e is PlatformException && e.code == "file"
    ? "Проверьте доступ и размер файла до 12 МБ"
    : e is String
    ? e
    : 'Нет связи. Проверьте адрес, отпечаток и открыто ли окно Атласа на ПК.';
String newToken() {
  final rng = Random.secure();
  return List.generate(
    32,
    (_) => rng.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}

List<Json> syncChat(List<Json> rows) => [
  for (final row in rows.skip(max(0, rows.length - 150)))
    if (['user', 'assistant'].contains(row['role']) &&
        row['skipHistory'] != true &&
        row['text'] is String)
      {
        'role': row['role'],
        'text': row['text'],
        if (row['agent'] == true) 'agent': true,
      },
];

class LinkPage extends StatefulWidget {
  const LinkPage(this.exportData, this.importData, {super.key});
  final Json Function() exportData;
  final Future<void> Function(Json) importData;
  @override
  State<LinkPage> createState() => _LinkPageState();
}

class _LinkPageState extends State<LinkPage> {
  AtlasPeer? peer;
  final address = TextEditingController(),
      fingerprint = TextEditingController(),
      name = TextEditingController(text: 'Мой телефон');
  String status = '';
  bool working = false;
  Json? info;
  final selected = {'chat', 'memory', 'style'};
  static const parts = {
    'chat': 'Чат',
    'memory': 'Память',
    'style': 'Оформление',
  };
  @override
  void initState() {
    super.initState();
    go(() async {
      peer = await AtlasPeer.load();
      if (peer != null) {
        address.text = peer!.host;
        await refresh();
      }
    });
  }

  @override
  void dispose() {
    for (final c in [address, fingerprint, name]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> go(Future<void> Function() task) async {
    if (working) return;
    setState(() {
      working = true;
      status = '';
    });
    try {
      await task();
    } catch (e) {
      status = linkError(e);
    } finally {
      if (mounted) setState(() => working = false);
    }
  }

  Future<void> refresh() async {
    info = await peer!.call('info');
  }

  Future<bool> yes(
    String title,
    String detail, [
    String action = 'Продолжить',
  ]) async => mounted && await confirm(context, title, detail, action) == true;
  Future<void> pair() async {
    final p = AtlasPeer(
      address.text.trim(),
      fingerprint.text.toLowerCase().replaceAll(RegExp(r'\s'), ''),
      newToken(),
    );
    if (name.text.trim().isEmpty) throw 'Введите название устройства';
    setState(() => status = 'Сверьте код на ПК   ${p.check}');
    await p.call('pair', {'name': name.text.trim()});
    await p.save();
    peer = p;
    status = 'Подключено';
    await refresh();
  }

  Future<void> forget() async {
    await vault.delete(key: 'atlas.link');
    peer = null;
    info = null;
    status = 'Подключение удалено';
  }

  Future<void> sync(bool send) async {
    if (selected.isEmpty) throw 'Выберите данные';
    final data = send
        ? widget.exportData()
        : jsonDecode((await peer!.call('pull'))['data'] ?? '{}') as Json;
    final subset = {
      for (final k in selected)
        if (data.containsKey(k)) k: data[k],
    };
    if (subset.isEmpty) throw 'В копии нет выбранных данных';
    final labels = subset.keys.map((k) => parts[k]).join(' · ');
    if (!await yes(
      send ? 'Заменить копию на ПК?' : 'Заменить данные на устройстве?',
      send
          ? '$labels\n\nПредыдущая копия будет заменена. Её смогут получить все подключённые устройства.'
          : '$labels\n\nМестные данные в этих разделах будут заменены. Другие разделы сохранятся.',
      'Заменить',
    )) {
      return;
    }
    if (send) {
      await peer!.call('push', {'data': jsonEncode(subset)});
    } else {
      await widget.importData(subset);
    }
    status = 'Готово · $labels';
    await refresh();
  }

  Future<void> files(bool send) async {
    if (send) {
      final f = await phone.invokeMapMethod<String, dynamic>('linkFile');
      if (f == null) return;
      if (mounted) setState(() => status = 'Выберите место сохранения на ПК');
      await peer!.call('send', {
        'name': f['name'],
        'data': base64Encode(f['data']),
      });
    } else {
      setState(() => status = 'Выберите файл на компьютере');
      final file = await peer!.call('receive');
      if (!mounted ||
          await phone.invokeMethod<bool>('linkSave', {
                'name': file['name'],
                'data': base64Decode(file['data']),
              }) !=
              true) {
        return;
      }
    }
    status = 'Файл передан';
  }

  Widget field(String label, TextEditingController c) => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: TextField(
      autocorrect: false,
      enableSuggestions: false,
      keyboardType: c == address
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
      controller: c,
      enabled: !working,
      maxLength: 48,
      style: TextStyle(color: ink),
      decoration: InputDecoration(
        labelText: label,
        filled: true,
        fillColor: choiceTrack,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(20),
          borderSide: BorderSide.none,
        ),
        counterText: '',
        labelStyle: TextStyle(color: muted),
      ),
    ),
  );
  Widget row(String icon, String label, Future<void> Function() task) =>
      Padding(
        padding: const EdgeInsets.only(top: 9),
        child: routeRow(icon, label, () => go(task)),
      );
  Widget title(String text) => Padding(
    padding: const EdgeInsets.only(top: 22, bottom: 7),
    child: Text(
      text,
      style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: ink),
    ),
  );
  Widget caption(String text) =>
      Text(text, style: TextStyle(color: muted, fontSize: 14, height: 1.38));
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: paper,
    appBar: AppBar(
      leading: iconTap('Закрыть', I.close, () => Navigator.pop(context)),
      backgroundColor: paper,
      foregroundColor: ink,
      title: const Text('Устройства'),
    ),
    body: SafeArea(
      child: Column(
        children: [
          if (working) LinearProgressIndicator(color: blue),
          if (status.isNotEmpty)
            Padding(
              padding: const EdgeInsets.all(14),
              child: Text(
                status,
                style: TextStyle(color: ink, fontWeight: FontWeight.w600),
              ),
            ),
          Expanded(
            child: AbsorbPointer(
              absorbing: working,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(19, 2, 19, 40),
                children: [
                  if (peer == null) ...[
                    title('Компьютер с Windows'),
                    caption(
                      'Откройте AtlasLink.exe на ПК в той же сети и нажмите «Подключить устройство». Введите адрес и отпечаток из окна на компьютере.',
                    ),
                    field('Название устройства', name),
                    field('IP компьютера', address),
                    field('Отпечаток · 24 знака', fingerprint),
                    const SizedBox(height: 8),
                    row(I.link, 'Подключить', pair),
                    row(I.system, 'AtlasLink для Windows', () async {
                      await phone.invokeMethod(
                        'browse',
                        'https://github.com/Disgrace-dev/Atlas/releases/tag/v5.5.0',
                      );
                    }),
                  ] else ...[
                    title(info?['pc'] ?? 'Компьютер'),
                    field('IP компьютера', address),
                    row(I.link, 'Обновить подключение', () async {
                      final p = AtlasPeer(
                        address.text.trim(),
                        peer!.pin,
                        peer!.token,
                      );
                      info = await p.call('info');
                      await p.save();
                      peer = p;
                    }),
                    if (info != null) ...[
                      row(I.system, 'Тачпад и клавиатура', () async {
                        setState(() => status = 'Разрешите ввод на компьютере');
                        await peer!.call('control');
                        status = '';
                        if (!context.mounted) return;
                        try {
                          await Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) => TouchPad(peer!),
                            ),
                          );
                        } finally {
                          await peer!.call('stop');
                        }
                      }),
                      for (final app in info!['apps'])
                        row(I.bolt, 'Запустить · $app', () async {
                          await peer!.call('start', {'app': app});
                          status = 'Программа запущена';
                        }),
                      if ((info!['apps'] as List).isEmpty)
                        caption(
                          'Добавьте разрешённые программы в AtlasLink. Голосовая команда — «Запусти на ПК Firefox».',
                        ),
                      for (final action in pcActions.entries)
                        row(I.system, action.value, () async {
                          if (await yes(
                            '${action.value}?',
                            'Сохраните работу на компьютере.',
                          )) {
                            await peer!.call(action.key);
                            status = 'Команда принята';
                          }
                        }),
                      title('Файлы · до 12 МБ'),
                      row(I.file, 'Отправить на компьютер', () => files(true)),
                      row(I.file, 'Получить с компьютера', () => files(false)),
                      title('Синхронизация'),
                      caption(
                        info!['updated'] ?? 'Пока нет копии на компьютере',
                      ),
                      caption(
                        'Выберите разделы и отправьте копию. На другом устройстве нажмите «Получить копию». Передаётся до 150 последних сообщений без вложений.',
                      ),
                      Wrap(
                        spacing: 6,
                        children: [
                          for (final k in parts.keys)
                            FilterChip(
                              label: Text(parts[k]!),
                              selected: selected.contains(k),
                              selectedColor: blue.withValues(alpha: .21),
                              onSelected: (v) => setState(() {
                                if (v) {
                                  selected.add(k);
                                } else {
                                  selected.remove(k);
                                }
                              }),
                            ),
                        ],
                      ),
                      row(I.arrow_up, 'Отправить копию', () => sync(true)),
                      row(I.link, 'Получить копию', () => sync(false)),
                      if (info!['updated'] != null)
                        row(I.trash, 'Удалить копию с ПК', () async {
                          if (await yes(
                            'Удалить копию?',
                            'Данные телефонов сохранятся.',
                          )) {
                            await peer!.call('clear');
                            await refresh();
                          }
                        }),
                      title('Подключённые устройства'),
                      for (final d in info!['devices'])
                        row(
                          I.close,
                          "${d['name']}${d['self'] ? ' · это устройство' : ''}",
                          () async {
                            if (await yes(
                              'Отключить устройство?',
                              d['name'],
                              'Отключить',
                            )) {
                              await peer!.call('remove', {'id': d['id']});
                              if (d['self']) {
                                await forget();
                              } else {
                                await refresh();
                              }
                            }
                          },
                        ),
                    ],
                    row(I.trash, 'Забыть подключение здесь', () async {
                      if (await yes(
                        'Удалить ключ с телефона?',
                        'Для отзыва доступа удалите устройство также в AtlasLink.',
                      )) {
                        await forget();
                      }
                    }),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

const pcActions = {
  'lock': 'Заблокировать ПК',
  'restart': 'Перезагрузить ПК',
  'off': 'Выключить ПК',
};

class TouchPad extends StatefulWidget {
  const TouchPad(this.peer, {super.key});
  final AtlasPeer peer;
  @override
  State<TouchPad> createState() => _TouchState();
}

class _TouchState extends State<TouchPad> {
  final typing = TextEditingController();
  io.SecureSocket? socket;
  StreamIterator<String>? replies;
  bool sending = false;
  Offset delta = Offset.zero;
  final queue = <Json>[];
  String error = '';
  void close() {
    socket?.destroy();
    socket = null;
    replies = null;
  }

  @override
  void dispose() {
    close();
    typing.dispose();
    super.dispose();
  }

  Future<void> pad(String kind, [Json args = const {}]) async {
    if (kind != 'move' && queue.length < 30) queue.add({'kind': kind, ...args});
    if (sending) return;
    sending = true;
    try {
      while (mounted && (delta != Offset.zero || queue.isNotEmpty)) {
        final v = delta;
        delta = Offset.zero;
        final next = v == Offset.zero
            ? queue.removeAt(0)
            : {'kind': 'move', 'x': v.dx.round(), 'y': v.dy.round()};
        if (socket == null) {
          final s = await widget.peer.connect();
          if (!mounted) {
            s.destroy();
            return;
          }
          socket = s;
          replies = StreamIterator(
            s
                .cast<List<int>>()
                .transform(utf8.decoder)
                .transform(const LineSplitter()),
          );
        }
        socket!.writeln(
          jsonEncode({'op': 'pointer', 'token': widget.peer.token, ...next}),
        );
        await socket!.flush();
        if (!await replies!.moveNext().timeout(const Duration(seconds: 3)) ||
            jsonDecode(replies!.current)['ok'] != true) {
          throw 'Сеанс прерван. Вернитесь и откройте тачпад заново.';
        }
        if (error != '' && mounted) setState(() => error = '');
      }
    } catch (e) {
      close();
      queue.clear();
      delta = Offset.zero;
      if (mounted) setState(() => error = linkError(e));
    } finally {
      sending = false;
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: paper,
    appBar: AppBar(
      leading: iconTap('Закрыть', I.close, () => Navigator.pop(context)),
      backgroundColor: paper,
      foregroundColor: ink,
      title: const Text('Тачпад · 5 минут'),
    ),
    body: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            if (error.isNotEmpty) Text(error, style: TextStyle(color: ink)),
            Expanded(
              child: GestureDetector(
                onPanUpdate: (d) {
                  delta += d.delta * 1.6;
                  pad('move');
                },
                onTap: () => pad('left'),
                onLongPress: () => pad('right'),
                child: Container(
                  decoration: surfaceStyle(30),
                  alignment: Alignment.center,
                  child: Text(
                    'Касание · левый клик\nУдержание · правый клик',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: muted),
                  ),
                ),
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                for (final k in {
                  '↑': 'up',
                  '↓': 'down',
                  '⌫': 'back',
                  'Ввод': 'enter',
                }.entries)
                  TextButton(
                    onPressed: () => ['up', 'down'].contains(k.value)
                        ? pad('scroll', {'y': k.value == 'up' ? 120 : -120})
                        : pad(k.value),
                    child: Text(
                      k.key,
                      style: TextStyle(color: blue, fontSize: 19),
                    ),
                  ),
              ],
            ),
            TextField(
              controller: typing,
              maxLength: 500,
              style: TextStyle(color: ink),
              decoration: InputDecoration(
                labelText: 'Ввести на ПК',
                suffixIcon: IconButton(
                  icon: Mark(I.arrow_up, color: blue, size: 20),
                  onPressed: () {
                    pad('text', {'text': typing.text});
                    typing.clear();
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

String? pcCommand(String text) {
  final v = text.toLowerCase().trim().replaceFirst(RegExp(r'[.!?]+$'), '');
  final match = RegExp(
    r'^(выключи|перезагрузи|заблокируй) (?:мой )?(?:компьютер|комп|пк)$',
  ).firstMatch(v);
  if (match != null) {
    return {
      'выключи': 'off',
      'перезагрузи': 'restart',
      'заблокируй': 'lock',
    }[match[1]];
  }
  final app = RegExp(r'^(?:запусти|открой) на (?:пк|компьютере) (.{1,80})$')
      .firstMatch(v)?[1];
  return pcActions.containsKey(app) ? null : app;
}
