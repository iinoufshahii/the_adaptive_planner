import 'dart:convert';
import 'dart:io';

import 'package:adaptive_planner/Widgets/Responsive_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<BuildContext> contextAt(WidgetTester tester, double width) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 900);
    addTearDown(tester.view.reset);
    late BuildContext found;
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (context) {
        found = context;
        return const SizedBox();
      }),
    ));
    return found;
  }

  testWidgets('every width uses a short type scale that is easy to read',
      (tester) async {
    for (final width in [360.0, 390.0, 800.0, 1400.0]) {
      final context = await contextAt(tester, width);
      final steps = {
        ResponsiveUtils.getGreetingFontSize(context),
        ResponsiveUtils.getStatFontSize(context),
        ResponsiveUtils.getTitleFontSize(context),
        ResponsiveUtils.getBodyFontSize(context),
        ResponsiveUtils.getButtonFontSize(context),
        ResponsiveUtils.getSubtitleFontSize(context),
        ResponsiveUtils.getTabFontSize(context),
        ResponsiveUtils.getSmallFontSize(context),
        ResponsiveUtils.getChipFontSize(context),
      };
      expect(steps.length, lessThanOrEqualTo(6), reason: 'at $width: $steps');
      expect(steps.every((s) => s >= 12), isTrue, reason: 'at $width: $steps');
      expect(ResponsiveUtils.getBodyFontSize(context), 16);
    }
  });

  test('the real Roboto weights ship with the app, so bold is not faked',
      () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final fonts = jsonDecode(await rootBundle.loadString('FontManifest.json'))
        as List<dynamic>;
    final roboto = fonts.firstWhere((f) => f['family'] == 'Roboto',
        orElse: () => {'fonts': []});
    final weights = {for (final f in roboto['fonts']) f['weight']};
    expect(weights, containsAll([400, 500, 700]));
  });

  test('screens take text and corner sizes from the shared scale', () {
    final scaled = RegExp(r'(FontSize(\(context\))?) \* ');
    final corner = RegExp(r'radius: (ResponsiveUtils\.getCardPadding|cardPad)');
    final offScale = RegExp(r'fontSize: (1[01357]|18|19|22|24|26|28)\b');
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      final lines = file.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final where = '${file.path}:${i + 1} ${lines[i].trim()}';
        expect(scaled.hasMatch(lines[i]), isFalse, reason: where);
        expect(corner.hasMatch(lines[i]), isFalse, reason: where);
        expect(offScale.hasMatch(lines[i]), isFalse, reason: where);
      }
    }
  });
}
