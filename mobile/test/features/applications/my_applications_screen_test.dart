import 'package:inaivu_mobile/routing/route_paths.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

import '../../test_support/test_app.dart';

/// Task 17 Step 18, cases 11-12.
void main() {
  testWidgets('11. My Applications loads', (tester) async {
    final (auth, _) = signedInFirebaseAuth();
    final jobApiService = MockJobApiService();
    when(
      () => jobApiService.getJob('job-1'),
    ).thenAnswer((_) async => fakeJobJson(id: 'job-1', title: 'Fix leaking pipe'));
    final applicationApiService = MockApplicationApiService();
    when(
      () => applicationApiService.listMyApplications(
        limit: any(named: 'limit'),
        offset: any(named: 'offset'),
      ),
    ).thenAnswer(
      (_) async => [
        {'match_id': 'match-1', 'job_id': 'job-1', 'worker_id': 'worker-1', 'match_score': null, 'status': 'pending'},
      ],
    );

    await tester.pumpWidget(
      buildTestApp(firebaseAuth: auth, jobApiService: jobApiService, applicationApiService: applicationApiService),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Applied'));
    await tester.pumpAndSettle();

    expect(find.text('My applications'), findsOneWidget);
    expect(find.text('Fix leaking pipe'), findsOneWidget); // joined in from the real Job Details fetch
    expect(find.text('Pending'), findsOneWidget);
  });

  testWidgets('11b. My Applications shows a real empty state, not a blank screen', (tester) async {
    final (auth, _) = signedInFirebaseAuth();
    final applicationApiService = MockApplicationApiService();
    when(
      () => applicationApiService.listMyApplications(
        limit: any(named: 'limit'),
        offset: any(named: 'offset'),
      ),
    ).thenAnswer((_) async => []);

    await tester.pumpWidget(buildTestApp(firebaseAuth: auth, applicationApiService: applicationApiService));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Applied'));
    await tester.pumpAndSettle();

    expect(
      find.text("You haven't applied to any jobs yet. Browse jobs from the dashboard to get started."),
      findsOneWidget,
    );
  });

  testWidgets('12. Unauthenticated My Applications redirects to login', (tester) async {
    await tester.pumpWidget(buildTestApp(firebaseAuth: signedOutFirebaseAuth()));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Applied'));
    await tester.pumpAndSettle();

    expect(find.text('Enter your mobile number'), findsOneWidget);
    expect(find.text('My applications'), findsNothing);
  });

  testWidgets('17. Worker sees an updated application status without a manual refresh gesture (Task 19 Step 14)', (
    tester,
  ) async {
    // Simulates a Business having accepted the application server-side
    // between the Worker's first and second visit to this screen - the
    // SAME `match_id` now comes back with a different `status`, exactly
    // as a real re-fetch of updated Supabase data would.
    final (auth, _) = signedInFirebaseAuth();
    final jobApiService = MockJobApiService();
    when(
      () => jobApiService.getJob('job-1'),
    ).thenAnswer((_) async => fakeJobJson(id: 'job-1', title: 'Fix leaking pipe'));
    final applicationApiService = MockApplicationApiService();
    var reviewedByBusiness = false;
    when(
      () => applicationApiService.listMyApplications(
        limit: any(named: 'limit'),
        offset: any(named: 'offset'),
      ),
    ).thenAnswer(
      (_) async => [
        {
          'match_id': 'match-1',
          'job_id': 'job-1',
          'worker_id': 'worker-1',
          'match_score': null,
          'status': reviewedByBusiness ? 'accepted' : 'pending',
        },
      ],
    );

    await tester.pumpWidget(
      buildTestApp(firebaseAuth: auth, jobApiService: jobApiService, applicationApiService: applicationApiService),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Applied'));
    await tester.pumpAndSettle();
    expect(find.text('Pending'), findsOneWidget);

    // The Business reviews it while the Worker is elsewhere in the app.
    reviewedByBusiness = true;

    // Navigate away, then back - no manual pull-to-refresh gesture, just
    // re-entering the screen (the real flow: Worker leaves, comes back
    // later to check). `MyApplicationsScreen` has no bottom nav of its
    // own (unlike the dashboard) to tap "Home" from, so go back via the
    // router directly, then re-enter through the dashboard's real "Applications"
    // destination exactly as before.
    final context = tester.element(find.byType(Scaffold).first);
    GoRouter.of(context).go(RoutePaths.dashboard);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Applied'));
    await tester.pumpAndSettle();

    expect(find.text('Hired · 1'), findsOneWidget); // moved from Active to Hired
    expect(find.text('Pending'), findsNothing);
  });
}
