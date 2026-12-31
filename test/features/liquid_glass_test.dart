import 'package:adaptive_planner/Widgets/liquid_glass.dart';
import 'package:adaptive_planner/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const items = [
    BottomNavigationBarItem(icon: Icon(Icons.home), label: 'Home'),
    BottomNavigationBarItem(icon: Icon(Icons.book), label: 'Journal'),
    BottomNavigationBarItem(icon: Icon(Icons.task), label: 'Tasks'),
  ];

  testWidgets('every page gets the liquid background', (tester) async {
    for (final theme in [appTheme, darkTheme]) {
      await tester.pumpWidget(MaterialApp(
        key: ValueKey(theme.brightness),
        theme: theme,
        home: const Scaffold(body: Text('Page')),
      ));
      expect(
        find.ancestor(
            of: find.text('Page'), matching: find.byType(LiquidBackground)),
        findsOneWidget,
      );
    }
  });

  testWidgets('the bar reports taps and slides its drop to the tab',
      (tester) async {
    var index = 0;
    await tester.pumpWidget(MaterialApp(
      theme: appTheme,
      home: StatefulBuilder(
        builder: (context, setState) => Scaffold(
          bottomNavigationBar: LiquidNavBar(
            currentIndex: index,
            onTap: (i) => setState(() => index = i),
            items: items,
          ),
        ),
      ),
    ));
    final drop = find.byType(FractionallySizedBox);

    await tester.tap(find.byIcon(Icons.task));
    await tester.pumpAndSettle();

    expect(index, 2);
    expect(tester.getCenter(drop).dx,
        closeTo(tester.getCenter(find.byIcon(Icons.task)).dx, 1));
  });

  testWidgets('high contrast draws solid panels without blur', (tester) async {
    Widget app({required bool highContrast}) => MaterialApp(
          theme: appTheme,
          home: MediaQuery(
            data: MediaQueryData(highContrast: highContrast),
            child: const LiquidGlass(child: Text('Panel')),
          ),
        );

    await tester.pumpWidget(app(highContrast: false));
    expect(find.byType(BackdropFilter), findsOneWidget);

    await tester.pumpWidget(app(highContrast: true));
    expect(find.byType(BackdropFilter), findsNothing);
    expect(find.text('Panel'), findsOneWidget);
  });
}
