import 'dart:async';

import 'package:inaivu_mobile/core/errors/app_exception.dart';
import 'package:inaivu_mobile/services/api/application_api_service.dart';
import 'package:inaivu_mobile/services/api/job_api_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../test_support/test_app.dart';

/// Task 17 Step 18, cases 1-10 (cases 11-12, My Applications, are in
/// `my_applications_screen_test.dart`).
///
/// Every test reaches Job Details the real way a user would: pump the
/// app -> tap the "Jobs" bottom-nav destination -> tap the `JobCard` for
/// a job seeded via a mocked `JobApiService.listJobs` -> land on
/// `/jobs/:jobId`, where a separately-mocked `JobApiService.getJob`
/// controls what that test verifies - exercising the real
/// Dashboard -> Jobs -> Job Details navigation (Step 15), not the screen
/// in isolation.
Future<MockJobApiService> jobApiServiceReturning(String jobId, String title, {String status = 'open'}) async {
  final service = MockJobApiService();
  when(
    () => service.listJobs(
      status: any(named: 'status'),
      categoryId: any(named: 'categoryId'),
      location: any(named: 'location'),
      search: any(named: 'search'),
      limit: any(named: 'limit'),
      offset: any(named: 'offset'),
    ),
  ).thenAnswer((_) async => [fakeJobJson(id: jobId, title: title, status: status)]);
  return service;
}

Future<void> openJobsList(
  WidgetTester tester, {
  required FirebaseAuth firebaseAuth,
  required JobApiService jobApiService,
  ApplicationApiService? applicationApiService,
}) async {
  await tester.pumpWidget(
    buildTestApp(
      firebaseAuth: firebaseAuth,
      jobApiService: jobApiService,
      applicationApiService: applicationApiService,
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('Jobs'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('1. Job Details loading', (tester) async {
    final jobApiService = await jobApiServiceReturning('job-1', 'Fix leaking pipe');
    final completer = Completer<Map<String, dynamic>>();
    when(() => jobApiService.getJob('job-1')).thenAnswer((_) => completer.future);

    await openJobsList(tester, firebaseAuth: signedOutFirebaseAuth(), jobApiService: jobApiService);
    await tester.tap(find.text('Fix leaking pipe'));
    await tester.pump(); // let the route transition insert the new screen
    await tester.pump(); // the fetch itself still hasn't resolved yet

    expect(find.text('Loading job...'), findsOneWidget);

    completer.complete(fakeJobJson(id: 'job-1', title: 'Fix leaking pipe'));
    await tester.pumpAndSettle();
  });

  testWidgets('2. Job Details success', (tester) async {
    final jobApiService = await jobApiServiceReturning('job-1', 'Fix leaking pipe');
    when(() => jobApiService.getJob('job-1')).thenAnswer(
      (_) async => {
        'job_id': 'job-1',
        'hiring_party_id': 'business-1',
        'category_id': 'category-1',
        'title': 'Fix leaking pipe',
        'description': 'Kitchen sink is leaking badly.',
        'budget': '1500.00',
        'status': 'open',
        'location': 'Mumbai, Maharashtra',
        'created_at': DateTime.now().toIso8601String(),
      },
    );

    await openJobsList(tester, firebaseAuth: signedOutFirebaseAuth(), jobApiService: jobApiService);
    await tester.tap(find.text('Fix leaking pipe'));
    await tester.pumpAndSettle();

    expect(find.text('Kitchen sink is leaking badly.'), findsOneWidget);
    expect(find.textContaining('Mumbai'), findsWidgets);
  });

  testWidgets('3. Job not found', (tester) async {
    final jobApiService = await jobApiServiceReturning('job-missing', 'A job that gets deleted');
    when(() => jobApiService.getJob('job-missing')).thenThrow(const NotFoundException());

    await openJobsList(tester, firebaseAuth: signedOutFirebaseAuth(), jobApiService: jobApiService);
    await tester.tap(find.text('A job that gets deleted'));
    await tester.pumpAndSettle();

    expect(find.text('This job could not be found.'), findsOneWidget);
  });

  testWidgets('4. Job loading error', (tester) async {
    final jobApiService = await jobApiServiceReturning('job-1', 'Fix leaking pipe');
    when(() => jobApiService.getJob('job-1')).thenThrow(const NetworkException());

    await openJobsList(tester, firebaseAuth: signedOutFirebaseAuth(), jobApiService: jobApiService);
    await tester.tap(find.text('Fix leaking pipe'));
    await tester.pumpAndSettle();

    expect(find.text('No internet connection. Check your network and try again.'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });

  testWidgets('5. Apply button displayed', (tester) async {
    final jobApiService = await jobApiServiceReturning('job-1', 'Fix leaking pipe');
    when(
      () => jobApiService.getJob('job-1'),
    ).thenAnswer((_) async => fakeJobJson(id: 'job-1', title: 'Fix leaking pipe'));

    await openJobsList(tester, firebaseAuth: signedOutFirebaseAuth(), jobApiService: jobApiService);
    await tester.tap(find.text('Fix leaking pipe'));
    await tester.pumpAndSettle();

    expect(find.text('Apply now'), findsOneWidget);
  });

  testWidgets('6. Unauthenticated Apply redirects to login', (tester) async {
    final jobApiService = await jobApiServiceReturning('job-1', 'Fix leaking pipe');
    when(
      () => jobApiService.getJob('job-1'),
    ).thenAnswer((_) async => fakeJobJson(id: 'job-1', title: 'Fix leaking pipe'));

    await openJobsList(tester, firebaseAuth: signedOutFirebaseAuth(), jobApiService: jobApiService);
    await tester.tap(find.text('Fix leaking pipe'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Apply now'));
    await tester.pumpAndSettle();

    expect(find.text('Enter your mobile number'), findsOneWidget);
  });

  testWidgets('7. Authenticated Worker can submit application', (tester) async {
    final (auth, _) = signedInFirebaseAuth();
    final jobApiService = await jobApiServiceReturning('job-1', 'Fix leaking pipe');
    when(
      () => jobApiService.getJob('job-1'),
    ).thenAnswer((_) async => fakeJobJson(id: 'job-1', title: 'Fix leaking pipe'));
    final workerApiService = MockWorkerApiService();
    when(() => workerApiService.getMyProfile()).thenAnswer((_) async => fakeWorkerJson());
    final applicationApiService = MockApplicationApiService();
    when(
      () => applicationApiService.listMyApplications(
        limit: any(named: 'limit'),
        offset: any(named: 'offset'),
      ),
    ).thenAnswer((_) async => []);
    when(() => applicationApiService.applyToJob('job-1')).thenAnswer(
      (_) async => {
        'match_id': 'match-1',
        'job_id': 'job-1',
        'worker_id': 'worker-1',
        'match_score': null,
        'status': 'pending',
      },
    );

    await tester.pumpWidget(
      buildTestApp(
        firebaseAuth: auth,
        jobApiService: jobApiService,
        workerApiService: workerApiService,
        applicationApiService: applicationApiService,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Jobs'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fix leaking pipe'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Apply now'));
    await tester.pumpAndSettle();

    verify(() => applicationApiService.applyToJob('job-1')).called(1);
    expect(find.text('Application sent'), findsOneWidget);
  });

  testWidgets('8. Apply button shows loading state', (tester) async {
    final (auth, _) = signedInFirebaseAuth();
    final jobApiService = await jobApiServiceReturning('job-1', 'Fix leaking pipe');
    when(
      () => jobApiService.getJob('job-1'),
    ).thenAnswer((_) async => fakeJobJson(id: 'job-1', title: 'Fix leaking pipe'));
    final workerApiService = MockWorkerApiService();
    when(() => workerApiService.getMyProfile()).thenAnswer((_) async => fakeWorkerJson());
    final applicationApiService = MockApplicationApiService();
    when(
      () => applicationApiService.listMyApplications(
        limit: any(named: 'limit'),
        offset: any(named: 'offset'),
      ),
    ).thenAnswer((_) async => []);
    final applyCompleter = Completer<Map<String, dynamic>>();
    when(() => applicationApiService.applyToJob('job-1')).thenAnswer((_) => applyCompleter.future);

    await tester.pumpWidget(
      buildTestApp(
        firebaseAuth: auth,
        jobApiService: jobApiService,
        workerApiService: workerApiService,
        applicationApiService: applicationApiService,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Jobs'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fix leaking pipe'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Apply now'));
    // Flush the tap gesture's callback and the resulting state change
    // across a few frames - the submission itself is still deliberately
    // unresolved (`applyCompleter` isn't completed until after the
    // assertion below).
    await tester.pump();

    // `AppPrimaryButton` (the shared, existing button - Task 14) replaces
    // its label with a spinner while `isLoading` is true, exactly like
    // the Sign In/Register buttons already do - it never renders the
    // "Applying..." label text at all while loading, by design. A
    // spinner + a disabled button IS the loading state (Step 17: "show
    // loading state" / "disable the Apply button").
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Apply now'), findsNothing);
    final button = tester.widget<ElevatedButton>(find.byType(ElevatedButton));
    expect(button.onPressed, isNull); // disabled while submitting (Step 17)

    applyCompleter.complete({
      'match_id': 'match-1',
      'job_id': 'job-1',
      'worker_id': 'worker-1',
      'match_score': null,
      'status': 'pending',
    });
    await tester.pumpAndSettle();
  });

  testWidgets('9. Successful application shows confirmation', (tester) async {
    final (auth, _) = signedInFirebaseAuth();
    final jobApiService = await jobApiServiceReturning('job-1', 'Fix leaking pipe');
    when(
      () => jobApiService.getJob('job-1'),
    ).thenAnswer((_) async => fakeJobJson(id: 'job-1', title: 'Fix leaking pipe'));
    final workerApiService = MockWorkerApiService();
    when(() => workerApiService.getMyProfile()).thenAnswer((_) async => fakeWorkerJson());
    final applicationApiService = MockApplicationApiService();
    // Simulates the real backend honestly: no application exists yet on
    // the FIRST `GET /applications/me` (the pre-check when Job Details
    // loads), but the SECOND call - triggered by
    // `ApplyController.apply()`'s post-success `refresh()` - reflects the
    // just-created application, exactly as the real API would after a
    // real `POST`.
    var listCallCount = 0;
    when(
      () => applicationApiService.listMyApplications(
        limit: any(named: 'limit'),
        offset: any(named: 'offset'),
      ),
    ).thenAnswer((_) async {
      listCallCount++;
      if (listCallCount == 1) return [];
      return [
        {'match_id': 'match-1', 'job_id': 'job-1', 'worker_id': 'worker-1', 'match_score': null, 'status': 'pending'},
      ];
    });
    when(() => applicationApiService.applyToJob('job-1')).thenAnswer(
      (_) async => {
        'match_id': 'match-1',
        'job_id': 'job-1',
        'worker_id': 'worker-1',
        'match_score': null,
        'status': 'pending',
      },
    );

    await tester.pumpWidget(
      buildTestApp(
        firebaseAuth: auth,
        jobApiService: jobApiService,
        workerApiService: workerApiService,
        applicationApiService: applicationApiService,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Jobs'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fix leaking pipe'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply now'));
    await tester.pumpAndSettle();

    expect(find.text('Application sent'), findsOneWidget);
    expect(find.text('View my applications'), findsOneWidget);
    expect(find.text('Keep browsing'), findsOneWidget);

    // Back on the job, the button has flipped to the real post-submission
    // status, not a fabricated local object (Step 10) - it's re-derived
    // from `myApplicationsProvider`, which `ApplyController.apply`
    // refreshed.
    await tester.tap(find.text('Fix leaking pipe'));
    await tester.pumpAndSettle();
    expect(find.text('Applied'), findsOneWidget);
  });

  testWidgets('10. Duplicate application shows appropriate error', (tester) async {
    final (auth, _) = signedInFirebaseAuth();
    final jobApiService = await jobApiServiceReturning('job-1', 'Fix leaking pipe');
    when(
      () => jobApiService.getJob('job-1'),
    ).thenAnswer((_) async => fakeJobJson(id: 'job-1', title: 'Fix leaking pipe'));
    final workerApiService = MockWorkerApiService();
    when(() => workerApiService.getMyProfile()).thenAnswer((_) async => fakeWorkerJson());
    final applicationApiService = MockApplicationApiService();
    when(
      () => applicationApiService.listMyApplications(
        limit: any(named: 'limit'),
        offset: any(named: 'offset'),
      ),
    ).thenAnswer((_) async => []); // not yet applied, per the pre-check
    when(
      () => applicationApiService.applyToJob('job-1'),
    ).thenThrow(const ConflictException('You have already applied to this job.'));

    await tester.pumpWidget(
      buildTestApp(
        firebaseAuth: auth,
        jobApiService: jobApiService,
        workerApiService: workerApiService,
        applicationApiService: applicationApiService,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Jobs'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fix leaking pipe'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply now'));
    await tester.pumpAndSettle();

    expect(find.text('You have already applied to this job.'), findsOneWidget);
    // No fake application was created client-side - the button is usable
    // again (reset back to "Apply"), not stuck showing a false success.
    expect(find.text('Apply now'), findsOneWidget);
  });

  testWidgets('Step 16: a 401 during submission redirects to sign-in (session expired mid-session)', (tester) async {
    // A plain `signedInFirebaseAuth()` mock can't model "the client thinks
    // it's still signed in, then a 401 forces a real local sign-out" -
    // that transition needs stateful mocking (a real broadcast stream +
    // a `currentUser` that actually changes), the same pattern
    // `auth_flow_test.dart` uses for the equivalent reason.
    final firebaseAuth = MockFirebaseAuth();
    final user = MockUser();
    when(() => user.uid).thenReturn('test-uid');
    when(() => user.email).thenReturn('worker@example.com');
    final authStateController = StreamController<User?>.broadcast();
    addTearDown(authStateController.close);
    when(() => firebaseAuth.authStateChanges()).thenAnswer((_) => authStateController.stream);
    User? currentUser = user;
    when(() => firebaseAuth.currentUser).thenAnswer((_) => currentUser);
    when(() => firebaseAuth.signOut()).thenAnswer((_) async {
      currentUser = null;
    });

    final jobApiService = await jobApiServiceReturning('job-1', 'Fix leaking pipe');
    when(
      () => jobApiService.getJob('job-1'),
    ).thenAnswer((_) async => fakeJobJson(id: 'job-1', title: 'Fix leaking pipe'));
    final workerApiService = MockWorkerApiService();
    when(() => workerApiService.getMyProfile()).thenAnswer((_) async => fakeWorkerJson());
    final applicationApiService = MockApplicationApiService();
    when(
      () => applicationApiService.listMyApplications(
        limit: any(named: 'limit'),
        offset: any(named: 'offset'),
      ),
    ).thenAnswer((_) async => []);
    when(
      () => applicationApiService.applyToJob('job-1'),
    ).thenThrow(const UnauthorizedException('Invalid authentication token.'));

    await tester.pumpWidget(
      buildTestApp(
        firebaseAuth: firebaseAuth,
        jobApiService: jobApiService,
        workerApiService: workerApiService,
        applicationApiService: applicationApiService,
      ),
    );
    authStateController.add(user); // establish subscription, then emit (see auth_flow_test.dart)
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Jobs'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fix leaking pipe'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply now'));
    await tester.pump();
    authStateController.add(null); // the forced signOut() firing its own state change
    await tester.pumpAndSettle();

    verify(() => firebaseAuth.signOut()).called(1);
    expect(find.text('Enter your mobile number'), findsOneWidget);
  });

  testWidgets('Step 15: the back button returns to the Jobs list, not out of the app', (tester) async {
    final jobApiService = await jobApiServiceReturning('job-1', 'Fix leaking pipe');
    when(
      () => jobApiService.getJob('job-1'),
    ).thenAnswer((_) async => fakeJobJson(id: 'job-1', title: 'Fix leaking pipe'));

    await openJobsList(tester, firebaseAuth: signedOutFirebaseAuth(), jobApiService: jobApiService);
    await tester.tap(find.text('Fix leaking pipe'));
    await tester.pumpAndSettle();

    expect(find.text('Apply now'), findsOneWidget); // on Job Details
    // A real back arrow exists - only true when the navigation was a real
    // `push` (something to pop), not a `go` (which replaces the whole
    // stack and leaves nothing poppable, the bug this test guards
    // against - see job_list_view.dart's Step 15 fix).
    expect(find.byTooltip('Back'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.text('Browse jobs'), findsOneWidget); // back on the Jobs list, not exited
    expect(find.text('Apply now'), findsNothing);
  });
}
