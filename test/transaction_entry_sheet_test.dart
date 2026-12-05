import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vitt_app/core/theme/app_theme.dart';
import 'package:vitt_app/features/transactions/transaction_entry_sheet.dart';

void main() {
  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
  });
  Future<void> mount(
    WidgetTester tester,
    Future<int> Function(Map<String, dynamic>) save, {
    bool dark = false,
    double scale = 1,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: Scaffold(body: TransactionEntrySheet(onSave: save)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('validation prevents empty and nonfinite financial writes', (
    tester,
  ) async {
    var saves = 0;
    await mount(tester, (_) async {
      saves++;
      return 1;
    });
    await tester.tap(find.text('Save transaction'));
    await tester.pumpAndSettle();
    expect(saves, 0);
    expect(find.text('Enter an amount greater than zero.'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, 'NaN');
    await tester.enterText(find.byType(TextFormField).at(1), 'Sample coffee');
    await tester.tap(find.text('Save transaction'));
    await tester.pumpAndSettle();
    expect(saves, 0);
  });
  testWidgets('one in-flight save; failed write preserves fields for retry', (
    tester,
  ) async {
    final pending = Completer<int>();
    var saves = 0;
    await mount(tester, (_) {
      saves++;
      return pending.future;
    });
    await tester.enterText(find.byType(TextFormField).first, '50.25');
    await tester.enterText(find.byType(TextFormField).at(1), 'Sample coffee');
    await tester.tap(find.text('Save transaction'));
    await tester.pump();
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    expect(saves, 1);
    pending.complete(-1);
    await tester.pumpAndSettle();
    expect(find.text('50.25'), findsOneWidget);
    expect(find.text('Sample coffee'), findsOneWidget);
    expect(find.textContaining('Could not save this entry.'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNotNull,
    );
  });
  testWidgets(
    'income offers income categories; dark large text remains scrollable',
    (tester) async {
      await mount(tester, (_) async => -1, dark: true, scale: 2);
      await tester.tap(find.text('Income'));
      await tester.pumpAndSettle();
      expect(find.text('Salary & Income'), findsOneWidget);
      await tester.ensureVisible(find.text('Save transaction'));
      expect(tester.takeException(), isNull);
    },
  );
}
