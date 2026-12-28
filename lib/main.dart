import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart' hide Router;

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'router.dart';
import 'orb.dart';

const vault = FlutterSecureStorage();
const phone = MethodChannel('jarvis/actions');
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  String key = '';
  try {
    key = await vault.read(key: 'openrouter') ?? '';
  } catch (_) {}
  runApp(Jarvis(keyValue: key, prefs: prefs));
}

class Jarvis extends StatelessWidget {
  final String keyValue;
  final SharedPreferences prefs;
  const Jarvis({super.key, required this.keyValue, required this.prefs});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'Jarvis',
    locale: const Locale('ru'),
    supportedLocales: const [Locale('ru')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: night,
      colorScheme: ColorScheme.fromSeed(
        seedColor: mint,
        brightness: Brightness.dark,
      ).copyWith(primary: mint, surface: panel, onPrimary: night),
      inputDecorationTheme: const InputDecorationTheme(
        border: OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(16)),
        ),
      ),
    ),
    home: Home(keyValue, prefs),
  );
}

class Home extends StatefulWidget {
  final String initial;
  final SharedPreferences prefs;
  const Home(this.initial, this.prefs, {super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  late String keyValue = widget.initial,
      voice = widget.prefs.getString('voice') ?? '';
  late bool speak = widget.prefs.getBool('speak') ?? true,
      lightning = widget.prefs.getBool('fast') ?? false;
  final input = TextEditingController();
  final scroll = ScrollController();
  final rows = <Json>[], history = <Json>[];
  Uint8List? photo;
  bool busy = false;
  AudioPlayer? player;
  int audioId = 0;
  int? playing;
  @override
  void dispose() {
    audioId++;
    player?.dispose();
    input.dispose();
    scroll.dispose();
    super.dispose();
  }

  void notify(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(text)));
    }
  }

  Future<void> settings() async {
    var secret = keyValue, v = voice, l = lightning, s = speak, hidden = true;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (c, update) => SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            22,
            0,
            22,
            MediaQuery.viewInsetsOf(c).bottom +
                MediaQuery.paddingOf(c).bottom +
                24,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Настройки',
                style: TextStyle(fontSize: 25, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 18),
              TextFormField(
                initialValue: secret,
                autocorrect: false,
                enableSuggestions: false,
                obscureText: hidden,
                onChanged: (a) => secret = a.trim(),
                decoration: InputDecoration(
                  labelText: 'API-ключ OpenRouter',
                  hintText: 'sk-or-…',
                  suffixIcon: IconButton(
                    tooltip: 'Видимость ключа',
                    icon: Icon(
                      hidden
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                    onPressed: () => update(() => hidden = !hidden),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Ключ хранится на телефоне. Запросы, фото и результаты функций передаются через OpenRouter. Бесплатные модели могут сохранять данные. Не отправляйте личную информацию.',
                style: TextStyle(color: muted, height: 1.45),
              ),
              const Divider(height: 30),
              const Text(
                'Nemotron 3.5 Super VL',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Выбор функций через Lightning'),
                subtitle: const Text('Дополнительный запрос для текста'),
                value: l,
                onChanged: (a) => update(() => l = a),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Озвучивать ответы'),
                subtitle: const Text('Fish Audio S2.1 Pro · Free'),
                value: s,
                onChanged: (a) => update(() => s = a),
              ),
              const SizedBox(height: 10),
              TextFormField(
                initialValue: v,
                onChanged: (a) => v = a.trim(),
                decoration: const InputDecoration(
                  labelText: 'ID голоса Fish Audio',
                  hintText: 'По умолчанию',
                ),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Сохранить'),
              ),
            ],
          ),
        ),
      ),
    );
    if (ok != true || !mounted) return;
    try {
      if (secret.isEmpty) {
        await vault.delete(key: 'openrouter');
      } else {
        await vault.write(key: 'openrouter', value: secret);
      }
      await widget.prefs.setBool('fast', l);
      await widget.prefs.setBool('speak', s);
      await widget.prefs.setString('voice', v);
      if (!s || secret != keyValue) await stop();
      if (mounted) {
        setState(() {
          keyValue = secret;
          voice = v;
          lightning = l;
          speak = s;
        });
      }
    } catch (_) {
      notify('Не удалось сохранить настройки');
    }
  }

  Future<void> stop() async {
    audioId++;
    if (mounted) setState(() => playing = null);
    await player?.stop();
  }

  Future<void> read(int index) async {
    final was = playing == index;
    await stop();
    if (was || !mounted) return;
    if (keyValue.isEmpty) return settings();
    final id = audioId;
    setState(() => playing = index);
    try {
      final api = Router(keyValue);
      player ??= AudioPlayer();
      var rest = rows[index]['text'] as String;
      while (rest.isNotEmpty && audioId == id) {
        var end = min(rest.length, 900);
        if (rest.length > end) {
          final i = rest.lastIndexOf(' ', end);
          if (i > 450) end = i;
          if (rest.codeUnitAt(end - 1) >> 10 == 54) end--;
        }
        final bytes = await api.speech(rest.substring(0, end), voice);
        if (audioId != id) return;
        final done = player!.onPlayerComplete.first;
        await player!.play(BytesSource(bytes, mimeType: 'audio/mpeg'));
        await done.timeout(const Duration(minutes: 4));
        rest = rest.substring(end).trimLeft();
      }
    } catch (e) {
      if (id == audioId) {
        notify(e is String ? e : 'Не удалось воспроизвести Fish Audio');
      }
    } finally {
      if (mounted && audioId == id) setState(() => playing = null);
    }
  }

  void bottom() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (scroll.hasClients) scroll.jumpTo(scroll.position.maxScrollExtent);
  });
  void add(Json row) {
    if (!mounted) return;
    setState(() => rows.add(row));
    bottom();
  }

  Future<String> run(String name, Json a) async {
    if (!mounted) return 'Отменено';
    final detail = switch (name) {
      'alarm' =>
        '${a['hour'].toString().padLeft(2, '0')}:${a['minute'].toString().padLeft(2, '0')}',
      'timer' => '${a['seconds']} сек.',
      _ => a.values.join(' '),
    };
    final row = <String, dynamic>{
      'role': 'tool',
      'name': name,
      'text': detail,
      'status': 'Вызов…',
    };
    add(row);
    String finish(String s) {
      if (mounted) setState(() => row['status'] = s);
      bottom();
      return s;
    }

    try {
      if (name == 'calculate') return finish(calc(a));
      if (name == 'clock') {
        return finish(DateTime.now().toLocal().toString().split('.').first);
      }
      if (name != 'battery') {
        final yes = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(labels[name]!),
            content: Text('Открыть в Android?\n$detail'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Отмена'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Продолжить'),
              ),
            ],
          ),
        );
        if (yes != true || !mounted) return finish('Отменено пользователем');
      }
      return finish(await phone.invokeMethod<String>(name, a) ?? 'Нет данных');
    } catch (_) {
      return finish('Действие недоступно на телефоне');
    }
  }

  Future<void> send() async {
    if (busy) return;
    final image = photo;
    final question = input.text.trim().isEmpty && image != null
        ? 'Что на фото?'
        : input.text.trim();
    if (question.isEmpty) return;
    if (keyValue.isEmpty) {
      await settings();
      if (keyValue.isEmpty || !mounted) return;
    }
    busy = true;
    await stop();
    if (!mounted) return;
    FocusScope.of(context).unfocus();
    input.clear();
    photo = null;
    add({'role': 'user', 'text': question, 'image': image});
    final current = <String, dynamic>{
      'role': 'user',
      'content': image == null
          ? question
          : [
              {'type': 'text', 'text': question},
              {
                'type': 'image_url',
                'image_url': {
                  'url': 'data:image/jpeg;base64,${base64Encode(image)}',
                },
              },
            ],
    };
    try {
      final answer = await Router(keyValue)
          .ask([...history, current], lightning && image == null, run);
      if (!mounted) return;
      history.addAll([
        {'role': 'user', 'content': question},
        {'role': 'assistant', 'content': answer},
      ]);
      if (history.length > 16) history.removeRange(0, 2);
      add({'role': 'assistant', 'text': answer});
      if (speak) read(rows.length - 1);
    } catch (e) {
      add({
        'role': 'error',
        'text': e is String
            ? e
            : 'Не удалось получить ответ. Проверьте подключение к интернету.',
      });
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> dictate() async {
    try {
      final t = await phone.invokeMethod<String>('dictate');
      if (mounted && t != null) input.text = t;
    } catch (_) {
      notify('Системное распознавание речи недоступно');
    }
  }

  Future<void> pick() async {
    try {
      final f = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1500,
        maxHeight: 1500,
        imageQuality: 82,
      );
      if (f == null) return;
      final bytes = await f.readAsBytes();
      if (bytes.length > 6000000) {
        notify('Выберите фото до 6 МБ');
        return;
      }
      if (mounted) setState(() => photo = bytes);
    } catch (_) {
      notify('Не удалось открыть фото');
    }
  }

  Widget welcome() => LayoutBuilder(
    builder: (c, box) => SingleChildScrollView(
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: box.maxHeight),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox.square(
              dimension: min(box.maxHeight * .47, 285),
              child: const Orb(),
            ),
            const Text(
              'Чем помочь?',
              style: TextStyle(
                fontSize: 31,
                letterSpacing: -.9,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            if (keyValue.isEmpty)
              TextButton.icon(
                onPressed: settings,
                icon: const Icon(Icons.key_rounded, size: 19),
                label: const Text('Подключить OpenRouter'),
              )
            else
              const Text(
                'Скажите команду или напишите',
                style: TextStyle(color: muted),
              ),
            const SizedBox(height: 24),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: [
                for (final (icon, label, prompt) in [
                  (
                    Icons.timer_outlined,
                    'Таймер',
                    'Поставь таймер на 10 минут',
                  ),
                  (
                    Icons.battery_charging_full_rounded,
                    'Заряд',
                    'Сколько заряда осталось?',
                  ),
                  (
                    Icons.alarm_rounded,
                    'Будильник',
                    'Поставь будильник на 07:30',
                  ),
                  (
                    Icons.near_me_outlined,
                    'Карты',
                    'Открой на карте ближайшую кофейню',
                  ),
                ])
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      backgroundColor: panel,
                      side: BorderSide.none,
                      minimumSize: const Size(0, 48),
                      padding: const EdgeInsets.symmetric(horizontal: 17),
                    ),
                    onPressed: () {
                      input.text = prompt;
                    },
                    icon: Icon(icon, color: lav, size: 19),
                    label: Text(
                      label,
                      style: const TextStyle(color: Colors.white),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 18),
          ],
        ),
      ),
    ),
  );
  Widget item(int i) {
    final row = rows[i], text = row['text'] as String;
    if (row['role'] == 'user') {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          margin: const EdgeInsets.only(left: 35, top: 18, bottom: 15),
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: const Color(0xff223344),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (row['image'] != null) Image.memory(row['image'], height: 130),
              SelectableText(text, style: const TextStyle(fontSize: 16)),
            ],
          ),
        ),
      );
    }
    if (row['role'] == 'tool') {
      return Container(
        margin: const EdgeInsets.symmetric(vertical: 5),
        decoration: BoxDecoration(
          color: panel,
          borderRadius: BorderRadius.circular(16),
        ),
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.bolt_rounded, color: mint, size: 21),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${labels[row['name']]}  ·  ${row['name']}()',
                    style: const TextStyle(
                      color: mint,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (text.isNotEmpty) Text(text),
                  Text(row['status'], style: const TextStyle(color: muted)),
                ],
              ),
            ),
          ],
        ),
      );
    }
    if (row['role'] == 'error') {
      return Text(text, style: const TextStyle(color: Colors.orangeAccent));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.graphic_eq_rounded, color: mint, size: 20),
            const Text(
              '  JARVIS',
              style: TextStyle(color: mint, fontSize: 13, letterSpacing: 2),
            ),
            const Spacer(),
            IconButton(
              tooltip: 'Копировать',
              onPressed: () => Clipboard.setData(ClipboardData(text: text)),
              icon: const Icon(Icons.copy_rounded, size: 18, color: muted),
            ),
            IconButton(
              tooltip: playing == i ? 'Остановить' : 'Озвучить',
              onPressed: () => read(i),
              icon: Icon(
                playing == i
                    ? Icons.stop_circle_outlined
                    : Icons.volume_up_outlined,
                color: mint,
              ),
            ),
          ],
        ),
        SelectableText(
          text,
          style: const TextStyle(fontSize: 17, height: 1.45),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(13, 10, 12, 4),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Новый чат',
                      icon: const Icon(Icons.edit_square),
                      onPressed: busy
                          ? null
                          : () async {
                              if (rows.isNotEmpty &&
                                  await showDialog<bool>(
                                        context: context,
                                        builder: (ctx) => AlertDialog(
                                          title: const Text('Очистить чат?'),
                                          actions: [
                                            TextButton(
                                              onPressed: () =>
                                                  Navigator.pop(ctx, false),
                                              child: const Text('Отмена'),
                                            ),
                                            TextButton(
                                              onPressed: () =>
                                                  Navigator.pop(ctx, true),
                                              child: const Text('Очистить'),
                                            ),
                                          ],
                                        ),
                                      ) !=
                                      true) {
                                return;
                              }
                              await stop();
                              if (mounted) {
                                setState(() {
                                  rows.clear();
                                  history.clear();
                                  input.clear();
                                  photo = null;
                                });
                              }
                            },
                    ),
                    const Expanded(
                      child: Column(
                        children: [
                          Text(
                            'JARVIS',
                            style: TextStyle(
                              fontSize: 19,
                              letterSpacing: 4,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            'Nemotron 3.5 Super VL',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 12, color: muted),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Настройки',
                      icon: const Icon(Icons.tune_rounded),
                      onPressed: settings,
                    ),
                  ],
                ),
              ),
              Expanded(
                child: rows.isEmpty
                    ? welcome()
                    : ListView.builder(
                        controller: scroll,
                        padding: const EdgeInsets.all(20),
                        itemCount: rows.length + (busy ? 1 : 0),
                        itemBuilder: (_, i) => i == rows.length
                            ? const Padding(
                                padding: EdgeInsets.symmetric(vertical: 16),
                                child: Row(
                                  children: [
                                    SizedBox.square(
                                      dimension: 15,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    ),
                                    Text(
                                      '   Думаю…',
                                      style: TextStyle(color: muted),
                                    ),
                                  ],
                                ),
                              )
                            : item(i),
                      ),
              ),
              if (photo != null)
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Image.memory(photo!, height: 52),
                    IconButton(
                      tooltip: 'Убрать фото',
                      onPressed: () => setState(() => photo = null),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              Container(
                margin: const EdgeInsets.fromLTRB(14, 8, 14, 16),
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: panel,
                  borderRadius: BorderRadius.circular(32),
                  border: Border.all(color: const Color(0xff2e3b50)),
                ),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Прикрепить фото',
                      onPressed: busy ? null : pick,
                      icon: const Icon(
                        Icons.add_photo_alternate_outlined,
                        color: muted,
                      ),
                    ),
                    Expanded(
                      child: TextField(
                        controller: input,
                        minLines: 1,
                        maxLines: 4,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => send(),
                        decoration: const InputDecoration(
                          hintText: 'Сообщение',
                          hintStyle: TextStyle(color: muted),
                          border: InputBorder.none,
                        ),
                      ),
                    ),
                    ValueListenableBuilder(
                      valueListenable: input,
                      builder: (_, val, _) {
                        final ready =
                            val.text.trim().isNotEmpty || photo != null;
                        return IconButton.filled(
                          style: IconButton.styleFrom(
                            minimumSize: const Size.square(50),
                          ),
                          tooltip: ready ? 'Отправить' : 'Диктовать',
                          onPressed: busy
                              ? null
                              : ready
                              ? send
                              : dictate,
                          icon: Icon(
                            ready
                                ? Icons.arrow_upward_rounded
                                : Icons.mic_rounded,
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
