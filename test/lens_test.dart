import 'dart:ui' as ui;
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Clear lens preserves centre and bends grid along rim', (
    tester,
  ) async {
    final program = await ui.FragmentProgram.fromAsset('shaders/lens.frag');
    await tester.runAsync(() async {
      const w = 480, h = 224;
      const area = ui.Rect.fromLTWH(0, 0, 480, 224);
      final rec = ui.PictureRecorder();
      final canvas = ui.Canvas(rec);
      canvas.drawRect(
        area,
        ui.Paint()
          ..shader = ui.Gradient.linear(
            ui.Offset.zero,
            const ui.Offset(480, 224),
            [const ui.Color(0xff133468), const ui.Color(0xff368ed9)],
          ),
      );
      final grid = ui.Paint()
        ..color = const ui.Color(0xffb1d9ff)
        ..strokeWidth = 3;
      for (double i = 0; i < 480; i += 24) {
        canvas.drawLine(ui.Offset(i, 0), ui.Offset(i, 224), grid);
        canvas.drawLine(ui.Offset(0, i), ui.Offset(480, i), grid);
      }
      final source = await rec.endRecording().toImage(w, h);
      final shader = program.fragmentShader();
      final params = <double>[
        w.toDouble(),
        h.toDouble(),
        42,
        32,
        396,
        160,
        70,
        3,
      ];
      for (int i = 0; i < params.length; i++) {
        shader.setFloat(i, params[i]);
      }
      shader.setImageSampler(0, source);
      final result = ui.PictureRecorder();
      final c = ui.Canvas(result);
      c.drawImage(source, ui.Offset.zero, ui.Paint());
      c.clipRRect(
        ui.RRect.fromRectAndRadius(
          const ui.Rect.fromLTWH(42, 32, 396, 160),
          const ui.Radius.circular(70),
        ),
      );
      c.drawRect(area, ui.Paint()..shader = shader);
      final img = await result.endRecording().toImage(w, h);
      final a = (await source.toByteData())!, b = (await img.toByteData())!;
      int changed = 0;
      for (int y = 40; y < 180; y++) {
        for (int x = 46; x < 430; x++) {
          final offset = (y * w + x) * 4;
          final diff = (a.getUint8(offset) - b.getUint8(offset)).abs();
          if (x > 100 && x < 380 && y > 68 && y < 155 && diff > 2) {
            fail('Changed centre at $x, $y');
          }
          if (x < 70 && y > 85 && y < 140 && diff > 45) {
            changed++;
          }
        }
      }
      expect(changed, greaterThan(100));
      if (const bool.fromEnvironment('PREVIEW')) {
        final png = await img.toByteData(format: ui.ImageByteFormat.png);
        await File('v15Lens.png').writeAsBytes(png!.buffer.asUint8List());
      }
      shader.dispose();
      source.dispose();
      img.dispose();
    });
    expect(tester.takeException(), isNull);
  });
}
