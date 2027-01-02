import 'package:adaptive_planner/Dialogs/app_dialogs.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The mood check-in can open while "Login successful!" is showing. The message
/// used to close the check-in instead of itself, and then blocked every tap.
void main() {
  final messages = <String, Future<void> Function(BuildContext)>{
    'bottom message': (context) =>
        showFloatingBottomDialog(context, message: 'Saved'),
    'centred message': (context) =>
        showAutoDismissDialog(context, title: 'Done', message: 'Saved'),
  };

  messages.forEach((name, show) {
    testWidgets('$name closes itself and leaves a later window open',
        (tester) async {
      await tester.pumpWidget(const MaterialApp(home: Scaffold()));
      final context = tester.element(find.byType(Scaffold));

      var closed = false;
      show(context).then((_) => closed = true);
      await tester.pump(const Duration(milliseconds: 500));
      showDialog<void>(
        context: context,
        builder: (_) => const AlertDialog(title: Text('How are you feeling?')),
      );
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(closed, isTrue);
      expect(find.text('Saved'), findsNothing);
      expect(find.text('How are you feeling?'), findsOneWidget);
    });
  });
}
