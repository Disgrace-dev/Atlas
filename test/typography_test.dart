import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jarvis/main.dart';
import 'package:jarvis/suggestions.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Inter keeps Russian quick actions readable at 360dp', (t) async {
    t.view.physicalSize = const Size(360, 740);
    t.view.devicePixelRatio = 1;
    final font = FontLoader('Inter')
      ..addFont(rootBundle.load('assets/Inter.ttf'));
    await t.runAsync(font.load);
    await t.pump();
    for (final (index, deck) in suggestions.indexed) {
      SharedPreferences.setMockInitialValues({'suggestions': index});
      final prefs = await SharedPreferences.getInstance();
      await t.pumpWidget(
        Atlas(key: ValueKey(index), keyValue: '', prefs: prefs),
      );
      await t.pump(const Duration(milliseconds: 600));
      for (final label in [
        'Чем помочь?',
        'Подключить OpenRouter',
        for (final item in deck) ...[item.$2, item.$3],
      ]) {
        final paragraph = t.renderObject<RenderParagraph>(find.text(label));

        final boxes = paragraph.getBoxesForSelection(
          TextSelection(baseOffset: 0, extentOffset: label.length),
        );
        expect(
          boxes.map((box) => box.top.round()).toSet(),
          hasLength(1),
          reason: label,
        );
      }
      expect(t.takeException(), isNull);
    }
  });
}
