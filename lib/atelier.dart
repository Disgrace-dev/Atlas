part of 'studio.dart';

const _maxima = {
  'color': 4,
  'material': 6,
  'season': 5,
  'profile': 6,
  'fixed': 1,
  'wall': 2,
  'scene': 1,
  'wave': 2,
  'size': 2,
  'finish': 2,
  'bubble': 2,
  'spacing': 2,
  'pace': 2,
};
const _levels = {
  'speed',
  'glow',
  'energy',
  'blur',
  'density',
  'gain',
  'transparency',
};
const _flags = {'waveMode', 'noOrb', 'holidays', 'ownColors'};
Map<String, dynamic> styleFields(Map raw) {
  final result = <String, dynamic>{};
  for (final e in raw.entries) {
    final k = e.key, v = e.value;
    if (k is! String) continue;
    if (_maxima.containsKey(k) && v is int && v >= 0 && v <= _maxima[k]!) {
      result[k] = v;
    }
    if (_levels.contains(k) && v is num && v.isFinite && v >= 0 && v <= 1) {
      result[k] = (v * 20).round() / 20;
    }
    if ((_flags.contains(k) || RegExp(r'^on\.[a-z_]{1,24}$').hasMatch(k)) &&
        v is bool) {
      result[k] = v;
    }
    if (k == 'cards' &&
        v is List &&
        v.length == 4 &&
        v.toSet().length == 4 &&
        v.every((i) => i is int && i >= 0 && i < 12)) {
      result[k] = v;
    }
    if (const {'rgb', 'secondary', 'sky', 'horizon'}.contains(k)) {
      if (v is int && v >= 0 && v <= 0xffffffff) result[k] = v | 0xff000000;
      if (v is String && RegExp(r'^#?[\da-fA-F]{6}$').hasMatch(v)) {
        result[k] = int.parse(v.replaceAll('#', ''), radix: 16) | 0xff000000;
      }
    }
  }
  return result;
}

const _studioPrompt = """Ты дизайнер мобильного Атласа. Общайся по-русски. Ответ строго JSON, без Markdown.
Для полноценного образа верни {"intent":"theme","mood":"custom","message":"что изменилось","style":{...}}. Придумай осмысленную палитру конкретно по запросу: два цвета сферы, два фоновых оттенка, согласованные акцент, материал, скорость, свет, параметры стекла и карточек. Не ограничивайся цветом. Для mood можно взять за основу frost, sea, sunset, cosmos, forest, spring, autumn, ember, paper и изменить детали. При custom сам заполни все визуальные параметры. Не копируй предыдущий вариант, если просят другой.
Для правки верни {"intent":"edit","message":"...","style":{только изменения}}. Учитывай прошлые реплики. «Сделай чуть спокойнее» означает уменьшить speed и energy от текущих значений. Не меняй звук, скрытие сферы, быстроту текста, праздники и домашние карточки без явной просьбы. Не меняй тему системы. При нехватке важных сведений задай только один вопрос {"question":"..."}. Не запрашивай персональные данные.
rgb,secondary — основной цвет и перелив сферы в #RRGGBB, ownColors=true. sky,horizon — цвета двух зон фонового градиента в #RRGGBB. Укажи насыщенные исходные оттенки, приложение само смешает с темой. Для однотонного фона wall=1,scene=0 без sky/horizon.
Целые числа с нуля: color [синий, бирюза, медь, розовый, графит], material [Классика, Плазма, Металл, Сияние, Нейроны, Частицы, Ядро], size [маленький, средний, большой], scene [статичный, динамичный], wall [сияние, чистый, закат], season [выкл, авто, зима, весна, лето, осень], profile [Minimal, Crystal, Atlas, Pulse, Space, Mechanical, Silent], wave [ленты, прибой, орбиты], spacing [плотно, обычно, свободно], bubble [акцент, графит, океан], finish [ровная, градиент, кант]. Доли от 0 до 1: speed,glow,energy,blur,density,gain,transparency. Логические значения: holidays,waveMode,noOrb,ownColors. Не выдумывай новые настройки. Не пиши что изменения сохранены, пользователь выбирает вариант сам.""";

// A full concept has a palette and movement defaults. Edits only patch the
// properties requested by the user, including when revisiting an older draft.
const _concepts =
    <
      String,
      ({
        int accent,
        int orb,
        int light,
        int material,
        int season,
        double speed,
        double glow,
        int motion,
      })
    >{
      'frost': (
        accent: 4,
        orb: 0x5886bc,
        light: 0xc9f6ff,
        material: 2,
        season: 2,
        speed: .25,
        glow: .55,
        motion: 0,
      ),
      'sea': (
        accent: 1,
        orb: 0x007995,
        light: 0x79ecdb,
        material: 1,
        season: 0,
        speed: .35,
        glow: .5,
        motion: 1,
      ),
      'sunset': (
        accent: 2,
        orb: 0xd54d38,
        light: 0xffca79,
        material: 3,
        season: 0,
        speed: .3,
        glow: .65,
        motion: 0,
      ),
      'cosmos': (
        accent: 0,
        orb: 0x2257c9,
        light: 0x9addee,
        material: 4,
        season: 0,
        speed: .4,
        glow: .75,
        motion: 1,
      ),
      'forest': (
        accent: 1,
        orb: 0x266c69,
        light: 0xe5cc84,
        material: 6,
        season: 0,
        speed: .2,
        glow: .35,
        motion: 0,
      ),
      'spring': (
        accent: 3,
        orb: 0xbf4470,
        light: 0xffdda9,
        material: 3,
        season: 3,
        speed: .4,
        glow: .55,
        motion: 1,
      ),
      'autumn': (
        accent: 2,
        orb: 0x99432c,
        light: 0xf4b153,
        material: 5,
        season: 5,
        speed: .25,
        glow: .45,
        motion: 0,
      ),
      'ember': (
        accent: 2,
        orb: 0xbf2615,
        light: 0xffad43,
        material: 6,
        season: 0,
        speed: .7,
        glow: .85,
        motion: 1,
      ),
      'paper': (
        accent: 4,
        orb: 0x697b90,
        light: 0xc5d6e5,
        material: 0,
        season: 0,
        speed: .15,
        glow: .2,
        motion: 0,
      ),
    };
// Accept a JSON reply even when the provider wraps it in prose or Markdown.
Map readDesign(dynamic content) {
  dynamic node = content;
  for (var depth = 0; depth < 4; depth++) {
    if (node is List && node.isNotEmpty) {
      node = node.first;
      continue;
    }
    if (node is Map) {
      if (node['type'] == 'text' && node['text'] is String) {
        node = node['text'];
        continue;
      }
      final raw = node['style'] ?? node['settings'] ?? node['theme'] ?? node;
      final style = <String, dynamic>{};
      if (raw is Map) {
        for (final e in raw.entries) {
          if (e.key is! String) continue;
          final k = e.key as String;
          dynamic v = e.value;
          if (v is String) {
            v = v.trim();
            if (_levels.contains(k) && v.endsWith('%')) {
              final n = num.tryParse(v.substring(0, v.length - 1));
              if (n != null) v = n / 100;
            } else if (_levels.contains(k) || _maxima.containsKey(k)) {
              v = num.tryParse(v.replaceAll(',', '.'));
            } else if (_flags.contains(k)) {
              v = bool.tryParse(v);
            }
          }
          if (_maxima.containsKey(k) &&
              v is double &&
              v.isFinite &&
              v == v.round()) {
            v = v.round();
          }
          style[k] = v;
        }
      }
      return {...node, 'style': styleFields(style)};
    }
    if (node is! String) break;
    final s = node
        .replaceAll(RegExp(r'<think>.*?</think>', dotAll: true), '')
        .trim();
    try {
      node = jsonDecode(s);
      continue;
    } on FormatException {
      // Continue scanning the reply for a complete object.
    }
    var start = -1, level = 0;
    bool quote = false, escape = false;
    Map? found;
    for (var i = 0; i < s.length; i++) {
      final ch = s[i];
      if (level > 0) {
        if (escape) {
          escape = false;
          continue;
        }
        if (ch == '\\' && quote) {
          escape = true;
          continue;
        }
        if (ch == '"') quote = !quote;
        if (quote) continue;
      }
      if (ch == '{') {
        if (level++ == 0) start = i;
      } else if (ch == '}' && level > 0 && --level == 0) {
        try {
          final item = jsonDecode(
            s
                .substring(start, i + 1)
                .replaceAllMapped(RegExp(r',\s*([}\]])'), (m) => m[1]!),
          );
          if (item is Map &&
              (found == null ||
                  item.keys.any(
                    [
                      'style',
                      'question',
                      'intent',
                      'settings',
                      'theme',
                    ].contains,
                  ))) {
            found = item;
          }
        } on FormatException {
          // Continue scanning the reply for a complete object.
        }
      }
    }
    if (found == null) {
      if (!s.contains('{') && s.endsWith('?') && s.length < 400) {
        return {'question': s};
      }
      break;
    }
    node = found;
  }
  return {};
}

Map<String, dynamic> designPatch(Map obj, String brief, Personal current) {
  final edits = styleFields(obj['style'] is Map ? obj['style'] as Map : {});
  final request = brief.toLowerCase();
  final narrow = RegExp('только|ничего (больше|кроме)|не меняй остальное')
      .hasMatch(request);
  final theme =
      !narrow &&
      (RegExp('зимнее оформление|зимнюю тему|зимняя тема').hasMatch(request) ||
          obj['intent'] == 'theme' ||
          obj['intent'] == null &&
              RegExp('оформлен|тем[ауые]|дизайн|с нуля|зимнее утро')
                  .hasMatch(request));
  final patch = <String, dynamic>{};
  if (theme) {
    final mood = _concepts.containsKey(obj['mood'])
        ? obj['mood']
        : const {
            'зим': 'frost',
            'снеж': 'frost',
            'мороз': 'frost',
            'ледян': 'frost',
            'океан': 'sea',
            'морск': 'sea',
            'закат': 'sunset',
            'космо': 'cosmos',
            'лесн': 'forest',
            'осенн': 'autumn',
            'весен': 'spring',
            'огнен': 'ember',
            'минимал': 'paper',
          }.entries.where((e) => request.contains(e.key)).firstOrNull?.value;
    final base = _concepts[mood];
    if (base != null) {
      patch.addAll({
        'color': base.accent,
        'rgb': 0xff000000 | base.orb,
        'secondary': 0xff000000 | base.light,
        'speed': base.speed,
        'glow': base.glow,
        'material': base.material,
        'season': base.season,
        'scene': base.motion,
        'wave': base.motion == 1 ? 1 : 2,
        'energy': base.speed,
        'density': .35,
        'transparency': .25,
        'blur': .65,
        'size': 1,
        'finish': base.motion == 1 ? 1 : 0,
        'bubble': base.accent == 4 ? 1 : 0,
        'spacing': 1,
        'wall': mood == 'paper' ? 1 : 0,
      });
    }
  }
  if (theme &&
      edits['ownColors'] != false &&
      edits['rgb'] == null &&
      edits['secondary'] == null &&
      patch.isEmpty &&
      edits['color'] is int) {
    final tint = edits['color'] as int;
    patch.addAll({
      'rgb': accentFills[tint].toARGB32(),
      'secondary': accentLights[tint].toARGB32(),
      'glow': .45,
      'material': 3,
      'speed': .3,
      'scene': 0,
      'transparency': .25,
      'blur': .6,
      'wall': 0,
    });
  }
  patch.addAll(edits);
  if (request.contains('стальн')) patch['color'] = 4;
  if (RegExp('л[её]гк(им|ий|ого) снег').hasMatch(request)) {
    patch['season'] = 2;
    patch['density'] = .25;
  }
  if (request.contains('без снега')) patch['season'] = 0;
  if (!RegExp('звук|беззвуч|тиши[н]|мелоди').hasMatch(request)) {
    patch.remove('profile');
    patch.remove('gain');
    patch.removeWhere((k, v) => k.startsWith('on.'));
  }
  if (!RegExp('карточ|команд|ярлык').hasMatch(request)) {
    patch.remove('cards');
    patch.remove('fixed');
  }
  if (patch['wall'] == 1) {
    patch.remove('sky');
    patch.remove('horizon');
  }
  if (patch.containsKey('rgb') || patch.containsKey('secondary')) {
    patch.putIfAbsent('ownColors', () => true);
  }
  if (theme &&
      patch['wall'] != 1 &&
      (patch['rgb'] != null || patch['secondary'] != null)) {
    patch.putIfAbsent('sky', () => patch['rgb'] ?? patch['secondary']);
    patch.putIfAbsent('horizon', () => patch['secondary'] ?? patch['rgb']);
  }
  if (patch['sky'] != null || patch['horizon'] != null) {
    patch.putIfAbsent('scene', () => current.index('scene') == 1 ? 1 : 0);
    patch['wall'] = 0;
  } else if (patch.containsKey('wall')) {
    patch['sky'] = null;
    patch['horizon'] = null;
  }
  if (patch.isEmpty) throw const FormatException();
  return patch;
}

Map<String, dynamic> designContext(Personal p) {
  final data = styleFields(p.data);
  for (final k in ['rgb', 'secondary', 'sky', 'horizon']) {
    final n = data[k];
    if (n is int) {
      data[k] = '#${(n & 0xffffff).toRadixString(16).padLeft(6, '0')}';
    }
  }
  return data;
}

bool Function(MethodCall)? studioSpeech;
const _speechChannel = MethodChannel('jarvis/actions');

class DesignChat extends StatefulWidget {
  const DesignChat(this.p, {super.key, this.router});
  final Personal p;
  final ai.Router? router;
  @override
  State<DesignChat> createState() => _DesignChat();
}

class _DesignChat extends State<DesignChat> {
  final field = TextEditingController(), scroll = ScrollController();
  final turns = <Map<String, dynamic>>[];
  final focus = FocusNode();
  int version = 0;
  final lines =
      <({String text, bool mine, Personal? style, int number, bool error})>[];
  void line(
    String text, {
    bool mine = false,
    Personal? style,
    bool error = false,
  }) {
    lines.add((
      text: text,
      mine: mine,
      style: style,
      number: version,
      error: error,
    ));
  }

  late final api = widget.router ?? ai.Router(Hub.selected);
  late final draft = Personal(widget.p.encode());
  bool busy = false, recording = false;
  String prefix = '';
  bool receive(MethodCall event) {
    if (!mounted || !recording) return false;
    switch (event.method) {
      case 'partial':
      case 'final':
        final words = event.arguments.toString().trim();
        if (words.isNotEmpty) {
          final value = [prefix, words].where((e) => e.isNotEmpty).join(' ');
          field.value = TextEditingValue(
            text: value,
            selection: TextSelection.collapsed(offset: value.length),
          );
        }
        if (event.method == 'final') stopRecording(cancel: false);
        return true;
      case 'failure':
        stopRecording(cancel: false);
        line('Не расслышал. Попробуйте ещё раз.', error: true);
        follow();
        return true;
      default:
        return false;
    }
  }

  void stopRecording({bool cancel = true}) {
    if (studioSpeech != receive) return;
    studioSpeech = null;
    if (cancel) _speechChannel.invokeMethod<void>('cancel').catchError((_) {});
    setState(() => recording = false);
  }

  Future<void> record() async {
    if (recording) {
      stopRecording();
      return;
    }
    if (busy || studioSpeech != null) return;
    focus.unfocus();
    prefix = field.text.trim();
    studioSpeech = receive;
    setState(() => recording = true);
    try {
      await _speechChannel.invokeMethod('dictate', {
        'offline': Hub.prefs?.getBool('offline') ?? true,
        'pause': widget.p.index('pause', 1),
        'noise': widget.p.data['noise'] != false,
      });
    } catch (_) {
      if (!mounted || !recording) return;
      stopRecording(cancel: false);
      line('Микрофон недоступен.', error: true);
      follow();
    }
  }

  @override
  void dispose() {
    if (studioSpeech == receive) {
      studioSpeech = null;
      _speechChannel.invokeMethod<void>('cancel').catchError((_) {});
    }
    api.cancel();
    focus.dispose();
    field.dispose();
    scroll.dispose();
    turns.clear();
    lines.clear();
    super.dispose();
  }

  void follow() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted && scroll.hasClients) {
      scroll.animateTo(
        scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 260),
        curve: ease,
      );
    }
  });
  Future<void> send() async {
    final text = field.text.trim();
    if (text.isEmpty || busy || recording) return;
    field.clear();
    FocusScope.of(context).unfocus();
    setState(() {
      line(text, mine: true);
      busy = true;
    });
    follow();
    turns.add({'role': 'user', 'content': text});
    try {
      if (api.key.isEmpty) throw 'Добавьте ключ в «Настройки → Ключи OpenRouter» и сохраните настройки.';
      final reply = await api.chat(ai.vl, [
        {
          'role': 'system',
          'content':
              '$_studioPrompt Текущие параметры: ${jsonEncode(designContext(draft))}',
        },
        ...turns.skip(math.max(0, turns.length - 9)),
      ], false);
      if (!mounted) return;
      final obj = readDesign(reply['content']);
      final q = obj['question'];
      if (q is String && q.trim().isNotEmpty) {
        line(q);
      } else {
        final brief = version > 0
            ? text
            : lines
                  .where((e) => e.mine)
                  .map((e) => e.text)
                  .toList()
                  .reversed
                  .take(2)
                  .join(' ');
        Map<String, dynamic> applied;
        try {
          applied = designPatch(obj, brief, draft);
        } on FormatException {
          obj.clear();
          obj['intent'] = 'theme';
          applied = designPatch(obj, brief, draft);
        }
        obj['style'] = applied;
        draft.data.addAll(applied);
        draft.data.removeWhere((k, v) => v == null);
        version++;
        line(
          obj['message'] is String
              ? obj['message']
              : 'Посмотрите, как получилось.',
          style: Personal(draft.encode()),
        );
      }
      turns.add({'role': 'assistant', 'content': jsonEncode(obj)});
    } catch (e) {
      if (mounted) {
        if (e is FormatException) {
          const ask = 'Какой цвет и настроение выбрать для фона и сферы?';
          line(ask);
          turns.add({'role': 'assistant', 'content': ask});
          return;
        }
        if (turns.lastOrNull?['role'] == 'user') turns.removeLast();
        line(
          e is String ? e : 'Ответ Студии недоступен. Повторите запрос.',
          error: true,
        );
      }
    } finally {
      if (mounted) {
        final near = !scroll.hasClients || scroll.position.extentAfter < 86;
        setState(() => busy = false);
        if (near) follow();
      }
    }
  }

  void suggest(String s) {
    field.value = TextEditingValue(
      text: s,
      selection: TextSelection.collapsed(offset: s.length),
    );
    focus.requestFocus();
  }

  Widget example(String name, String description, int tint) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Press(
      () => suggest(description),
      Container(
        decoration: BoxDecoration(
          color: choiceTrack,
          borderRadius: BorderRadius.circular(20),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  center: const Alignment(-.38, -.46),
                  radius: .96,
                  colors: [
                    accentLights[tint],
                    accentFills[tint],
                    Color.lerp(paper, accentFills[tint], .4)!,
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                name,
                style: TextStyle(
                  color: ink,
                  fontWeight: FontWeight.w600,
                  fontSize: 15,
                ),
              ),
            ),
            Transform.rotate(
              angle: math.pi / 4,
              child: MotionIcon(I.arrow_up, color: muted, size: 17),
            ),
          ],
        ),
      ),
    ),
  );
  Widget welcome() => PopIn(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        Text(
          'Как будет выглядеть Атлас?',
          style: TextStyle(
            color: ink,
            fontSize: 24,
            height: 1.13,
            letterSpacing: -.75,
            fontWeight: FontWeight.w700,
          ),
        ),
        hint('Опишите цвета, фон и сферу или выберите идею для начала.'),
        const SizedBox(height: 10),
        example(
          'Зимнее утро',
          'Сделай зимнее оформление со стальным акцентом, лёгким снегом и ледяной сферой.',
          4,
        ),
        example(
          'Тихий океан',
          'Хочу спокойные бирюзовые оттенки, движущийся фон и мягкие волны.',
          1,
        ),
        example(
          'Медный закат',
          'Тёплый фон заката, медный акцент и металлическая сфера с лёгким свечением.',
          2,
        ),
      ],
    ),
  );

  int? copied;
  Widget bubble(int i) {
    final item = lines[i];
    final mine = item.mine;
    final style = item.style;
    return PopIn(
      key: ValueKey(i),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Column(
          crossAxisAlignment: mine
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          children: [
            if (!mine)
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 6),
                child: Row(
                  children: [
                    MotionIcon(
                      item.error ? I.exclamationmark_circle : I.waveform,
                      color: muted,
                      size: 15,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      item.error ? 'Не удалось применить' : 'Атлас',
                      style: TextStyle(
                        color: ink,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    iconTap(
                      'Копировать',
                      copied == i ? I.done : I.doc_on_doc,
                      () async {
                        await Clipboard.setData(ClipboardData(text: item.text));
                        if (!mounted) return;
                        setState(() => copied = i);
                        await Future<void>.delayed(
                          const Duration(milliseconds: 1400),
                        );
                        if (mounted && copied == i) {
                          setState(() => copied = null);
                        }
                      },
                      color: muted,
                    ),
                  ],
                ),
              ),
            FractionallySizedBox(
              widthFactor: mine ? .84 : 1,
              child: Align(
                alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                child: Container(
                  key: mine ? ValueKey('my-style-$i') : null,
                  decoration: BoxDecoration(
                    color: mine ? quietAccent : Colors.transparent,
                    borderRadius: BorderRadius.only(
                      topLeft: const Radius.circular(21),
                      topRight: const Radius.circular(21),
                      bottomLeft: Radius.circular(mine ? 21 : 7),
                      bottomRight: Radius.circular(mine ? 7 : 21),
                    ),
                  ),
                  padding: !mine
                      ? EdgeInsets.zero
                      : const EdgeInsets.symmetric(
                          horizontal: 17,
                          vertical: 12,
                        ),
                  child: Text(
                    item.text,
                    style: TextStyle(
                      color: ink,
                      fontSize: 16,
                      height: 1.34,
                      letterSpacing: -.25,
                    ),
                  ),
                ),
              ),
            ),
            if (style != null) ...[
              const SizedBox(height: 9),
              Container(
                decoration: BoxDecoration(
                  color: choiceTrack,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: ink.withValues(alpha: .07)),
                ),
                padding: const EdgeInsets.all(6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(19),
                      child: SizedBox(
                        height: 150,
                        child: BackdropScene(
                          style: style,
                          mini: false,
                          decoration: chatBackdrop(
                            style,
                            accentFills[style.look.tint],
                          ),
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              SizedBox.square(
                                dimension: 132,
                                child: Pulse(
                                  Phase.idle,
                                  .8,
                                  () {},
                                  () {},
                                  look: style.look,
                                ),
                              ),
                              Positioned(
                                left: 12,
                                bottom: 9,
                                child: Row(
                                  children: [
                                    for (final color in [
                                      accentFills[style.look.tint],
                                      style.look.primary ??
                                          OrbLook.swatches[style.look.tint],
                                      style.look.secondary ??
                                          accentLights[style.look.tint],
                                    ])
                                      Container(
                                        width: 15,
                                        height: 15,
                                        margin: const EdgeInsets.only(right: 4),
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: color,
                                          border: Border.all(
                                            color: ink.withValues(alpha: .21),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              Positioned(
                                left: 12,
                                top: 10,
                                child: Text(
                                  'Вариант ${item.number}',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: ink,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(5, 3, 5, 0),
                      child: chipAction(
                        'Посмотреть в Студии',
                        () => Navigator.pop(context, style),
                        filled: true,
                        icon: I.slider_horizontal_3,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (item.error)
              chipAction('Повторить', () {
                if (!busy) {
                  field.text = lines[i - 1].text;
                  send();
                }
              }),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final compact = media.size.height - media.viewInsets.bottom < 450;
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
        child: SizedBox(
          height: media.size.height * .86,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(19, 0, 10, 5),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Оформление по описанию',
                            style: TextStyle(
                              color: ink,
                              fontSize: 18,
                              letterSpacing: -.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (!compact)
                            Text(
                              'Чат очистится при закрытии',
                              style: TextStyle(color: muted, fontSize: 13),
                            ),
                        ],
                      ),
                    ),
                    iconTap(
                      'Закрыть',
                      I.close,
                      () => Navigator.pop(context),
                      color: muted,
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ChatViewport(
                  scroll,
                  child: EdgeFade(
                    ListView(
                      controller: scroll,
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                      children: [
                        if (lines.isEmpty) welcome(),
                        for (int i = 0; i < lines.length; i++) bubble(i),
                        if (busy)
                          PopIn(
                            child: Row(
                              children: [
                                SizedBox.square(
                                  dimension: 16,
                                  child: CircularProgressIndicator(
                                    color: muted,
                                    strokeWidth: 1.8,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                hint('Подбираю оформление…'),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 5, 14, 12),
                child: SurfaceClip(
                  radius: 27,
                  child: Container(
                    decoration: surfaceStyle(27),
                    padding: const EdgeInsets.fromLTRB(17, 3, 4, 3),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: TextField(
                            controller: field,
                            readOnly: recording,
                            focusNode: focus,
                            minLines: 1,
                            maxLines: compact ? 2 : 4,
                            style: TextStyle(
                              color: ink,
                              fontSize: 16,
                              height: 1.3,
                            ),
                            textInputAction: TextInputAction.send,
                            onSubmitted: (_) => send(),
                            decoration: InputDecoration(
                              hintText: recording
                                  ? "Слушаю…"
                                  : lines.isEmpty
                                  ? 'Опишите оформление'
                                  : 'Что изменить?',
                              hintStyle: TextStyle(color: muted),
                              border: InputBorder.none,
                              contentPadding: const EdgeInsets.symmetric(
                                vertical: 12,
                              ),
                            ),
                          ),
                        ),
                        ValueListenableBuilder<TextEditingValue>(
                          valueListenable: field,
                          builder: (_, v, w) {
                            final sendable =
                                !busy && !recording && v.text.trim().isNotEmpty;
                            return AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: sendable
                                    ? quietAccent
                                    : Colors.transparent,
                              ),
                              child: iconTap(
                                recording
                                    ? 'Остановить'
                                    : sendable
                                    ? 'Отправить'
                                    : 'Диктовка',
                                recording
                                    ? I.stop_circle
                                    : sendable
                                    ? I.arrow_up
                                    : I.mic_fill,
                                busy
                                    ? null
                                    : sendable
                                    ? send
                                    : record,
                                color: sendable || recording ? blue : muted,
                              ),
                            );
                          },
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
}

const _styles = 'studio.scenarios.1';
Map<String, dynamic> scenarios() =>
    jsonDecode(Hub.prefs?.getString(_styles) ?? '{}');
Future<void> saveScenarios(Map variants) async {
  if (await Hub.prefs?.setString(_styles, jsonEncode(variants)) != true) {
    throw 'Не удалось сохранить сценарий.';
  }
}

Future<Personal?> presets(BuildContext context, Personal p) async {
  final variants = scenarios();
  String notice = '';
  return deck<Personal>(
    context,
    'Сценарии Студии',
    StatefulBuilder(
      builder: (c, update) {
        Future<void> run(Future<void> Function() task) async {
          try {
            await task();
          } catch (e) {
            if (c.mounted) {
              update(
                () =>
                    notice = e is String ? e : 'Не удалось изменить сценарий.',
              );
            }
          }
        }

        Future<void> save(Map values) async {
          String name = '', issue = '';
          await deck<void>(
            c,
            'Название сценария',
            StatefulBuilder(
              builder: (s, change) => Column(
                children: [
                  entryField('Например, Океан', (v) => name = v.trim()),
                  if (issue.isNotEmpty) hint(issue),
                  chipAction('Сохранить', () async {
                    if (name.trim().isEmpty ||
                        name.length > 60 ||
                        variants.keys.any(
                          (k) => k.toLowerCase() == name.toLowerCase(),
                        )) {
                      change(() => issue = 'Введите новое имя до 60 символов.');
                      return;
                    }
                    final next = {...variants, name: values};
                    try {
                      await saveScenarios(next);
                    } catch (_) {
                      if (s.mounted) {
                        change(() => issue = 'Не удалось сохранить.');
                      }
                      return;
                    }
                    if (c.mounted) update(() => variants[name] = values);
                    if (s.mounted) Navigator.pop(s);
                  }, filled: true),
                ],
              ),
            ),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            chipAction(
              'Сохранить текущий вид',
              () {
                final local = styleFields(p.data);
                if (p.data['scene'] == 2) {
                  local.addAll({'scene': 2, 'backdrop': p.data['backdrop']});
                }
                save(local);
              },
              filled: true,
              icon: I.add,
            ),

            if (notice.isNotEmpty) hint(notice),
            for (final e in variants.entries)
              Row(
                children: [
                  Expanded(
                    child: chipAction(
                      e.key,
                      () => Navigator.pop(c, Personal(jsonEncode(e.value))),
                    ),
                  ),
                  iconTap(
                    'Удалить',
                    I.trash,
                    () => run(() async {
                      if (await confirm(
                            c,
                            'Удалить сценарий?',
                            e.key,
                            'Удалить',
                          ) !=
                          true) {
                        return;
                      }
                      await saveScenarios({...variants}..remove(e.key));
                      if (c.mounted) update(() => variants.remove(e.key));
                    }),
                    color: muted,
                  ),
                ],
              ),
          ],
        );
      },
    ),
  );
}
