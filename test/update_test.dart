import 'dart:io';
import 'dart:ui' show ImageByteFormat;

import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jarvis/extras.dart';

const v = '5.11.0';
final digest = 'a' * 64;
final asset = UpdateAsset(digest, 140 * 1024 * 1024);
void main() {
  test('Only a matching stable release with an exact GitHub URL and hash is accepted', () {
    final a = <String, dynamic>{
      'name': 'Atlas-$v.apk',
      'browser_download_url':
          'https://github.com/Disgrace-dev/Atlas/releases/download/v$v/Atlas-$v.apk',
      'digest': 'sha256:$digest',
      'size': asset.bytes,
      'state': 'uploaded',
    };
    final r = {
      'tag_name': 'v$v',
      'assets': [a],
    };
    expect(UpdateAsset.fromRelease(r, v)?.sha, digest);
    for (final key in ['draft', 'prerelease']) {
      expect(UpdateAsset.fromRelease({...r, key: true}, v), isNull);
    }
    for (final entry in {
      'name': 'personal.apk',
      'digest': 'sha256:abc',
      'browser_download_url': 'https://example.org/Atlas-$v.apk',
      'size': 0,
      'state': 'starter',
    }.entries) {
      expect(
        UpdateAsset.fromRelease({
          ...r,
          'assets': [
            {...a, entry.key: entry.value},
          ],
        }, v),
        isNull,
      );
    }
  });
  testWidgets(
    'Download, cancel, retry and permission return never launch a browser',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const channel = MethodChannel('jarvis/actions');
      final calls = <String>[];
      var phase = 'idle';
      var fail = false;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        if (call.method != 'updateApk') throw StateError(call.method);
        final op = call.arguments['op'] as String;
        calls.add(op);
        if (op == 'download') phase = fail ? 'failed' : 'loading';
        if (op == 'cancel') phase = 'idle';
        if (op == 'install') {
          phase = 'permission';
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
        if (op == 'resume') phase = 'installing';
        return {
          'state': phase,
          'received': phase == 'loading'
              ? asset.bytes ~/ 2
              : phase == 'idle'
              ? 0
              : asset.bytes,
          'error': phase == 'failed' ? 'Ошибка проверки' : '',
        };
      });
      final key = GlobalKey();
      final font = FontLoader('Inter')
        ..addFont(rootBundle.load('assets/Inter.ttf'));
      await tester.runAsync(font.load);
      Future<void> snap(String name) async {
        if (!const bool.fromEnvironment('PREVIEW')) return;
        await tester.runAsync(() async {
          final img =
              await (key.currentContext!.findRenderObject()
                      as RenderRepaintBoundary)
                  .toImage(pixelRatio: 2);
          final bytes = await img.toByteData(format: ImageByteFormat.png);
          await File('build/$name.png')
              .writeAsBytes(bytes!.buffer.asUint8List());
          img.dispose();
        });
      }

      Future<void> tick() async {
        for (int n = 0; n < 9; n++) {
          await tester.pump(const Duration(milliseconds: 65));
        }
      }

      Future<void> tap(String label) async {
        await tester.tap(find.text(label));
        await tick();
      }

      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData(fontFamily: 'Inter', brightness: Brightness.dark),
            home: ReleaseView(
              v,
              const [
                'Предпросмотр сферы, фона, чата и звуков при прокрутке студии.',
                'Ползунки с шагом 5% и прозрачность элементов интерфейса.',
                'Новый экран доступа к функциям и история версий.',
              ],
              false,
              asset: asset,
            ),
          ),
        ),
      );
      await tick();
      expect(find.text('Обновить'), findsNothing);
      await tap('Установить обновление');
      expect(find.text('Загрузка · 50%'), findsOneWidget);
      expect(find.text('Обновить'), findsNothing);
      expect(find.byType(ExpansionTile), findsNothing);
      expect(find.textContaining('Размер обновления'), findsOneWidget);
      await snap('Download52');
      await tap('Отменить загрузку');
      fail = true;
      await tap('Установить обновление');
      expect(find.text('Ошибка проверки'), findsOneWidget);
      fail = false;
      await tap('Повторить загрузку');
      phase = 'checking';
      await tick();
      expect(find.text('Обновить'), findsNothing);
      phase = 'ready';
      await tick();
      expect(find.text('Обновить'), findsOneWidget);
      await snap('Ready52');
      await tester.tap(find.text('Обновить'));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tick();
      expect(find.text('Подтвердите обновление в Android'), findsOneWidget);
      expect(calls.where((e) => e == 'install').length, 1);
      expect(calls, contains('resume'));
      phase = 'ready';
      await tick();
      expect(find.text('Обновить'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
