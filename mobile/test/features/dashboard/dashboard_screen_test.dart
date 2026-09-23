import 'dart:async';
import 'dart:ui';

import 'package:ego_mobile/core/errors/app_exception.dart';
import 'package:ego_mobile/widgets/feedback/skeleton_job_list.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../test_support/test_app.dart';

/// Task 16 Step 14's exact checklist, one test each (loosely paired where
/// natural).
void main() {
  testWidgets('1. Dashboard opens without authentication', (tester) async {
    await tester.pumpWidget(buildTestApp(firebaseAuth: signedOutFirebaseAuth()));
    await tester.pumpAndSettle();

    expect(find.text('INAIVU'), findsOneWidget);
    // No forced navigation to a sign-in screen happened.
    expect(find.text('Sign in to Inaivu'), findsNothing);
  });

  testWidgets('2. Worker mode is displayed (the default)', (tester) async {
    await tester.pumpWidget(buildTestApp(firebaseAuth: signedOutFirebaseAuth()));
    await tester.pumpAndSettle();

    expect(find.text('Available jobs'), findsOneWidget); // Worker-mode-only content
    expect(find.text('Worker'), findsOneWidget); // mode switch shows Worker selected
  });

  testWidgets('3. Business mode can be selected', (tester) async {
    await tester.pumpWidget(buildTestApp(firebaseAuth: signedOutFirebaseAuth()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Business'));
    await tester.pumpAndSettle();

    expect(find.text('Available jobs'), findsNothing); // Worker-only content gone
    expect(find.textContaining('post jobs'), findsOneWidget); // Business sign-in prompt copy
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

    await tester.tap(find.text('Business'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Worker'));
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
    expect(find.textContaining('₹1500.00'), findsWidgets);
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

    await tester.tap(find.text('Profile')); // Worker mode's protected bottom-nav destination
    await tester.pumpAndSettle();

    expect(find.text('Sign in to Inaivu'), findsOneWidget);
  });

  testWidgets('10a. Authenticated user with a Worker profile sees real worker capabilities', (tester) async {
    final (auth, _) = signedInFirebaseAuth();
    final workerApiService = MockWorkerApiService();
    when(() => workerApiService.getMyProfile()).thenAnswer((_) async => fakeWorkerJson(name: 'Jane Doe'));

    await tester.pumpWidget(buildTestApp(firebaseAuth: auth, workerApiService: workerApiService));
    await tester.pumpAndSettle();

    expect(find.text('Welcome back, Jane Doe'), findsOneWidget);
    expect(find.text('My worker profile'), findsOneWidget);
    expect(find.text('My applications'), findsOneWidget);
    expect(find.text('Set up profile'), findsNothing); // has a profile - no setup CTA
  });

  testWidgets('10b. Authenticated user with NO Worker profile yet sees a setup CTA, not a fake profile', (
    tester,
  ) async {
    final (auth, _) = signedInFirebaseAuth();
    final workerApiService = MockWorkerApiService();
    when(() => workerApiService.getMyProfile()).thenThrow(const NotFoundException());

    await tester.pumpWidget(buildTestApp(firebaseAuth: auth, workerApiService: workerApiService));
    await tester.pumpAndSettle();

    expect(find.text('Set up your worker profile to start applying for jobs.'), findsOneWidget);
    expect(find.text('Set up profile'), findsOneWidget);
    expect(find.textContaining('Welcome back'), findsNothing);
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
