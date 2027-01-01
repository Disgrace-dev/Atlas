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
    if (!privateHost(host) ||
        !RegExp(r'^(?:[0-9a-f]{24}|[0-9a-f]{64})$').hasMatch(pin)) {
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

({String host, String pin, String challenge})? linkPayload(String text) {
  final parts = text.split(':');
  if (parts.length != 5 ||
      parts[0] != 'atlas-link' ||
      parts[1] != '1' ||
      !privateHost(parts[2]) ||
      !RegExp(r'^[a-f0-9]{64}$').hasMatch(parts[3]) ||
      !RegExp(r'^[a-f0-9]{32}$').hasMatch(parts[4])) {
    return null;
  }
  return (host: parts[2], pin: parts[3], challenge: parts[4]);
}

class LinkSheet extends StatefulWidget {
  const LinkSheet({super.key});
  @override
  State<LinkSheet> createState() => _LinkSheetState();
}

class _LinkSheetState extends State<LinkSheet> with WidgetsBindingObserver {
  AtlasPeer? peer;
  Json? info;
  bool working = false, scan = false, preview = false;
  MethodChannel? camera;
  String status = '';
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    go(() async {
      peer = await AtlasPeer.load();
      if (!mounted) return;
      if (peer == null) {
        await begin();
      } else {
        await refresh();
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    camera?.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (preview) {
      unawaited(
        camera
            ?.invokeMethod<void>(
              state == AppLifecycleState.resumed ? 'start' : 'stop',
            )
            .catchError((Object _) {}),
      );
    }
  }

  Future<void> begin() async {
    scan = true;
    preview = false;
    status = '';
    final response = await phone.invokeMethod('linkPermission');
    if (!mounted) return;
    if (response != 'ok') {
      status = 'Для сканирования разрешите доступ к камере в Android.';
      return;
    }
    preview = true;
  }

  void created(int id) async {
    final channel = camera = MethodChannel('atlas/qr/$id');
    channel.setMethodCallHandler((call) async {
      if (!mounted || !preview || channel != camera || working) return;
      channel.setMethodCallHandler(null);
      camera = null;
      if (call.method == 'scan') {
        await go(() => pair(call.arguments as String));
      } else {
        setState(() {
          preview = false;
          status = 'Камера недоступна. Закройте другие приложения с камерой.';
        });
      }
    });
    try {
      await channel.invokeMethod('start');
    } on PlatformException {
      if (mounted) {
        setState(() {
          preview = false;
          status = 'Не удалось открыть камеру';
        });
      }
    }
  }

  Future<void> pair(String raw) async {
    preview = false;
    final code = linkPayload(raw);
    if (code == null) throw 'Отсканируйте код из AtlasLink';
    final p = AtlasPeer(
      code.host,
      code.pin,
      peer?.pin == code.pin ? peer!.token : newToken(),
    );
    setState(() => status = 'Сверьте код на ПК   ${p.check}');
    final name = await phone.invokeMethod<String>('linkName') ?? 'Android';
    if (!mounted) return;
    await p.call('pair', {'name': name, 'challenge': code.challenge});
    await p.save();
    peer = p;
    scan = false;
    info = null;
    status = 'Подключено';
    await refresh();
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
  Widget scanner(BuildContext context) {
    final size = min(
      340.0,
      min(
        MediaQuery.sizeOf(context).width - 36,
        MediaQuery.sizeOf(context).height * .57,
      ),
    );
    if (!preview) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!working) row(I.camera, 'Повторить сканирование', begin),
          if (!working && peer != null)
            row(I.close, 'Назад', () async {
              scan = false;
            }),
        ],
      );
    }
    return Center(
      child: SizedBox.square(
        dimension: size,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(26),
          child: Stack(
            fit: StackFit.expand,
            children: [
              const ColoredBox(color: Colors.black),
              AndroidView(viewType: 'atlas/qr', onPlatformViewCreated: created),
              IgnorePointer(
                child: Center(
                  child: Container(
                    width: size * .76,
                    height: size * .76,
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.white, width: 2),
                      borderRadius: BorderRadius.circular(23),
                      boxShadow: const [
                        BoxShadow(
                          spreadRadius: 220,
                          color: Colors.black38,
                          blurStyle: BlurStyle.outer,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * .76,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
        child: AnimatedSize(
          duration: const Duration(milliseconds: 330),
          curve: ease,
          alignment: Alignment.topCenter,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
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
              if (scan)
                scanner(context)
              else if (peer != null) ...[
                title(info?['pc'] ?? 'Компьютер'),
                if (info == null) row(I.link, 'Подключиться снова', refresh),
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
                ],
                row(I.camera, 'Сканировать другой код', begin),
                row(I.close, 'Отключить компьютер', () async {
                  if (!await yes(
                    'Отключить компьютер?',
                    'Ключ будет удалён с телефона. Если ПК недоступен, удали телефон в AtlasLink.',
                    'Отключить',
                  )) {
                    return;
                  }
                  try {
                    await peer!.call('remove');
                  } catch (_) {}
                  await vault.delete(key: 'atlas.link');
                  if (context.mounted) Navigator.pop(context);
                }),
              ] else if (!working)
                row(I.camera, 'Сканировать QR-код', begin),
            ],
          ),
        ),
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
