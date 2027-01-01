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
    status = await pcTransfer(peer!, send, context, (value) {
      if (mounted) setState(() => status = value);
    });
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
                  row(
                    I.slider_horizontal_3,
                    'Управление ПК',
                    () => remotePanel(
                      context,
                      peer!,
                      (info!['apps'] as List).cast<String>(),
                    ),
                  ),
                  row(I.system, 'Тачпад и клавиатура', () async {
                    setState(() => status = 'Разрешите ввод на компьютере');
                    await openTouch(context, peer!, info!['pc']);
                    status = '';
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
  const TouchPad(this.peer, {super.key, this.name = 'Компьютер'});
  final String name;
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
    timer.cancel();
    point.dispose();
    remaining.dispose();
    focus.dispose();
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

  final point = ValueNotifier<Offset?>(null);
  final remaining = ValueNotifier(300);
  final ends = DateTime.now().add(const Duration(minutes: 5));
  late final Timer timer;
  double wheel = 0;
  bool keyboard = false;
  final focus = FocusNode();
  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      remaining.value = max(
        0,
        (ends.difference(DateTime.now()).inMilliseconds / 1000).ceil(),
      );
      if (remaining.value == 0) {
        timer.cancel();
        close();
        Navigator.maybePop(context);
      }
    });
  }

  void submit() {
    final text = typing.text;
    if (text.isEmpty) return;
    pad('text', {'text': text});
    typing.clear();
    focus.requestFocus();
  }

  Widget keycap(
    String label,
    String command, {
    String? icon,
    bool active = false,
  }) => Press(
    () {
      if (command == 'keyboard') {
        setState(() => keyboard = !keyboard);
        if (keyboard) {
          focus.requestFocus();
        } else {
          focus.unfocus();
        }
      } else {
        pad(command);
      }
    },
    AnimatedContainer(
      duration: const Duration(milliseconds: 190),
      height: 51,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        color: active ? blue : choiceTrack,
      ),
      child: icon == null
          ? Text(
              label,
              style: TextStyle(
                color: active ? Colors.white : ink,
                fontWeight: FontWeight.w600,
                fontSize: 15,
              ),
            )
          : Semantics(
              label: label,
              child: command == "keyboard"
                  ? CustomPaint(
                      size: const Size(25, 19),
                      painter: _KeyboardIcon(active ? Colors.white : blue),
                    )
                  : MotionIcon(
                      icon,
                      color: active ? Colors.white : blue,
                      size: 20,
                    ),
            ),
    ),
  );
  Widget touchArea() => ClipRRect(
    borderRadius: BorderRadius.circular(32),
    child: Container(
      decoration: BoxDecoration(
        border: Border.all(color: blue.withValues(alpha: .21)),
        borderRadius: BorderRadius.circular(32),
        gradient: LinearGradient(
          colors: [Color.alphaBlend(blue.withValues(alpha: .13), tile), tile],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Listener(
              onPointerDown: (e) => point.value = e.localPosition,
              onPointerMove: (e) => point.value = e.localPosition,
              onPointerUp: (_) => point.value = null,
              onPointerCancel: (_) => point.value = null,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onPanUpdate: (d) {
                  delta += d.delta * 1.6;
                  pad('move');
                },
                onTap: () => pad('left'),
                onLongPress: () => pad('right'),
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: _PadGrid(point, blue, ink),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ),
          ),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onVerticalDragStart: (_) => wheel = 0,
            onVerticalDragUpdate: (d) {
              wheel += d.delta.dy;
              final steps = (wheel / 21).truncate();
              if (steps != 0) {
                wheel -= 21 * steps;
                pad('scroll', {'y': -120 * steps});
              }
            },
            child: Semantics(
              label: 'Прокрутка',
              child: Container(
                width: 46,
                margin: const EdgeInsets.symmetric(vertical: 15),
                decoration: BoxDecoration(
                  border: Border(
                    left: BorderSide(color: muted.withValues(alpha: .22)),
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    RotatedBox(
                      quarterTurns: 2,
                      child: Mark(I.chevron_down, color: muted, size: 15),
                    ),
                    Flexible(
                      child: Container(
                        width: 4,
                        height: 49,
                        decoration: BoxDecoration(
                          color: muted.withValues(alpha: .5),
                          borderRadius: BorderRadius.circular(5),
                        ),
                      ),
                    ),
                    Mark(I.chevron_down, color: muted, size: 15),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: paper,
    body: SafeArea(
      child: LayoutBuilder(
        builder: (_, box) {
          final short = box.maxHeight < 390;
          return Padding(
            padding: EdgeInsets.fromLTRB(17, short ? 2 : 12, 17, 10),
            child: Column(
              children: [
                if (box.maxHeight > 230)
                  Row(
                    children: [
                      iconTap(
                        'Закрыть',
                        I.close,
                        () => Navigator.pop(context),
                        circle: true,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Тачпад',
                              style: TextStyle(
                                color: ink,
                                fontSize: 21,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              widget.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: muted, fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 13,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: blue.withValues(alpha: .12),
                          borderRadius: BorderRadius.circular(25),
                        ),
                        child: Row(
                          children: [
                            Mark(I.timer, color: blue, size: 17),
                            const SizedBox(width: 7),
                            ValueListenableBuilder<int>(
                              valueListenable: remaining,
                              builder: (_, v, _) => Text(
                                "${v ~/ 60}:${(v % 60).toString().padLeft(2, '0')}",
                                style: TextStyle(
                                  color: blue,
                                  fontWeight: FontWeight.w600,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                if (error != '')
                  Flexible(
                    flex: 1,
                    child: Text(
                      error,
                      maxLines: 2,
                      style: const TextStyle(color: Colors.redAccent),
                    ),
                  ),
                if (box.maxHeight > 205) ...[
                  SizedBox(height: short ? 6 : 20),
                  Expanded(flex: 6, child: touchArea()),
                  if (!short && box.maxHeight > 510)
                    Padding(
                      padding: const EdgeInsets.only(top: 11, bottom: 3),
                      child: Text(
                        'Касание — клик  ·  Справа — прокрутка',
                        style: TextStyle(color: muted, fontSize: 13),
                      ),
                    ),
                  const SizedBox(height: 12),
                ],
                if (box.maxHeight > 148)
                  Row(
                    children: [
                      Expanded(child: keycap('Левая', 'left')),
                      const SizedBox(width: 8),
                      Expanded(child: keycap('Правая', 'right')),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 58,
                        child: keycap(
                          'Клавиатура',
                          'keyboard',
                          icon: I.text_quote,
                          active: keyboard,
                        ),
                      ),
                    ],
                  ),
                AnimatedSize(
                  duration: const Duration(milliseconds: 230),
                  curve: ease,
                  child: !keyboard
                      ? const SizedBox.shrink()
                      : Padding(
                          padding: const EdgeInsets.only(top: 9),
                          child: Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  focusNode: focus,
                                  controller: typing,
                                  style: TextStyle(color: ink),
                                  maxLength: 500,
                                  onSubmitted: (_) => submit(),
                                  textInputAction: TextInputAction.send,
                                  decoration: InputDecoration(
                                    counterText: '',
                                    hintText: 'Текст на ПК',
                                    hintStyle: TextStyle(color: muted),
                                    filled: true,
                                    fillColor: tile,
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(24),
                                      borderSide: BorderSide.none,
                                    ),
                                    suffixIcon: iconTap(
                                      'Отправить',
                                      I.arrow_up,
                                      submit,
                                      color: blue,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              SizedBox(width: 48, child: keycap('⌫', 'back')),
                              const SizedBox(width: 6),
                              SizedBox(width: 52, child: keycap('↵', 'enter')),
                            ],
                          ),
                        ),
                ),
                if (!keyboard && box.maxHeight <= 148)
                  keycap('Клавиатура', 'keyboard', icon: I.text_quote),
              ],
            ),
          );
        },
      ),
    ),
  );
}

class _PadGrid extends CustomPainter {
  _PadGrid(this.point, this.color, this.ink) : super(repaint: point);
  final ValueNotifier<Offset?> point;
  final Color color, ink;
  @override
  void paint(Canvas canvas, Size size) {
    final dot = Paint()..color = ink.withValues(alpha: .16);
    for (double y = 22; y < size.height - 8; y += 19) {
      for (double x = 22; x < size.width - 8; x += 19) {
        canvas.drawCircle(Offset(x, y), 1, dot);
      }
    }
    final touch = point.value;
    if (touch == null) return;
    canvas.drawCircle(touch, 28, Paint()..color = color.withValues(alpha: .18));
    canvas.drawCircle(
      touch,
      17,
      Paint()
        ..color = color.withValues(alpha: .7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(_PadGrid old) =>
      color != old.color || ink != old.ink || old.point != point;
}

String? pcCommand(String text) {
  final v = text
      .toLowerCase()
      .trim()
      .replaceFirst(RegExp(r'[.!?]+$'), '')
      .replaceFirst(RegExp(r'^(?:атлас[, ]+)?(?:пожалуйста[, ]+)?'), '')
      .replaceAll(RegExp(r'\s+'), ' ');
  const pc = r'(?:пк|комп(?:ьютер)?[еа]?|ноутбук[ае]?)';
  if (RegExp(
    '^(?:покажи )?(?:нагрузку|нагрузка|загрузка|загрузку|производительность) (?:на )?$pc\$',
  ).hasMatch(v)) {
    return '@performance';
  }
  if (RegExp(
    '^(?:покажи |пришли |сделай )?(?:скриншот|экран|снимок экрана) (?:с |на )?$pc\$',
  ).hasMatch(v)) {
    return '@screen';
  }
  if (RegExp('^(?:смени|переключи) окно на $pc\$').hasMatch(v)) {
    return '@switch';
  }
  if (RegExp('^(?:отмени|отменить) (?:таймер )?выключени[ея] $pc\$')
      .hasMatch(v)) {
    return '@cancelPower';
  }
  if (RegExp('^(следующий|предыдущий) слайд(?: на $pc)?\$').hasMatch(v)) {
    return v.startsWith('след') ? '@nextSlide' : '@prevSlide';
  }
  final timer = RegExp(
    '^выключи $pc через (\\d{1,4}) (минут[уы]?|мин|час(?:а|ов)?)\$',
  ).firstMatch(v);
  if (timer != null) {
    return '@time:${int.parse(timer[1]!) * (timer[2]!.startsWith("час") ? 60 : 1)}';
  }
  final mixer = RegExp(
    '^(?:установи |поставь |сделай )?громкость (.+?) на $pc (?:на )?(\\d{1,3})(?:%| процент(?:а|ов)?)?\$',
  ).firstMatch(v);
  if (mixer != null) return '@mix:${mixer[2]}:${mixer[1]}';
  final power = RegExp('^(выключи|перезагрузи|заблокируй) (?:мой )?$pc\$')
      .firstMatch(v);
  if (power != null) {
    return {
      'выключи': 'off',
      'перезагрузи': 'restart',
      'заблокируй': 'lock',
    }[power[1]];
  }
  if (RegExp('^(?:открой |включи |запусти )?тачпад(?: для $pc| на $pc)?\$')
      .hasMatch(v)) {
    return '@pad';
  }
  if (RegExp('^(отправь|передай|скинь) файл на $pc\$').hasMatch(v)) {
    return '@send';
  }
  if (RegExp('^(получи|забери|скачай|возьми) файл с $pc\$').hasMatch(v)) {
    return '@receive';
  }
  if (RegExp(
    '^(?:покажи |какие |список )?(?:программы|приложения|программ|приложений) (?:доступны )?на $pc\$',
  ).hasMatch(v)) {
    return '@apps';
  }
  if (RegExp('^(?:статус|проверь подключение к|подключен ли) $pc\$')
      .hasMatch(v)) {
    return '@info';
  }
  final match = RegExp('^(.+) на $pc\$').firstMatch(v);
  if (match != null) {
    final intent = pcMedia[match[1]];
    if (intent != null) return '@$intent';
  }
  final prefix = RegExp('^(?:запусти|открой) на $pc (.{1,80})\$').firstMatch(v);
  final suffix = RegExp('^(?:запусти|открой) (.{1,80}) на $pc\$').firstMatch(v);
  final app = prefix?[1] ?? suffix?[1];
  if (app == null || app.startsWith('@') || pcActions.containsKey(app)) {
    return null;
  }
  return app;
}

const pcMedia = {
  'прибавь громкость': 'louder',
  'прибавь звук': 'louder',
  'сделай громче': 'louder',
  'сделай тише': 'quieter',
  'громче': 'louder',
  'убавь громкость': 'quieter',
  'убавь звук': 'quieter',
  'тише': 'quieter',
  'переключи звук': 'mute',
  'переключи воспроизведение': 'play',
  'пауза': 'play',
  'поставь музыку на паузу': 'play',
  'продолжи музыку': 'play',
  'следующий трек': 'next',
  'предыдущий трек': 'previous',
};
Future<String> pcTransfer(
  AtlasPeer peer,
  bool send,
  BuildContext context,
  ValueChanged<String> status,
) async {
  if (send) {
    final f = await phone.invokeMapMethod<String, dynamic>('linkFile');
    if (f == null || !context.mounted) return 'Передача отменена.';
    status('Выберите место сохранения на ПК');
    await peer.call('send', {
      'name': f['name'],
      'data': base64Encode(f['data']),
    });
  } else {
    status('Выберите файл на компьютере');
    final file = await peer.call('receive');
    if (!context.mounted ||
        await phone.invokeMethod<bool>('linkSave', {
              'name': file['name'],
              'data': base64Decode(file['data']),
            }) !=
            true) {
      return 'Передача отменена.';
    }
  }
  return 'Файл передан.';
}

Future<void> openTouch(
  BuildContext context,
  AtlasPeer peer,
  String name,
) async {
  await peer.call('control');
  try {
    if (context.mounted) {
      await Navigator.push(
        context,
        MaterialPageRoute<void>(builder: (_) => TouchPad(peer, name: name)),
      );
    }
  } finally {
    await peer.call('stop');
  }
}

class _KeyboardIcon extends CustomPainter {
  final Color color;
  const _KeyboardIcon(this.color);
  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..color = color
      ..strokeWidth = 1.6
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(4)),
      pen,
    );
    for (int row = 0; row < 2; row++) {
      for (int key = 0; key < 5; key++) {
        canvas.drawCircle(Offset(4.5 + 4 * key, 5.5 + 4 * row), .22, pen);
      }
    }
    canvas.drawLine(const Offset(7, 14), const Offset(18, 14), pen);
  }

  @override
  bool shouldRepaint(_KeyboardIcon oldDelegate) => oldDelegate.color != color;
}

const pcExtras = {
  '@switch': 'Переключил окно.',
  '@nextSlide': 'Команда следующего слайда передана.',
  '@prevSlide': 'Команда предыдущего слайда передана.',
  '@cancelPower': 'Таймер выключения отменён.',
  '@performance': '',
  '@screen': '',
};
List<String> resolveApps(String command, List<String> allowed) {
  String find(String name) =>
      allowed
          .where((a) => a.toLowerCase() == name.trim().toLowerCase())
          .firstOrNull ??
      '';
  final direct = find(command);
  if (direct.isNotEmpty) return [direct];
  final names = command.split(RegExp(r'\s+и\s+|,\s*')).map(find).toSet();
  if (names.isEmpty || names.contains('') || names.length > 6) {
    throw allowed.isEmpty
        ? 'Добавьте программы в AtlasLink на компьютере.'
        : 'Выберите до шести программ из списка · ${allowed.join(", ")}.';
  }
  return names.toList();
}

Future<String> pcExtra(BuildContext c, AtlasPeer peer, String command) async {
  if (command.startsWith('@time:')) {
    final n = int.parse(command.substring(6));
    if (n < 1 || n > 1440) throw 'Выберите от 1 до 1440 минут.';
    if (await confirm(
          c,
          'Выключить ПК через $n мин.?',
          'Подтвердите действие на ПК. При закрытии AtlasLink таймер отменится.',
          'Продолжить',
        ) !=
        true) {
      return 'Отменено.';
    }
    await peer.call('sleepAfter', {'minutes': '$n'});
    return 'Выключение через $n мин. Для отмены скажите «Отмени выключение ПК».';
  }
  if (command.startsWith('@mix:')) {
    final parts = command.split(':');
    final level = int.parse(parts[1]);
    if (level > 100 || level < 0) throw 'Громкость от 0 до 100%.';
    final apps = ((await peer.call('info'))['apps'] as List).cast<String>();
    final app = resolveApps(parts.skip(2).join(':'), apps);
    if (app.length != 1) throw 'Укажите одну программу.';
    await peer.call('appVolume', {'app': app.single, 'level': '$level'});
    return '${app.single} · $level%';
  }
  if (!pcExtras.containsKey(command)) throw 'Неизвестная команда';
  final reply = await peer.call(command.substring(1));
  if (command == '@performance') return reply['summary'] as String;
  if (command == '@screen' && c.mounted) {
    final image = base64Decode(reply['data']);
    if (image.length > 12000000) throw 'Слишком большой снимок';
    await showDialog<void>(
      context: c,
      builder: (ctx) => Dialog.fullscreen(
        backgroundColor: paper,
        child: SafeArea(
          child: Column(
            children: [
              Align(
                alignment: Alignment.centerRight,
                child: iconTap(
                  'Закрыть',
                  I.close,
                  () => Navigator.pop(ctx),
                  color: ink,
                ),
              ),
              Expanded(
                child: InteractiveViewer(
                  maxScale: 8,
                  child: Center(child: Image.memory(image)),
                ),
              ),
              hint('Снимок не сохраняется в чате.'),
            ],
          ),
        ),
      ),
    );
    return 'Просмотр завершён.';
  }
  return pcExtras[command]!;
}

Future<void> remotePanel(
  BuildContext context,
  AtlasPeer peer,
  List<String> apps,
) async {
  String status =
      'Выберите действие. Для снимка и ввода понадобится подтверждение на ПК.';
  bool waiting = false;
  double level = .5;
  String? chosen = apps.firstOrNull;
  final launch = <String>{};
  await deck<void>(
    context,
    'Управление ПК',
    StatefulBuilder(
      builder: (c, update) {
        Future<void> run(String cmd) async {
          if (waiting) return;
          update(() {
            waiting = true;
            status = 'Ожидаю ответ ПК…';
          });
          try {
            if (cmd == 'launch') {
              for (final name in launch.toList()) {
                await peer.call('start', {'app': name});
              }
              status = 'Программы запущены.';
            } else {
              status = await pcExtra(c, peer, cmd);
            }
          } catch (e) {
            status = linkError(e);
          } finally {
            if (c.mounted) update(() => waiting = false);
          }
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AnimatedSize(
              duration: const Duration(milliseconds: 260),
              child: hint(status),
            ),
            chipAction(
              'Нагрузка ПК',
              () => run('@performance'),
              icon: I.system,
            ),
            chipAction('Снимок экрана', () => run('@screen'), icon: I.photo),
            chipAction('Переключить окно', () => run('@switch')),
            Row(
              children: [
                Expanded(child: chipAction('Назад', () => run('@prevSlide'))),
                const SizedBox(width: 8),
                Expanded(
                  child: chipAction('След. слайд', () => run('@nextSlide')),
                ),
              ],
            ),
            hint('Выключить через'),
            Row(
              children: [
                for (final n in [15, 30, 60])
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: chipAction('$n мин', () => run('@time:$n')),
                    ),
                  ),
              ],
            ),
            chipAction('Отменить выключение', () => run('@cancelPower')),
            if (apps.isNotEmpty) ...[
              hint('Громкость программы · ${(level * 100).round()}%'),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final name in apps)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: chipAction(
                          name,
                          () => update(() => chosen = name),
                          filled: chosen == name,
                        ),
                      ),
                  ],
                ),
              ),
              Liquid(level, (v) => update(() => level = v)),
              chipAction(
                'Установить громкость',
                () => run('@mix:${(level * 100).round()}:$chosen'),
              ),
              hint('Одновременный запуск · до 6 программ'),
              for (final name in apps)
                chipAction(
                  name,
                  () => update(() {
                    if (!launch.remove(name) && launch.length < 6) {
                      launch.add(name);
                    }
                  }),
                  filled: launch.contains(name),
                ),
              if (launch.isNotEmpty)
                chipAction(
                  'Запустить выбранные',
                  () => run('launch'),
                  filled: true,
                ),
            ],
          ],
        );
      },
    ),
  );
}
