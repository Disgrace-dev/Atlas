import 'dart:convert';
import 'dart:io';
import 'dart:ui' show ImageByteFormat;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' hide Router;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jarvis/main.dart';
import 'package:jarvis/live.dart';
import 'package:jarvis/orb.dart';
import 'package:jarvis/actions.dart';
import 'package:jarvis/router.dart';
import 'package:jarvis/sources.dart';

class Trial extends Router {
  Trial() : super('');
  int requests = 0;
  @override
  Future<Json> chat(String model, List<Json> messages, bool tools) async {
    if (messages.last['content'] is List) {
      expect(tools, isFalse);
      final parts = messages.last['content'] as List;
      expect(parts.length, 3);
      expect(parts.last['image_url']['url'], endsWith('second'));
      return {'content': 'PDF'};
    }
    if (requests++ == 0) {
      return {
        'tool_calls': [
          for (final n in ['clock', 'battery'])
            {
              'id': n,
              'type': 'function',
              'function': {'name': n, 'arguments': '{}'},
            },
        ],
      };
    }
    expect(tools, isFalse, reason: 'Results cannot request another action');
    expect(messages.where((e) => e['role'] == 'tool').length, 2);
    return {'content': 'готово'};
  }
}

void main() {
  test('Only free audio, semantic order and local actions', () {
    final arch = {
      'input_modalities': ['audio'],
      'output_modalities': ['text'],
    };
    expect(
      chooseFreeAudio([
        {'id': 'paid', 'architecture': arch},
      ]),
      isNull,
    );
    expect(
      chooseFreeAudio([
        {'id': 'audio:free', 'architecture': arch},
      ]),
      'audio:free',
    );
    expect(
      nearest([
        [1.0, 0],
        [0, 1],
        [1, .1],
        [1, 0],
        [0, 0],
      ]),
      [2, 1],
    );
    expect(valid('weekday', {'start': '2027-02-29'}), false);
    expect(runLocal('weekday', {'start': '2026-12-28'}), 'Понедельник');
    expect(runLocal('count_text', {'text': 'два слова'}), contains('Слов: 2'));
    expect(
      runLocal('travel_time', {'km': 90, 'speed': 60}),
      contains('1 ч 30 мин'),
    );
    expect(askByDefault('reference_search'), true);
  });
  test('Multiple commands in one request and PDF pages in order', () async {
    final calls = <String>[];
    final api = Trial();
    expect(
      await api.ask(
        [
          {'role': 'user', 'content': 'Время и заряд'},
        ],
        true,
        (n, a) async {
          calls.add(n);
          return 'OK';
        },
      ),
      'готово',
    );
    expect(calls, ['clock', 'battery']);
    expect(
      await api.describe(
        [],
        'Что здесь?',
        null,
        media: {'format': 'pdf', 'page0': 'first', 'page1': 'second'},
      ),
      'PDF',
    );
  });
  testWidgets(
    'Switch from welcome orb to chat, open tool and start a voice session',
    (t) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      SharedPreferences.setMockInitialValues({
        'confirm.remember': false,
        'muted': true,
      });
      FlutterSecureStorage.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final key = GlobalKey();
      final calls = <String>[];
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(phone, (
        call,
      ) async {
        calls.add(call.method);
        return null;
      });
      final font = FontLoader('Inter')
        ..addFont(rootBundle.load('assets/Inter.ttf'));
      await t.runAsync(font.load);
      Future<void> snap(String name) async {
        if (!const bool.fromEnvironment('INTRO')) return;
        await t.runAsync(() async {
          final img =
              await (key.currentContext!.findRenderObject()
                      as RenderRepaintBoundary)
                  .toImage(pixelRatio: 2);
          final b = await img.toByteData(format: ImageByteFormat.png);
          final f = File('build/stage/$name.png');
          await f.parent.create(recursive: true);
          await f.writeAsBytes(b!.buffer.asUint8List());
          img.dispose();
        });
      }

      Future<void> step([int n = 13]) async {
        for (int i = 0; i < n; i++) {
          await t.pump(const Duration(milliseconds: 60));
        }
      }

      dark.value = true;
      await t.pumpWidget(
        RepaintBoundary(
          key: key,
          child: Atlas(keyValue: 'demo', prefs: prefs),
        ),
      );
      await step();
      expect(t.widget<Pulse>(find.byType(Pulse)).compact, false);
      await t.tap(find.byKey(const Key('composer-surface')));
      await t.pump();
      await t.pump();
      await t.enterText(
        find.byType(EditableText),
        'Запомни, что меня зовут Андрей',
      );
      await t.pump();
      await t.tap(find.bySemanticsLabel('Отправить'));
      await step(2);
      await snap('flight');
      await step(18);
      expect(t.widget<Pulse>(find.byType(Pulse)).compact, true);
      await t.tap(find.text('Запись в память'));
      await step();
      expect(find.textContaining('remember()'), findsOneWidget);
      await snap('Chat');
      await t.longPress(find.byType(Pulse));
      await step();
      expect(find.text('Голосовой диалог'), findsOneWidget);
      await t.tap(find.text('Начать'));
      await step();
      expect(calls, contains('dictate'));
      expect(t.widget<Pulse>(find.byType(Pulse)).phase, Phase.listening);
      Future<void> event(String name, dynamic v) async {
        await t.binding.defaultBinaryMessenger.handlePlatformMessage(
          phone.name,
          const StandardMethodCodec().encodeMethodCall(MethodCall(name, v)),
          (_) {},
        );
        await t.pump();
      }

      await event('ready', null);
      await event('level', 8.0);
      await event('partial', 'Какой сегодня день?');
      await step();
      await snap('Dialogue');
      await event('final', 'Запомни, что меня зовут Антон');
      await step(24);
      expect(calls.where((e) => e == 'dictate'), hasLength(2));
      await t.tap(find.text('Завершить'));
      await step();
      expect(calls, contains('cancel'));
      expect(find.text('Завершить'), findsNothing);
      expect(jsonDecode((await vault.read(key: 'chat'))!) as List, isNotEmpty);
    },
  );
}
