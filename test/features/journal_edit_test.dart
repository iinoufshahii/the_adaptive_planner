import 'package:adaptive_planner/models/journal_entry.dart';
import 'package:adaptive_planner/screens/edit_journal_screen.dart';
import 'package:adaptive_planner/screens/journal_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('after an edit, only the new text is left to go back to',
      (tester) async {
    final entry = JournalEntry(
      id: 'j',
      userId: 'u',
      text: 'Old text',
      date: DateTime(2026, 12, 31),
    );
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => JournalReadingView(entry: entry))),
          child: const Text('List'),
        ),
      ),
    ));
    await tester.tap(find.text('List'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Edit Entry'));
    await tester.pumpAndSettle();

    Navigator.of(tester.element(find.byType(EditJournalEntryScreen)))
        .pop(entry.withText('New text', null));
    await tester.pumpAndSettle();
    expect(find.text('New text'), findsOneWidget);
    expect(find.text('Old text'), findsNothing);

    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();
    expect(find.text('List'), findsOneWidget);
  });
}
