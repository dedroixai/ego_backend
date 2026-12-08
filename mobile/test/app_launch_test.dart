import 'package:inaivu_mobile/core/errors/app_exception.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'test_support/test_app.dart';

/// End-to-end (within Flutter's test harness) verification of the launch
/// flow, public access, routing and the mode switch - all without a real
/// Firebase project or backend (only `FirebaseAuth` and the
/// `*ApiService`s are faked). See
/// `test/features/dashboard/dashboard_screen_test.dart` for the dashboard
/// checklist.
void main() {
  testWidgets('a signed-out launch opens on the welcome screen', (tester) async {
    await tester.pumpWidget(buildTestApp(firebaseAuth: signedOutFirebaseAuth(), initialLocation: '/welcome'));
    await tester.pumpAndSettle();

    expect(find.text('Work today.\nHire today.'), findsOneWidget);
    expect(find.text('I want work'), findsOneWidget);
    expect(find.text('I want to hire'), findsOneWidget);
  });

  testWidgets('"I want work" browses as a guest on the Find work home', (tester) async {
    await tester.pumpWidget(buildTestApp(firebaseAuth: signedOutFirebaseAuth(), initialLocation: '/welcome'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('I want work'));
    await tester.pumpAndSettle();

    expect(find.text('Find the right\nwork near you'), findsOneWidget);
    expect(find.text('Sign in'), findsWidgets); // guest header
  });

  testWidgets('"I want to hire" browses as a guest on the Hire workers home', (tester) async {
    await tester.pumpWidget(buildTestApp(firebaseAuth: signedOutFirebaseAuth(), initialLocation: '/welcome'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('I want to hire'));
    await tester.pumpAndSettle();

    expect(find.text('Hire verified\nworkers today'), findsOneWidget);
  });

  testWidgets('a signed-in launch skips the welcome screen', (tester) async {
    final (auth, _) = signedInFirebaseAuth();
    final workerApiService = MockWorkerApiService();
    when(() => workerApiService.getMyProfile()).thenThrow(const NotFoundException());

    await tester.pumpWidget(
      buildTestApp(firebaseAuth: auth, workerApiService: workerApiService, initialLocation: '/welcome'),
    );
    await tester.pumpAndSettle();

    expect(find.text('I want work'), findsNothing);
    expect(find.text('Find work'), findsOneWidget); // on the dashboard
  });

  testWidgets('tapping the public "Jobs" nav item routes there with no auth prompt', (tester) async {
    await tester.pumpWidget(buildTestApp(firebaseAuth: signedOutFirebaseAuth()));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Jobs'));
    await tester.pumpAndSettle();

    expect(find.text('Browse jobs'), findsOneWidget); // JobsScreen's headline
    expect(find.text('Enter your mobile number'), findsNothing); // never asked to sign in for a public route
  });

  testWidgets('tapping a protected nav item while signed out redirects to sign-in', (tester) async {
    await tester.pumpWidget(buildTestApp(firebaseAuth: signedOutFirebaseAuth()));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Applied')); // Worker mode's protected bottom-nav destination
    await tester.pumpAndSettle();

    expect(find.text('Enter your mobile number'), findsOneWidget);
  });

  testWidgets('switching Find work -> Hire workers changes the visible navigation/content', (tester) async {
    await tester.pumpWidget(buildTestApp(firebaseAuth: signedOutFirebaseAuth()));
    await tester.pumpAndSettle();

    expect(find.byTooltip('Applied'), findsOneWidget); // Worker mode's bottom-nav destination
    expect(find.byTooltip('Applicants'), findsNothing);

    await tester.tap(find.text('Hire workers'));
    await tester.pumpAndSettle();

    expect(find.byTooltip('Applied'), findsNothing);
    expect(find.byTooltip('Applicants'), findsOneWidget); // Business mode's bottom-nav destination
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

    await tester.tap(find.byTooltip('Applied'));
    await tester.pumpAndSettle();

    expect(find.text('My applications'), findsOneWidget); // MyApplicationsScreen's headline
  });
}
