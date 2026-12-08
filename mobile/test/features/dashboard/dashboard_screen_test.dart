import 'dart:async';
import 'dart:ui';

import 'package:inaivu_mobile/core/errors/app_exception.dart';
import 'package:inaivu_mobile/widgets/feedback/skeleton_job_list.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../test_support/test_app.dart';

/// Task 16 Step 14's exact checklist, one test each (loosely paired where
/// natural).
void main() {
  testWidgets('1. Dashboard opens without authentication', (tester) async {
    await tester.pumpWidget(buildTestApp(firebaseAuth: signedOutFirebaseAuth()));
    await tester.pumpAndSettle();

    expect(find.text('Find the right\nwork near you'), findsOneWidget);
    // No forced navigation to a sign-in screen happened.
    expect(find.text('Enter your mobile number'), findsNothing);
  });

  testWidgets('2. Worker mode is displayed (the default)', (tester) async {
    await tester.pumpWidget(buildTestApp(firebaseAuth: signedOutFirebaseAuth()));
    await tester.pumpAndSettle();

    expect(find.text('Available jobs'), findsOneWidget); // Worker-mode-only content
    expect(find.text('Find work'), findsOneWidget); // mode switch
    expect(find.text('Hire workers'), findsOneWidget);
  });

  testWidgets('3. Business mode can be selected', (tester) async {
    await tester.pumpWidget(buildTestApp(firebaseAuth: signedOutFirebaseAuth()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Hire workers'));
    await tester.pumpAndSettle();

    expect(find.text('Available jobs'), findsNothing); // Worker-only content gone
    expect(find.text('Hire verified\nworkers today'), findsOneWidget);
    expect(find.text('Post a job — free'), findsOneWidget);
  });

  testWidgets('4. Switching mode does not log the user out', (tester) async {
    final (auth, _) = signedInFirebaseAuth();
    final userApiService = MockUserApiService();
    when(() => userApiService.getCurrentUser()).thenThrow(const ServerException());
    final workerApiService = MockWorkerApiService();
    when(() => workerApiService.getMyProfile()).thenThrow(const NotFoundException());
    final businessApiService = MockBusinessApiService();
    when(() => businessApiService.getMyProfile()).thenThrow(const NotFoundException());

    await tester.pumpWidget(
      buildTestApp(
        firebaseAuth: auth,
        userApiService: userApiService,
        workerApiService: workerApiService,
        businessApiService: businessApiService,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Sign in'), findsNothing); // signed in

    await tester.tap(find.text('Hire workers'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Find work'));
    await tester.pumpAndSettle();

    verifyNever(() => auth.signOut());
    expect(find.text('Sign in'), findsNothing); // still signed in after switching back and forth
  });

  testWidgets('5. Public jobs load', (tester) async {
    final jobApiService = MockJobApiService();
    when(
      () => jobApiService.listJobs(
        status: any(named: 'status'),
        categoryId: any(named: 'categoryId'),
        location: any(named: 'location'),
        search: any(named: 'search'),
        limit: any(named: 'limit'),
        offset: any(named: 'offset'),
      ),
    ).thenAnswer((_) async => [fakeJobJson(title: 'Fix leaking pipe')]);

    await tester.pumpWidget(buildTestApp(firebaseAuth: signedOutFirebaseAuth(), jobApiService: jobApiService));
    await tester.pumpAndSettle();

    // findsWidgets (1+), not findsOneWidget - the same mocked job can
    // legitimately appear in both "Jobs near you" (location-matched) and
    // "Available jobs" now that both sections exist.
    expect(find.text('Fix leaking pipe'), findsWidgets);
    expect(find.textContaining('₹1,500'), findsWidgets);
    // A trade icon (matched from the job's real category, "Plumbing"),
    // never a plain initial letter.
    expect(find.byIcon(Icons.plumbing_outlined), findsWidgets);
  });

  testWidgets('6. Loading state appears', (tester) async {
    final jobApiService = MockJobApiService();
    final completer = Completer<List<dynamic>>();
    when(
      () => jobApiService.listJobs(
        status: any(named: 'status'),
        categoryId: any(named: 'categoryId'),
        location: any(named: 'location'),
        search: any(named: 'search'),
        limit: any(named: 'limit'),
        offset: any(named: 'offset'),
      ),
    ).thenAnswer((_) => completer.future);

    await tester.pumpWidget(buildTestApp(firebaseAuth: signedOutFirebaseAuth(), jobApiService: jobApiService));
    await tester.pump(); // one frame - the fetch hasn't resolved yet

    // Skeleton job cards (not a bare spinner+text) - see SkeletonJobList's
    // doc comment.
    expect(find.byType(SkeletonJobList), findsOneWidget);

    completer.complete([]);
    await tester.pumpAndSettle();
  });

  testWidgets('7. Empty state appears', (tester) async {
    await tester.pumpWidget(buildTestApp(firebaseAuth: signedOutFirebaseAuth())); // default fake returns []
    await tester.pumpAndSettle();

    expect(find.text('No open jobs right now. Check back soon.'), findsOneWidget);
  });

  testWidgets('8. Error state appears', (tester) async {
    final jobApiService = MockJobApiService();
    when(
      () => jobApiService.listJobs(
        status: any(named: 'status'),
        categoryId: any(named: 'categoryId'),
        location: any(named: 'location'),
        search: any(named: 'search'),
        limit: any(named: 'limit'),
        offset: any(named: 'offset'),
      ),
    ).thenThrow(const NetworkException());

    await tester.pumpWidget(buildTestApp(firebaseAuth: signedOutFirebaseAuth(), jobApiService: jobApiService));
    await tester.pumpAndSettle();

    expect(find.text('No internet connection. Check your network and try again.'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget); // retry affordance, not a dead end
  });

  testWidgets('9. Unauthenticated protected action redirects to login', (tester) async {
    await tester.pumpWidget(buildTestApp(firebaseAuth: signedOutFirebaseAuth()));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Profile')); // Worker mode's protected bottom-nav destination
    await tester.pumpAndSettle();

    expect(find.text('Enter your mobile number'), findsOneWidget);
  });

  testWidgets('10a. Authenticated user with a Worker profile sees real worker capabilities', (tester) async {
    final (auth, _) = signedInFirebaseAuth();
    final workerApiService = MockWorkerApiService();
    when(() => workerApiService.getMyProfile()).thenAnswer((_) async => fakeWorkerJson(name: 'Jane Doe'));

    await tester.pumpWidget(buildTestApp(firebaseAuth: auth, workerApiService: workerApiService));
    await tester.pumpAndSettle();

    expect(find.text('Hi Jane 👋'), findsOneWidget);
    expect(find.text('For you'), findsOneWidget); // signed-in job tabs
    expect(find.text('Set up your worker profile'), findsNothing); // has a profile - no setup CTA
  });

  testWidgets('10b. Authenticated user with NO Worker profile yet sees a setup CTA, not a fake profile', (
    tester,
  ) async {
    final (auth, _) = signedInFirebaseAuth();
    final workerApiService = MockWorkerApiService();
    when(() => workerApiService.getMyProfile()).thenThrow(const NotFoundException());

    await tester.pumpWidget(buildTestApp(firebaseAuth: auth, workerApiService: workerApiService));
    await tester.pumpAndSettle();

    expect(find.text('Set up your worker profile'), findsOneWidget);
    expect(find.text('Hi there 👋'), findsOneWidget); // no fake name
  });

  testWidgets('Signed-in Business Home looks exactly like the guest Home - no job list, no counts', (tester) async {
    final (auth, _) = signedInFirebaseAuth();
    final businessApiService = MockBusinessApiService();
    when(() => businessApiService.getMyProfile()).thenAnswer((_) async => fakeBusinessJson());
    final jobApiService = fakeEmptyJobApiService();
    when(
      () => jobApiService.listMyJobs(limit: any(named: 'limit'), offset: any(named: 'offset')),
    ).thenAnswer((_) async => [fakeJobJson(title: 'Site Electrician')]);
    final applicationApiService = fakeEmptyApplicationApiService();
    when(
      () => applicationApiService.listApplicationsForJob(any(), limit: any(named: 'limit'), offset: any(named: 'offset')),
    ).thenAnswer((_) async => [fakeApplicantJson()]);

    await tester.pumpWidget(
      buildTestApp(
        firebaseAuth: auth,
        businessApiService: businessApiService,
        jobApiService: jobApiService,
        applicationApiService: applicationApiService,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hire workers'));
    await tester.pumpAndSettle();

    // The business's identity still shows in the header...
    expect(find.text('Acme Repairs'), findsOneWidget);
    // ...but the body is the same "Hire verified workers today" layout a
    // guest sees - the business's own jobs and their counts live only on
    // the Applicants tab (My Jobs) now, never on Home.
    expect(find.text('Hire verified\nworkers today'), findsOneWidget);
    expect(find.text('Active jobs'), findsNothing);
    expect(find.text('New applicants'), findsNothing);
    expect(find.text('Post a new job'), findsNothing);
    expect(find.text('Your jobs'), findsNothing);
    expect(find.text('Site Electrician'), findsNothing);
  });

  testWidgets('Signed-in Business header shows the same detected location as Find work', (tester) async {
    final (auth, _) = signedInFirebaseAuth();
    final businessApiService = MockBusinessApiService();
    when(() => businessApiService.getMyProfile()).thenAnswer((_) async => fakeBusinessJson());

    await tester.pumpWidget(buildTestApp(firebaseAuth: auth, businessApiService: businessApiService));
    await tester.pumpAndSettle();

    // Worker mode (the default) resolves and shows the device location.
    expect(find.text('Mumbai'), findsOneWidget);

    await tester.tap(find.text('Hire workers'));
    await tester.pumpAndSettle();

    // Same shared location, now shown at the top of Hire too - not a
    // second, independent one.
    expect(find.text('Mumbai'), findsOneWidget);
  });

  testWidgets('My Jobs (Applicants tab) is where a business sees its jobs and counts', (tester) async {
    final (auth, _) = signedInFirebaseAuth();
    final businessApiService = MockBusinessApiService();
    when(() => businessApiService.getMyProfile()).thenAnswer((_) async => fakeBusinessJson());
    final jobApiService = fakeEmptyJobApiService();
    when(
      () => jobApiService.listMyJobs(limit: any(named: 'limit'), offset: any(named: 'offset')),
    ).thenAnswer((_) async => [fakeJobJson(title: 'Site Electrician')]);
    final applicationApiService = fakeEmptyApplicationApiService();
    when(
      () => applicationApiService.listApplicationsForJob(any(), limit: any(named: 'limit'), offset: any(named: 'offset')),
    ).thenAnswer((_) async => [fakeApplicantJson()]);

    await tester.pumpWidget(
      buildTestApp(
        firebaseAuth: auth,
        businessApiService: businessApiService,
        jobApiService: jobApiService,
        applicationApiService: applicationApiService,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hire workers'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Applicants'));
    await tester.pumpAndSettle();

    expect(find.text('My jobs'), findsOneWidget);
    expect(find.text('Active jobs'), findsOneWidget);
    expect(find.text('New applicants'), findsOneWidget);
    expect(find.text('Site Electrician'), findsOneWidget);
    expect(find.text('1 new'), findsOneWidget); // one pending applicant, from the real endpoint
  });

  testWidgets('Step 12: no overflow on a small phone screen (320x568), even with several jobs', (tester) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1.0;

    final (auth, _) = signedInFirebaseAuth();
    final workerApiService = MockWorkerApiService();
    when(() => workerApiService.getMyProfile()).thenAnswer((_) async => fakeWorkerJson(name: 'Jane Doe'));
    final jobApiService = MockJobApiService();
    when(
      () => jobApiService.listJobs(
        status: any(named: 'status'),
        categoryId: any(named: 'categoryId'),
        location: any(named: 'location'),
        search: any(named: 'search'),
        limit: any(named: 'limit'),
        offset: any(named: 'offset'),
      ),
    ).thenAnswer(
      (_) async => List.generate(3, (i) => fakeJobJson(id: 'job-$i', title: 'A fairly long job title number $i')),
    );

    await tester.pumpWidget(
      buildTestApp(firebaseAuth: auth, workerApiService: workerApiService, jobApiService: jobApiService),
    );
    await tester.pumpAndSettle();

    // A RenderFlex/layout overflow throws a FlutterError caught by the
    // test framework as a real test failure - reaching this line with no
    // exception thrown IS the assertion.
    expect(tester.takeException(), isNull);
  });
}
