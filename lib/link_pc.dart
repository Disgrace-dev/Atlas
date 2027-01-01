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
    : 'Нет связи. Проверьте адрес, отпечаток и запущен ли AtlasLink.';
String newToken() {
  final rng = Random.secure();
  return List.generate(
    32,
    (_) => rng.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}

({String host, String pin, String challenge})? linkPayload(String text) {
  const prefix = 'https://disgrace-dev.github.io/Atlas/pair/#';
  final parts = (text.startsWith(prefix) ? text.substring(prefix.length) : text)
      .split(':');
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
  const LinkSheet({super.key, this.invitation});
  final String? invitation;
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
      if (widget.invitation != null) {
        await pair(widget.invitation!);
      } else if (peer == null) {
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
    setState(() => status = 'Подключаюсь…');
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
    final name = await phone.invokeMethod<String>('linkName');
    info = await peer!.call('info', {'name': ?name});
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
      child: EdgeFade(
        SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 20, 18, 24),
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
                    chipAction(
                      'Тачпад и клавиатура',
                      () => go(() async {
                        await openTouch(context, peer!, info!['pc']);
                      }),
                      icon: I.touchpad,
                      filled: true,
                    ),
                    row(
                      I.grid,
                      'Программы  ·  ${(info!['apps'] as List).length}',
                      () async {
                        await refresh();
                        if (context.mounted) {
                          await remotePanel(
                            context,
                            peer!,
                            (info!['apps'] as List).cast<String>(),
                          );
                        }
                      },
                    ),
                    row(
                      I.slider_horizontal_3,
                      'Управление ПК',
                      () => remotePanel(context, peer!, null),
                    ),
                    row(I.file, 'Передача файлов', () async {
                      final direction = await deck<bool>(
                        context,
                        'Файлы до 12 МБ',
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final send in [true, false])
                              Builder(
                                builder: (c) => chipAction(
                                  send ? 'Отправить на ПК' : 'Получить с ПК',
                                  () {
                                    Navigator.pop(c, send);
                                  },
                                  icon: send ? I.upload : I.download,
                                ),
                              ),
                          ],
                        ),
                      );
                      if (direction != null && mounted) await files(direction);
                    }),
                    row(I.power, 'Питание и блокировка', () async {
                      final key = await deck<String>(
                        context,
                        'Питание и блокировка',
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final action in pcActions.entries)
                              Builder(
                                builder: (c) => chipAction(
                                  action.value,
                                  () => Navigator.pop(c, action.key),
                                  icon: action.key == 'lock'
                                      ? I.padlock
                                      : action.key == 'restart'
                                      ? I.restart
                                      : I.power,
                                ),
                              ),
                          ],
                        ),
                      );
                      if (key != null &&
                          await yes(
                            '${pcActions[key]}?',
                            'Сохраните работу на компьютере.',
                          )) {
                        await peer!.call(key);
                        status = 'Команда принята';
                      }
                    }),
                    title('Подключение'),
                  ],
                  row(I.camera, 'Сканировать другой код', begin),
                  row(I.disconnect, 'Отключить компьютер', () async {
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
    ),
  );
}

const pcActions = {
  'lock': 'Заблокировать ПК',
  'restart': 'Перезагрузить ПК',
  'off': 'Выключить ПК',
};

void erasePadSelection(TextEditingController field) {
  final text = field.text;
  final sel = field.selection;
  final end = sel.isValid ? sel.end : text.length;
  final start = sel.isValid ? sel.start : end;
  if (end == 0) return;
  final from = start == end
      ? text.substring(0, end).characters.skipLast(1).toString().length
      : start;
  field.value = TextEditingValue(
    text: text.replaceRange(from, end, ''),
    selection: TextSelection.collapsed(offset: from),
  );
}

class TouchPad extends StatefulWidget {
  const TouchPad(
    this.peer, {
    super.key,
    this.name = 'Компьютер',
    this.live = false,
  });
  final bool live;
  final String name;
  final AtlasPeer peer;
  @override
  State<TouchPad> createState() => _TouchState();
}

class _TouchState extends State<TouchPad> with WidgetsBindingObserver {
  final typing = TextEditingController(), focus = FocusNode();
  final point = ValueNotifier<Offset?>(null);
  final queue = <Json>[];
  io.SecureSocket? socket;
  StreamIterator<String>? replies;
  Timer? pulse;
  bool closed = false, sending = false;
  String error = '';
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.live) pad('ping');
  }

  void stop() {
    closed = true;
    queue.clear();
    pulse?.cancel();
    socket?.destroy();
    socket = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      if (!closed && mounted) {
        stop();
        if (ModalRoute.of(context)?.isCurrent == true) Navigator.pop(context);
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    stop();
    point.dispose();
    focus.dispose();
    typing.dispose();
    super.dispose();
  }

  Future<void> exchange(Json request) async {
    final s = socket!;
    s.writeln(jsonEncode({'token': widget.peer.token, ...request}));
    await s.flush();
    if (!await replies!.moveNext().timeout(const Duration(seconds: 5)) ||
        jsonDecode(replies!.current)['ok'] != true) {
      throw 'Сеанс прерван';
    }
  }

  Future<void> pad(String kind, [Json args = const {}]) async {
    if (closed) return;
    final last = queue.lastOrNull;
    if (last != null &&
        last['kind'] == kind &&
        (!kind.startsWith("scroll") ||
            (last["y"] as int).sign == (args["y"] as int).sign) &&
        (kind == 'move' || kind.startsWith('scroll'))) {
      for (final k in args.keys) {
        last[k] = (last[k] as int) + (args[k] as int);
      }
    } else {
      queue.add({'kind': kind, ...args});
    }
    if (sending) return;
    sending = true;
    try {
      if (socket == null) {
        final s = await widget.peer.connect();
        if (closed) {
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
        await exchange({'op': 'control', 'stream': 'pad'});
        if (closed) return;
        pulse = Timer.periodic(const Duration(seconds: 8), (_) {
          if (!sending) pad('ping');
        });
      }
      while (!closed && queue.isNotEmpty) {
        final command = queue.removeAt(0);
        if (command['kind'] == 'scroll' || command['kind'] == 'scrollX') {
          final y = command['y'] as int;
          final part = y.clamp(-600, 600);
          if (part != y) {
            queue.insert(0, {'kind': command['kind'], 'y': y - part});
            command['y'] = part;
          }
        }
        await exchange({'op': 'pointer', ...command});
      }
    } catch (_) {
      if (!closed && mounted) {
        stop();
        setState(() => error = 'Сеанс завершён. Откройте пульт заново.');
      }
    } finally {
      sending = false;
    }
  }

  void submit() {
    final value = typing.text;
    if (closed || value.isEmpty) return;
    pad('text', {'text': value});
    typing.clear();
    if (focus.hasFocus) focus.requestFocus();
  }

  void erase() {
    if (closed) return;
    if (typing.text.isEmpty) {
      pad('back');
      return;
    }
    erasePadSelection(typing);
  }

  void gesture(String kind, Offset v) {
    if (kind == 'move') {
      pad(kind, {'x': (v.dx * 1.6).round(), 'y': (v.dy * 1.6).round()});
    } else if (kind == 'scroll' || kind == 'scrollX') {
      pad(kind, {'y': (kind == 'scroll' ? v.dy : v.dx).round()});
    } else {
      pad(kind);
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SheetPanel(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
          child: LayoutBuilder(
            builder: (c, b) {
              final compact = b.maxHeight < 238;
              final width = min(510.0, b.maxWidth);
              final height = min(
                width * 9 / 16,
                max(0.0, b.maxHeight - (compact ? 58 : 142)),
              );
              final entry = Container(
                padding: const EdgeInsets.only(left: 16, right: 3),
                decoration: BoxDecoration(
                  color: choiceTrack,
                  borderRadius: BorderRadius.circular(26),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: typing,
                        focusNode: focus,
                        enabled: !closed,
                        style: TextStyle(color: ink, fontSize: 16),
                        textInputAction: TextInputAction.send,
                        onEditingComplete: () {},
                        onSubmitted: (_) => submit(),
                        decoration: InputDecoration(
                          hintText: 'Текст для ПК',
                          hintStyle: TextStyle(color: muted),
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 13,
                          ),
                        ),
                      ),
                    ),
                    ValueListenableBuilder<TextEditingValue>(
                      valueListenable: typing,
                      builder: (_, v, child) => Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          iconTap(
                            v.text.isEmpty ? 'Backspace на ПК' : 'Стереть',
                            I.backspace,
                            closed ? null : erase,
                            color: muted,
                          ),
                          iconTap(
                            'Отправить на ПК',
                            I.send,
                            v.text.isEmpty || closed ? null : submit,
                            color: v.text.isNotEmpty && !closed
                                ? blue
                                : muted.withValues(alpha: .42),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
              final exit = iconTap('Закрыть', I.close, () {
                stop();
                Navigator.pop(context);
              }, color: muted);
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!compact)
                    Row(
                      children: [
                        const SizedBox(width: 4),
                        MotionIcon(I.touchpad, color: blue, size: 23),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            widget.name,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: ink,
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        exit,
                      ],
                    ),
                  if (height > 42)
                    SizedBox(
                      width: width,
                      height: height,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(24),
                        child: ColoredBox(
                          color: choiceTrack,
                          child: PadSurface(point: point, onAction: gesture),
                        ),
                      ),
                    ),
                  if (!compact)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          error.isEmpty
                              ? 'Касание — ЛКМ   ·   Двойное — ПКМ   ·   Два пальца — прокрутка'
                              : error,
                          style: TextStyle(color: muted, fontSize: 13),
                        ),
                      ),
                    ),
                  Row(
                    children: [
                      Expanded(child: entry),
                      if (compact) exit,
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ),
    ),
  );
}

class PadSurface extends StatefulWidget {
  const PadSurface({super.key, required this.onAction, required this.point});
  final void Function(String, Offset) onAction;
  final ValueNotifier<Offset?> point;
  @override
  State<PadSurface> createState() => _PadSurfaceState();
}

class _PadSurfaceState extends State<PadSurface> {
  final fingers = <int, Offset>{};
  Timer? pending;
  Offset origin = Offset.zero, previous = Offset.zero;
  Duration start = Duration.zero;
  bool multi = false, moved = false;
  Offset wheel = Offset.zero;
  bool? horizontal;
  void flushTap() {
    if (pending?.isActive == true) {
      pending!.cancel();
      widget.onAction('left', Offset.zero);
    }
  }

  @override
  void dispose() {
    pending?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.opaque,
    onPointerDown: (e) {
      fingers[e.pointer] = e.localPosition;
      if (fingers.length == 1) {
        multi = false;
        moved = false;
        origin = e.localPosition;
        start = e.timeStamp;
        wheel = Offset.zero;
        horizontal = null;
        widget.point.value = origin;
      } else {
        multi = true;
        wheel = Offset.zero;
        horizontal = null;
        pending?.cancel();
        widget.point.value = null;
      }
    },
    onPointerMove: (e) {
      final last = fingers[e.pointer];
      if (last == null) return;
      fingers[e.pointer] = e.localPosition;
      if (multi) {
        if (fingers.length != 2) return;
        wheel += (e.localPosition - last) / 2;
        if (horizontal == null) {
          if (max(wheel.dx.abs(), wheel.dy.abs()) < 11) return;
          horizontal = wheel.dx.abs() > wheel.dy.abs();
        }
        final across = horizontal!;
        final distance = across ? wheel.dx : wheel.dy;
        final steps = distance ~/ 11;
        if (steps != 0) {
          final rest = distance - steps * 11;
          wheel = across ? Offset(rest, 0) : Offset(0, rest);
          widget.onAction(
            across ? 'scrollX' : 'scroll',
            across ? Offset(120.0 * steps, 0) : Offset(0, 120.0 * steps),
          );
        }
        return;
      }
      final d = e.localPosition - origin;
      if (!moved && d.distance < 4) return;
      if (!moved) flushTap();
      widget.point.value = e.localPosition;
      widget.onAction('move', moved ? e.localDelta : d);
      moved = true;
    },
    onPointerCancel: (e) {
      multi = true;
      fingers.remove(e.pointer);
      widget.point.value = null;
    },
    onPointerUp: (e) {
      widget.point.value = null;
      if (fingers.remove(e.pointer) == null ||
          multi ||
          moved ||
          e.timeStamp - start > const Duration(milliseconds: 360)) {
        return;
      }
      if (pending?.isActive == true && (origin - previous).distance < 36) {
        pending!.cancel();
        widget.onAction('right', Offset.zero);
        return;
      }
      flushTap();
      previous = origin;
      pending = Timer(
        const Duration(milliseconds: 245),
        () => widget.onAction('left', Offset.zero),
      );
    },
    child: CustomPaint(
      painter: _PadGrid(widget.point, blue, ink),
      child: const SizedBox.expand(),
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
  final key = GlobalKey<_TouchState>();
  try {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      isScrollControlled: true,
      enableDrag: false,
      builder: (_) => TouchPad(peer, key: key, name: name, live: true),
    );
  } finally {
    key.currentState?.stop();
  }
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
          'Выход из AtlasLink отменит таймер. В трее он продолжит работать.',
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
  List<String>? apps,
) async {
  String status = '';
  String query = '';
  bool waiting = false;
  double level = .5;

  final launch = <String>{};
  await deck<void>(
    context,
    apps == null ? 'Управление ПК' : 'Программы',
    StatefulBuilder(
      builder: (c, update) {
        Future<void> run(String cmd) async {
          if (waiting) return;
          update(() {
            waiting = true;
            status = 'Ожидаю ответ ПК…';
          });
          try {
            if (cmd.startsWith('start:')) {
              await peer.call('start', {'app': cmd.substring(6)});
              status = 'Программа запущена';
            } else if (cmd == 'launch') {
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
            if (apps == null) ...[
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
            ] else ...[
              if (apps.isEmpty)
                hint(
                  'Добавьте программы кнопкой «Добавить» в AtlasLink на компьютере.',
                )
              else ...[
                TextField(
                  style: TextStyle(color: ink),
                  onChanged: (v) =>
                      update(() => query = v.toLowerCase().trim()),
                  decoration: InputDecoration(
                    prefixIcon: MotionIcon(I.search, color: muted, size: 19),
                    hintText: 'Найти программу',
                    hintStyle: TextStyle(color: muted),
                    border: InputBorder.none,
                  ),
                ),
                Builder(
                  builder: (_) {
                    final matches = apps
                        .where((a) => a.toLowerCase().contains(query))
                        .toList();
                    if (matches.isEmpty) return hint('Ничего не найдено');
                    return SizedBox(
                      height: min(
                        MediaQuery.sizeOf(c).height * .32,
                        matches.length * 58.0 + 32,
                      ),
                      child: EdgeFade(
                        ListView.builder(
                          padding: const EdgeInsets.symmetric(vertical: 18),
                          itemCount: matches.length,
                          itemBuilder: (_, i) {
                            final name = matches[i];
                            return Row(
                              children: [
                                Expanded(
                                  child: Press(
                                    () => update(() {
                                      if (!launch.remove(name)) {
                                        if (launch.length < 6) {
                                          launch.add(name);
                                        } else {
                                          status =
                                              'Можно выбрать до 6 программ.';
                                        }
                                      }
                                    }),
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 13,
                                      ),
                                      child: Row(
                                        children: [
                                          MotionIcon(
                                            launch.contains(name)
                                                ? I.done
                                                : I.window,
                                            color: launch.contains(name)
                                                ? blue
                                                : muted,
                                            size: 21,
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Text(
                                              name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: ink,
                                                fontSize: 16,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                iconTap(
                                  'Запустить $name',
                                  I.play,
                                  () => run('start:$name'),
                                  color: blue,
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                    );
                  },
                ),
                if (launch.isNotEmpty)
                  chipAction(
                    'Запустить выбранные · ${launch.length}',
                    () => run('launch'),
                    filled: true,
                    icon: I.play,
                  ),
                if (launch.length == 1) ...[
                  hint(
                    'Громкость · ${launch.single} · ${(level * 100).round()}%',
                  ),
                  Liquid(level, (v) => update(() => level = v)),
                  chipAction(
                    'Применить громкость',
                    () => run('@mix:${(level * 100).round()}:${launch.single}'),
                    icon: I.speaker_2,
                  ),
                ],
              ],
            ],
          ],
        );
      },
    ),
  );
}
