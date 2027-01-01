import 'dart:io';
import 'dart:ui' show ImageByteFormat;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' hide Router;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:jarvis/main.dart';
import 'package:jarvis/orb.dart';
import 'package:jarvis/agent.dart';
import 'package:jarvis/router.dart';
import 'package:jarvis/research.dart';
import 'package:html/parser.dart' as html;

class FakeApi extends Router {
  FakeApi() : super('fake');
  int tries = 0;
  @override
  Future<Json> chat(String model, List<Json> messages, bool tools) async {
    expect(tools, isFalse);
    expect(messages[1]['content'], 'Москва');
    tries++;
    return {
      'content': tries == 1
          ? '{"steps":[]}'
          : '{"advice":["Проверить даты","Выбрать поезд"]}',
    };
  }
}

void main() {
  test('Advice is distinct from commands, invalid responses retried', () async {
    final api = FakeApi();
    await expectLater(
      requestPlan(
        api,
        'Как подготовиться?',
        context: [
          {'role': 'user', 'content': 'Москва'},
        ],
      ),
      throwsA(isA<PlanAdvice>()),
    );
    expect(api.tries, 2);
    expect(
      () => readPlan('{"steps":[{"name":"off","args":{}}]}'),
      throwsFormatException,
    );
    expect(
      () => readPlan('{"question":"Куда?"}'),
      throwsA(isA<PlanQuestion>()),
    );
    expect(
      readPlan('{"steps":[{"name":"clock","args":{}}]}').single['name'],
      'clock',
    );
  });
  test('Only local addresses for desktop and public IPs for web', () {
    for (final host in [
      '127.0.0.1',
      '169.254.169.254',
      '8.8.8.8',
      'example.com',
      '172.32.0.1',
      '::1',
    ]) {
      expect(privateHost(host), false);
    }
    for (final host in ['192.168.3.4', '10.2.3.4', '172.31.0.1']) {
      expect(privateHost(host), true);
      expect(webAddress(InternetAddress(host)), false);
    }
    expect(webAddress(InternetAddress('169.254.169.254')), false);
    expect(webAddress(InternetAddress('127.0.0.1')), false);
    expect(publicLink(Uri.parse('http://example.org')), false);
    expect(publicLink(Uri.parse('https://x:y@example.org')), false);
    expect(newToken().length, 64);
    expect(pcCommand('Запусти на ПК Firefox'), 'firefox');
    expect(pcCommand('Выключи компьютер'), 'off');
    expect(pcCommand('Не выключай компьютер'), isNull);
  });
  test('Mode tags replace prefixes, exclude one another and reset', () {
    final input = AgentDraft();
    input.text = 'ПоИсК, Погода';
    expect(input.mode.value, ChatMode.search);
    expect(input.text, 'Погода');
    input.text = 'Агент, Маршрут';
    expect(input.mode.value, ChatMode.agent);
    expect(input.text, 'Маршрут');
    input.text = '';
    expect(input.mode.value, ChatMode.agent);
    input.clear();
    expect(input.mode.value, ChatMode.normal);
    input.dispose();
  });
  test(
    'Only a private Atlas invitation with a full fingerprint is accepted',
    () {
      final payload = 'atlas-link:1:192.168.1.34:${"f" * 64}:${"a" * 32}';
      expect(
        linkPayload('https://disgrace-dev.github.io/Atlas/pair/#$payload'),
        linkPayload(payload),
      );
      expect(linkPayload('https://example.org/#$payload'), isNull);
      expect(linkPayload(payload)?.host, '192.168.1.34');
      expect(
        linkPayload(payload.replaceFirst('192.168.1.34', '8.8.8.8')),
        isNull,
      );
      expect(linkPayload(payload.substring(1)), isNull);
      expect(linkPayload(payload.substring(0, payload.length - 1)), isNull);
    },
  );
  test('News, search and prices come from real page attributes', () {
    expect(webIntent('Сравни цены: телефон'), ('price', 'телефон'));
    expect(webIntent('Перескажи статью https://example.com'), (
      'read',
      'https://example.com',
    ));
    expect(webIntent('Поиск: поезд'), ('search', 'поезд'));
    expect(
      results(
        '<rss><channel><item><title>A &amp; B</title><link>https://news.google.com/x</link><pubDate>today</pubDate></item></channel></rss>',
        true,
      ).single['title'],
      'A & B',
    );
    expect(
      results(
        '<div class="result"><a class="result__a" href="//duckduckgo.com/l/?uddg=https%3A%2F%2Fexample.com%2Fx">Article</a></div>',
        false,
      ).single['url'],
      'https://example.com/x',
    );
    expect(
      offer(
        html.parse(
          '<script type="application/ld+json">{"offers":{"price":"10 500","priceCurrency":"RUB"}}</script>',
        ),
      ),
      '10500 RUB',
    );
    expect(offer(html.parse('<p>Maybe 10 500 RUB</p>')), isNull);
  });
  testWidgets(
    'Cold start selected text, tag, search and pairing on a narrow phone',
    (t) async {
      t.view.physicalSize = const Size(360, 760);
      t.view.devicePixelRatio = 1;
      SharedPreferences.setMockInitialValues({
        'muted': true,
        'appearance': 'dark',
      });
      FlutterSecureStorage.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final key = GlobalKey();
      final font = FontLoader('Inter')
        ..addFont(rootBundle.load('assets/Inter.ttf'));
      await t.runAsync(font.load);
      dark.value = true;
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        phone,
        (call) async => call.method == 'atlasEntry' ? 'text:Выключи ПК' : null,
      );
      await t.pumpWidget(
        RepaintBoundary(
          key: key,
          child: Atlas(
            keyValue: '',
            prefs: prefs,
            saved: '[{"role":"user","text":"Агент, Как выбрать велосипед для города и поездок за город?"},{"role":"assistant","agent":true,"text":"1. Определи размер рамы по росту.\\n2. Для асфальта и грунта присмотрись к гибриду.\\n3. Перед покупкой проверь посадку."}]',
          ),
        ),
      );
      Future<void> wait() async {
        await t.pump();
        await t.pump(const Duration(milliseconds: 700));
        await t.pump();
      }

      Future<void> shot(String name) async {
        if (!const bool.fromEnvironment('PREVIEW')) return;
        await t.runAsync(() async {
          final img =
              await (key.currentContext!.findRenderObject()
                      as RenderRepaintBoundary)
                  .toImage(pixelRatio: 2);
          final b = await img.toByteData(format: ImageByteFormat.png);
          await File('build/$name.png').writeAsBytes(b!.buffer.asUint8List());
          img.dispose();
        });
      }

      await wait();
      expect(find.text('Агент'), findsOneWidget);
      expect(find.text('Агент, Как выбрать велосипед?'), findsNothing);
      expect(find.text('Объясни выделенный текст'), findsOneWidget);
      final home = t.state(find.byType(Home)) as dynamic;
      home.input.clear();
      home.quote = null;
      home.input.text = 'Агент, Что взять в поездку?';
      await wait();
      await wait();
      expect(find.text('Режим агента'), findsOneWidget);
      await shot('agent56');
      home.input.clear();
      await wait();
      home.changeMenu(true);
      await wait();
      await t.tap(find.text('Поиск в сети').first);
      await wait();
      expect(home.input.mode.value, ChatMode.search);
      await wait();
      await shot('search56');
      await t.tap(find.text('Поиск'));
      await wait();
      expect(find.text('Глубина поиска'), findsOneWidget);
      await shot('options56');
      await t.tap(find.text('До 7'));
      await wait();
      expect(prefs.getInt('depth55'), 2);
      Navigator.pop(t.element(find.byType(SearchOptions)));
      await wait();
      home.changeMenu(true);
      await wait();
      await t.tap(find.text('Устройства'));
      await wait();
      expect(find.text('Как подключить компьютер'), findsOneWidget);
      await shot('link56');
      await t.pump(const Duration(seconds: 3));
      await wait();
      await t.tap(find.text('Понял'));
      await wait();
      expect(find.byType(LinkSheet), findsOneWidget);
      expect(find.text('Повторить сканирование'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    },
  );
}
