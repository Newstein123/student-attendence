// Smoke test: the app starts on the login screen (no network needed).

import 'package:flutter_test/flutter_test.dart';

import 'package:attendease_app/main.dart';

void main() {
  testWidgets('App starts on the login screen', (WidgetTester tester) async {
    await tester.pumpWidget(const AttendEaseApp());

    expect(find.text('AttendEase'), findsOneWidget);
    expect(find.text('Log in'), findsOneWidget);
    expect(find.text('Create teacher account'), findsOneWidget);
  });

  testWidgets('Login form validates empty fields', (WidgetTester tester) async {
    await tester.pumpWidget(const AttendEaseApp());

    await tester.tap(find.text('Log in'));
    await tester.pump();

    expect(find.text('Please enter your email'), findsOneWidget);
    expect(find.text('Please enter your password'), findsOneWidget);
  });
}
