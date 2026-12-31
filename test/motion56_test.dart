import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:jarvis/studio.dart';
import 'package:jarvis/personal.dart';
import 'package:jarvis/wallpaper.dart';
import 'package:jarvis/orb.dart';

void main() {
  testWidgets(
    'Only a fully covering page pauses the background, no time jump on return',
    (t) async {
      final nav = GlobalKey<NavigatorState>();
      final p = Personal()..data.addAll({'season': 2, 'scene': 1});
      await t.pumpWidget(
        MaterialApp(
          navigatorKey: nav,
          home: BackdropScene(
            style: p,
            mini: false,
            decoration: chatBackdrop(p, blue),
            child: const Center(child: Orb()),
          ),
        ),
      );
      final scene = t.state(find.byType(BackdropScene)) as dynamic;
      final flakes = t.state(find.byType(Festive)) as dynamic;
      final orb = t.state(find.byType(Orb)) as dynamic;
      final loops = <AnimationController>[scene.clock, flakes.clock, orb.anim];
      await t.pump(const Duration(seconds: 1));
      final start = loops.map((v) => v.value).toList();
      showModalBottomSheet<void>(
        context: nav.currentContext!,
        builder: (_) => const SizedBox(height: 150),
      );
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      for (final (i, loop) in loops.indexed) {
        expect(loop.isAnimating, true);
        expect(loop.value, greaterThan(start[i]));
      }
      nav.currentState!.pop();
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      await t.pump();
      openStudio(
        nav.currentContext!,
        p,
        allowSounds: false,
        typing: 1,
        font: 1,
      );
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      await t.pump();
      await t.pump();
      final frozen = loops.map((v) => v.value).toList();
      for (final loop in loops) {
        expect(loop.isAnimating, false);
      }
      await t.pump(const Duration(seconds: 9));
      nav.currentState!.pop();
      await t.pump();
      await t.pump();
      for (final (i, loop) in loops.indexed) {
        expect(loop.isAnimating, true);
        expect(loop.value, closeTo(frozen[i], .0001));
      }
      await t.pump(const Duration(milliseconds: 400));
      for (final (i, loop) in loops.indexed) {
        expect(loop.value, greaterThan(frozen[i]));
      }
      await t.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'All themes keep their outgoing layers until landing, zero density stops the clock',
    (t) async {
      final p = Personal();
      Future<void> draw() => t.pumpWidget(
        Directionality(textDirection: TextDirection.ltr, child: Festive(p)),
      );
      for (final id in [2, 3, 4, 5, 2, 3, 4, 5]) {
        p.data['season'] = id;
        await draw();
        await t.pump(const Duration(milliseconds: 75));
      }
      final state = t.state(find.byType(Festive)) as dynamic;
      expect(state.layers.length, 8);
      await t.pump(const Duration(seconds: 2));
      expect(state.layers.length, 1);
      p.data['density'] = 0.0;
      await draw();
      expect(state.layers, isEmpty);
      expect(state.clock.isAnimating, false);
      p.data['density'] = .5;
      await draw();
      expect(state.layers.length, 1);
      expect(state.clock.isAnimating, true);
      await t.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'Static backdrop reuses a local texture and invalidates on photo, effect or layout change',
    (t) async {
      final style = Personal();
      Future<void> draw({double blur = .35, double width = 160}) =>
          t.pumpWidget(
            MaterialApp(
              home: BackdropScene(
                style: style,
                mini: false,
                decoration: chatBackdrop(style, blue),
                child: Center(
                  child: SizedBox(
                    width: width,
                    height: 60,
                    child: Frost(
                      cacheWallpaper: true,
                      blur: blur,
                      amount: .8,
                      radius: 20,
                      child: const ColoredBox(color: Colors.white24),
                    ),
                  ),
                ),
              ),
            ),
          );
      await draw();
      RenderRegionBlur render() => t.renderObject(find.byType(RegionBlur));
      Future<void> settle() async {
        await t.pump(const Duration(milliseconds: 520));
        await t.runAsync(() async {
          for (int i = 0; i < 100 && !render().hasCache; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 10));
          }
        });
        await t.pump();
      }

      expect(render().hasCache, false);
      await settle();
      expect(render().hasCache, true);
      await draw();
      expect(render().hasCache, true);
      await draw(blur: .45);
      expect(render().hasCache, false);
      await settle();
      expect(render().hasCache, true);
      await draw(blur: .45, width: 120);
      expect(render().hasCache, false);
      style.data['scene'] = 2;
      style.data['backdrop'] = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=';
      await draw(blur: .45, width: 120);
      expect(render().hasCache, false);
      await settle();
      await settle();
      expect(render().hasCache, true);
      style.data['scene'] = 1;
      await draw();
      await t.pump(const Duration(seconds: 1));
      expect(render().hasCache, false);
      style.data['scene'] = 0;
      style.data['season'] = 3;
      await draw();
      await t.pump(const Duration(seconds: 1));
      expect(render().hasCache, false);
      await draw(blur: 0);
      expect(render().enabled, false);
      await t.pumpWidget(const SizedBox());
    },
  );
}
