import 'package:ego_mobile/core/errors/app_exception.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'test_support/test_app.dart';

/// End-to-end (within Flutter's test harness) verification of the
/// dashboard's public-access/routing/mode-switch behavior - all without a
/// real Firebase project or a real backend (only `FirebaseAuth` and the
/// `*ApiService`s are faked; every layer above them runs for real,
/// exactly as in the shipped app). See
/// `test/features/dashboard/dashboard_screen_test.dart` for the full
/// Task 16 Step 14 checklist.
void main() {
  testWidgets('the app launches and shows the public dashboard with no sign-in', (tester) async {
    await tester.pumpWidget(buildTestApp(firebaseAuth: signedOutFirebaseAuth()));
    await tester.pumpAndSettle();

    expect(find.text('INAIVU'), findsOneWidget);
    expect(find.text('Sign in'), findsWidgets); // shown because signed out (app bar + inline CTA)
  });

  testWidgets('tapping the public "Jobs" nav item routes there with no auth prompt', (tester) async {
    await tester.pumpWidget(buildTestApp(firebaseAuth: signedOutFirebaseAuth()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Jobs'));
    await tester.pumpAndSettle();

    expect(find.text('Browse jobs'), findsOneWidget); // JobsScreen's AppBar title
    expect(find.text('Sign in to Inaivu'), findsNothing); // never asked to sign in for a public route
  });

  testWidgets('tapping a protected nav item while signed out redirects to sign-in', (tester) async {
    await tester.pumpWidget(buildTestApp(firebaseAuth: signedOutFirebaseAuth()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Applications')); // Worker mode's protected bottom-nav destination
    await tester.pumpAndSettle();

    expect(find.text('Sign in to Inaivu'), findsOneWidget);
  });

  testWidgets('switching Worker -> Business mode changes the visible navigation/content', (tester) async {
    await tester.pumpWidget(buildTestApp(firebaseAuth: signedOutFirebaseAuth()));
    await tester.pumpAndSettle();

    expect(find.text('Applications'), findsOneWidget); // Worker mode's bottom-nav destination
    expect(find.text('My Jobs'), findsNothing);

    await tester.tap(find.text('Business'));
    await tester.pumpAndSettle();

    expect(find.text('Applications'), findsNothing);
    expect(find.text('My Jobs'), findsOneWidget); // Business mode's bottom-nav destination
  });

  testWidgets('a signed-in user sees no "Sign in" button and can reach a protected route directly', (tester) async {
    final (auth, _) = signedInFirebaseAuth();
    final userApiService = MockUserApiService();
    when(() => userApiService.getCurrentUser()).thenThrow(const ServerException());
    final workerApiService = MockWorkerApiService();
    when(() => workerApiService.getMyProfile()).thenThrow(const NotFoundException());

    await tester.pumpWidget(
      buildTestApp(firebaseAuth: auth, userApiService: userApiService, workerApiService: workerApiService),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sign in'), findsNothing);

    await tester.tap(find.text('Applications'));
    await tester.pumpAndSettle();

    expect(find.text('My applications'), findsOneWidget); // MyApplicationsScreen's real AppBar title
  });
}
