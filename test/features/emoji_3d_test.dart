import 'dart:io';

import 'package:adaptive_planner/Dialogs/app_dialogs.dart';
import 'package:adaptive_planner/Dialogs/mood_check_in_dialog.dart';
import 'package:adaptive_planner/Widgets/emoji_3d.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every emoji has its picture, and the licence ships with them', () {
    for (final emoji in AppEmoji.values) {
      expect(File(emoji.asset).existsSync(), isTrue, reason: emoji.asset);
    }
    expect(File('assets/emoji/LICENSE.txt').existsSync(), isTrue);
    expect(
        File('pubspec.yaml').readAsStringSync(), contains('- assets/emoji/\n'));
  });

  test('a saved mood finds its face, whatever the capitals', () {
    expect(AppEmoji.forMood('Happy'), AppEmoji.happy);
    expect(AppEmoji.forMood('stressed'), AppEmoji.stressed);
    expect(AppEmoji.forMood(null), AppEmoji.thinking);
    expect(AppEmoji.forMood('something else'), AppEmoji.thinking);
  });

  for (final size in const [Size(390, 844), Size(320, 640), Size(1280, 900)]) {
    testWidgets('the mood window fits 3D faces at ${size.width}',
        (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const MaterialApp(home: MoodCheckInDialog()));
      await tester.pumpAndSettle();

      final shown = tester
          .widgetList<Emoji3D>(find.byType(Emoji3D))
          .map((e) => e.emoji)
          .toSet();
      expect(
          shown,
          AppEmoji.values
              .toSet()
              .difference({AppEmoji.thinking, AppEmoji.party}));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a message can show an emoji in place of its icon',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: FloatingBottomDialog(
          message: 'Task completed!', emoji: AppEmoji.party),
    ));
    expect(find.byType(Emoji3D), findsOneWidget);
    expect(find.byType(Icon), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  });
}
