import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jarvis/main.dart';
import 'package:jarvis/personal.dart';
import 'package:jarvis/studio.dart';

void main() {
  test(
    'Only studio changes are committed and legacy event packs are ignored',
    () {
      final saved = Personal(
        '{"profile":2,"tone.reply":4,"on.send":false,"length":1,"autoColor":true}',
      );
      expect(saved.tone('reply'), 2);
      expect(saved.data.containsKey('autoColor'), false);
      saved.applyStudio(Personal('{"length":2,"profile":3,"material":5}'));
      expect(saved.index('length'), 1);
      expect(saved.enabled('send'), true);
      expect(saved.look.material, 5);
      expect(saved.tone('reply'), 3);
    },
  );
  testWidgets(
    'Plan waits three seconds after opening, saves opt-out and never sends the draft',
    (t) async {
      t.view.physicalSize = const Size(360, 780);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      FlutterSecureStorage.setMockInitialValues({});
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await t.pumpWidget(Atlas(keyValue: '', prefs: prefs));
      Future<void> wait() async {
        await t.pump();
        await t.pump(const Duration(milliseconds: 700));
        await t.pump();
      }

      Future<void> tap(Finder f) async {
        await t.tap(f);
        await wait();
      }

      await wait();
      expect(t.testTextInput.isVisible, isFalse);
      final editor = find.byType(EditableText);
      final focus = t.widget<EditableText>(editor).focusNode;
      expect(focus.canRequestFocus, isFalse);
      focus.requestFocus();
      await wait();
      expect(focus.hasFocus, isFalse);
      expect(t.testTextInput.isVisible, isFalse);
      await tap(find.bySemanticsLabel('Меню чата'));
      await tap(find.text('Составить план'));
      expect(find.byType(PlanHelp), findsOneWidget);
      await tap(find.text('Не показывать больше'));
      await t.pump(const Duration(seconds: 2));
      expect(find.text('Понял'), findsNothing);
      await t.pump(const Duration(milliseconds: 400));
      await tap(find.text('Понял'));
      expect(prefs.getBool('skipPlanHelp'), true);
      expect(find.byType(PlanHelp), findsNothing);
      await tap(find.bySemanticsLabel('Меню чата'));
      await tap(find.text('Составить план'));
      expect(find.byType(PlanHelp), findsNothing);
      expect(
        t.widget<EditableText>(find.byType(EditableText).first).controller.text,
        '',
      );
      expect(find.text('Агент'), findsOneWidget);
      await tap(find.text('Агент'));
      expect(find.text('Агент'), findsNothing);
      await t.tap(find.byKey(const Key('composer-surface')));
      await t.pump();
      await t.pump();
      expect(focus.hasFocus, isTrue);
      expect(t.testTextInput.isVisible, isTrue);
      await t.enterText(find.byType(EditableText), 'агент, план выходных');
      await wait();
      expect(find.text('Агент'), findsOneWidget);
      expect(
        t.widget<EditableText>(find.byType(EditableText)).controller.text,
        'план выходных',
      );
      expect(t.testTextInput.isVisible, isTrue);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await wait();
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await wait();
      expect(t.testTextInput.isVisible, isFalse);
      expect(focus.canRequestFocus, isFalse);
      expect(find.text('Агент'), findsOneWidget);
      await t.tap(find.byKey(const Key('composer-surface')));
      await t.pump();
      await t.pump();
      await t.enterText(find.byType(EditableText), '');
      await wait();
      expect(find.text('Агент'), findsOneWidget);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
}
