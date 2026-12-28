import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Render Android adaptive launcher layers', (t) async {
    await t.runAsync(() async {
      final recording = ui.PictureRecorder();
      final canvas = ui.Canvas(recording)
        ..scale(6)
        ..translate(-18, -18);
      canvas.clipRRect(
        ui.RRect.fromRectAndRadius(
          const ui.Rect.fromLTWH(18, 18, 72, 72),
          const ui.Radius.circular(17),
        ),
      );
      int layers = 0;
      for (final id in ['sky', 'core']) {
        final raw = await File(
          'android/app/src/main/res/drawable/orbit_$id.xml',
        ).readAsString();
        for (final line in raw.split('<path').skip(1)) {
          final attrs = {
            for (final m in RegExp(r'android:(\w+)="([^"]*)"').allMatches(line))
              m[1]!: m[2]!,
          };
          ui.Color col(String key) => ui.Color(
            int.parse(attrs[key]!.substring(1), radix: 16) | 0xff000000,
          );
          double num(String key) => double.parse(attrs[key]!);
          final p = ui.Paint();
          if (attrs.containsKey('fillColor')) {
            p.color = col('fillColor');
          } else {
            p.shader = ui.Gradient.linear(
              ui.Offset(num('startX'), num('startY')),
              ui.Offset(num('endX'), num('endY')),
              [col('startColor'), col('centerColor'), col('endColor')],
              [0, .5, 1],
            );
          }
          final path = ui.Path();
          for (final cmd in RegExp(
            r'([A-Z])([^A-Z]*)',
          ).allMatches(attrs['pathData']!)) {
            final a = RegExp(r'\d+')
                .allMatches(cmd[2]!)
                .map((e) => double.parse(e[0]!))
                .toList();
            switch (cmd[1]) {
              case 'M':
                path.moveTo(a[0], a[1]);
              case 'H':
                path.lineTo(a[0], a[0] == 0 ? 108 : 0);
              case 'V':
                path.lineTo(108, a[0]);
              case 'C':
                path.cubicTo(a[0], a[1], a[2], a[3], a[4], a[5]);
              case 'Q':
                path.quadraticBezierTo(a[0], a[1], a[2], a[3]);
              case 'Z':
                path.close();
              default:
                fail('Unknown icon path');
            }
          }
          canvas.drawPath(path, p);
          layers++;
        }
      }
      expect(layers, 7);
      final scene = recording.endRecording();
      if (const bool.fromEnvironment('PREVIEW')) {
        final image = await scene.toImage(432, 432);
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        await File('v20Icon.png').writeAsBytes(png!.buffer.asUint8List());
        image.dispose();
      }
      scene.dispose();
    });
  });
}
