import 'package:classkhata/features/help/presentation/pages/help_shortcuts_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('HelpShortcutsPage renders scopes, filters shortcuts, and tests keys interactively',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      const MaterialApp(
        home: HelpShortcutsPage(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Help & Keyboard Shortcuts Training'), findsOneWidget);
    expect(find.text('Interactive Shortcut Practice Zone'), findsOneWidget);
    expect(find.text('Global Search Palette'), findsOneWidget);
    expect(find.text('Complete Checkout & Print Receipt'), findsOneWidget);
    expect(find.text('Save Purchase Bill & Stock In'), findsOneWidget);

    // Filter to POS Sale Counter scope only
    await tester.tap(find.text('POS Sale Counter'));
    await tester.pumpAndSettle();
    expect(find.text('Complete Checkout & Print Receipt'), findsOneWidget);
    expect(find.text('Global Search Palette'), findsNothing);

    // Reset to All Scopes and test drill chip interaction
    await tester.tap(find.text('All Scopes'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Jump to item/catalog search (F2)'));
    await tester.pumpAndSettle();
    expect(find.text('Training Checklist (1 / 5 practiced):'), findsOneWidget);
    expect(find.textContaining('[POS Counter] Focus Item Search Bar'), findsOneWidget);

    // Test real keyboard press inside Interactive Practice Zone
    await tester.tap(find.text('Click to Practice Keys'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.f8);
    await tester.pumpAndSettle();
    expect(find.text('Training Checklist (2 / 5 practiced):'), findsOneWidget);

    // Search filter narrows shortcuts cleanly
    await tester.enterText(find.byType(TextField).first, 'Family');
    await tester.pumpAndSettle();
    expect(find.text('Quick Fee Collection Wizard'), findsOneWidget);
    expect(find.text('Clear Cart'), findsNothing);
  });
}
