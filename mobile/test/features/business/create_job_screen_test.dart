import 'dart:async';

import 'package:inaivu_mobile/core/errors/app_exception.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../test_support/test_app.dart';

/// Task 18 Step 17, Job creation cases (7-12). Reaches
/// `/business/jobs/create` the real way: sign in -> Hire workers -> the
/// Applicants tab (My jobs) -> the "+" button. Only used by tests whose mocked fetches
/// all resolve synchronously (test 8, which deliberately leaves the
/// categories fetch pending, drives its own navigation with bounded
/// `pump()`s instead - see its own comment for why).
Future<void> openCreateJob(
  WidgetTester tester, {
  required MockBusinessApiService businessApiService,
  MockJobCategoryApiService? jobCategoryApiService,
  MockJobApiService? jobApiService,
}) async {
  await tester.pumpWidget(
    buildTestApp(
      firebaseAuth: signedInFirebaseAuth().$1,
      businessApiService: businessApiService,
      jobCategoryApiService: jobCategoryApiService,
      jobApiService: jobApiService,
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Hire workers'));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('Applicants'));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('Create job'));
  await tester.pumpAndSettle();
}

/// Fills step 1 of "Post a job" (category via the picker sheet, title,
/// pay, description) and continues to step 2.
Future<void> fillStepOne(WidgetTester tester, {String title = 'Fix leaking pipe'}) async {
  await tester.tap(find.byKey(const Key('category-picker')));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Plumbing').last);
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const Key('job-title-field')), title);
  await tester.enterText(find.byKey(const Key('job-budget-field')), '1500');
  await tester.enterText(find.byKey(const Key('job-description-field')), 'Kitchen sink is leaking badly.');
  await tester.tap(find.text('Review & post'));
  await tester.pumpAndSettle();
}

void stubCreate(MockJobApiService jobApiService, Future<Map<String, dynamic>> Function() answer) {
  when(
    () => jobApiService.createJob(
      categoryId: any(named: 'categoryId'),
      title: any(named: 'title'),
      description: any(named: 'description'),
      budget: any(named: 'budget'),
      location: any(named: 'location'),
      duration: any(named: 'duration'),
    ),
  ).thenAnswer((_) => answer());
}

void stubPublish(MockJobApiService jobApiService, Future<Map<String, dynamic>> Function() answer) {
  when(
    () => jobApiService.updateJob(
      any(),
      categoryId: any(named: 'categoryId'),
      title: any(named: 'title'),
      description: any(named: 'description'),
      budget: any(named: 'budget'),
      location: any(named: 'location'),
      duration: any(named: 'duration'),
      status: any(named: 'status'),
      imageUrl: any(named: 'imageUrl'),
    ),
  ).thenAnswer((_) => answer());
}

MockJobApiService jobServiceWithNoJobs() {
  final jobApiService = fakeEmptyJobApiService();
  when(
    () => jobApiService.listMyJobs(
      limit: any(named: 'limit'),
      offset: any(named: 'offset'),
    ),
  ).thenAnswer((_) async => []);
  return jobApiService;
}

void main() {
  testWidgets('7. Missing business profile blocks the form and guides to profile setup', (tester) async {
    final businessApiService = MockBusinessApiService();
    when(() => businessApiService.getMyProfile()).thenThrow(const NotFoundException());

    await openCreateJob(tester, businessApiService: businessApiService);

    expect(find.text('You need a business profile before you can post a job.'), findsOneWidget);
    expect(find.text('Set up business profile'), findsOneWidget);
    expect(find.byKey(const Key('job-title-field')), findsNothing);
  });
  testWidgets('8. Categories loading state', (tester) async {
    final businessApiService = MockBusinessApiService();
    when(() => businessApiService.getMyProfile()).thenAnswer((_) async => fakeBusinessJson());
    final jobCategoryApiService = MockJobCategoryApiService();
    final completer = Completer<List<dynamic>>();
    when(
      () => jobCategoryApiService.listJobCategories(
        limit: any(named: 'limit'),
        offset: any(named: 'offset'),
      ),
    ).thenAnswer((_) => completer.future);

    await tester.pumpWidget(
      buildTestApp(
        firebaseAuth: signedInFirebaseAuth().$1,
        businessApiService: businessApiService,
        jobCategoryApiService: jobCategoryApiService,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hire workers'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Applicants'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Create job'));
    // Not `pumpAndSettle()` - the categories fetch is deliberately left
    // pending, and `LoadingIndicator`'s `CircularProgressIndicator` is an
    // indeterminate (forever-animating) spinner while it's up, which
    // would make `pumpAndSettle` time out (same reasoning as
    // `business_profile_screen_test.dart` test 1).
    await tester.pump(); // route transition
    await tester.pump(); // businessProfileStatus fetch resolves
    await tester.pump(); // categories fetch still unresolved

    expect(find.text('Loading categories...'), findsOneWidget);

    completer.complete([fakeJobCategoryJson()]);
    await tester.pumpAndSettle();
  });

  testWidgets('9. Posting creates the job, publishes it, and lands on Manage job', (tester) async {
    final businessApiService = MockBusinessApiService();
    when(() => businessApiService.getMyProfile()).thenAnswer((_) async => fakeBusinessJson());
    final jobApiService = jobServiceWithNoJobs();
    stubCreate(jobApiService, () async => fakeJobJson(id: 'job-new', title: 'Fix leaking pipe', status: 'draft'));
    stubPublish(jobApiService, () async => fakeJobJson(id: 'job-new', title: 'Fix leaking pipe'));
    when(
      () => jobApiService.getJob('job-new'),
    ).thenAnswer((_) async => fakeJobJson(id: 'job-new', title: 'Fix leaking pipe'));

    await openCreateJob(
      tester,
      businessApiService: businessApiService,
      jobCategoryApiService: fakeJobCategoryApiService(),
      jobApiService: jobApiService,
    );
    await fillStepOne(tester);
    // Step 2 - location is prefilled from the device location.
    expect(find.text('Where is the work?'), findsOneWidget);
    await tester.tap(find.text('Post job'));
    await tester.pumpAndSettle();

    verify(
      () => jobApiService.createJob(
        categoryId: 'category-1',
        title: 'Fix leaking pipe',
        description: 'Kitchen sink is leaking badly.',
        budget: '1500',
        location: 'Mumbai, Maharashtra',
        duration: 'per day',
      ),
    ).called(1);
    verify(
      () => jobApiService.updateJob(
        'job-new',
        categoryId: any(named: 'categoryId'),
        title: any(named: 'title'),
        description: any(named: 'description'),
        budget: any(named: 'budget'),
        location: any(named: 'location'),
        duration: any(named: 'duration'),
        status: 'open',
        imageUrl: any(named: 'imageUrl'),
      ),
    ).called(1);
    expect(find.text('Job posted - workers can apply now'), findsOneWidget);
    expect(find.text('Manage job'), findsOneWidget);
  });

  testWidgets('9b. If publishing fails the draft is kept and the user is told', (tester) async {
    final businessApiService = MockBusinessApiService();
    when(() => businessApiService.getMyProfile()).thenAnswer((_) async => fakeBusinessJson());
    final jobApiService = jobServiceWithNoJobs();
    stubCreate(jobApiService, () async => fakeJobJson(id: 'job-new', title: 'Fix leaking pipe', status: 'draft'));
    stubPublish(jobApiService, () async => throw const ServerException());
    when(
      () => jobApiService.getJob('job-new'),
    ).thenAnswer((_) async => fakeJobJson(id: 'job-new', title: 'Fix leaking pipe', status: 'draft'));

    await openCreateJob(
      tester,
      businessApiService: businessApiService,
      jobCategoryApiService: fakeJobCategoryApiService(),
      jobApiService: jobApiService,
    );
    await fillStepOne(tester);
    await tester.tap(find.text('Post job'));
    await tester.pumpAndSettle();

    expect(find.text('Job saved as a draft. Publish it from Manage job.'), findsOneWidget);
    expect(find.text('Publish job'), findsOneWidget); // Manage job offers to publish it
  });

  testWidgets('10. Validation errors are shown for empty required fields', (tester) async {
    final businessApiService = MockBusinessApiService();
    when(() => businessApiService.getMyProfile()).thenAnswer((_) async => fakeBusinessJson());

    await openCreateJob(
      tester,
      businessApiService: businessApiService,
      jobCategoryApiService: fakeJobCategoryApiService(),
    );

    await tester.tap(find.text('Review & post'));
    await tester.pump();
    expect(find.text('Please select a category'), findsOneWidget);
    // Dismiss the floating snackbar so it doesn't sit over the button.
    ScaffoldMessenger.of(tester.element(find.text('Post a job'))).removeCurrentSnackBar();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('category-picker')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Plumbing').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('job-title-field')), '');
    await tester.tap(find.text('Review & post'));
    await tester.pumpAndSettle();

    expect(find.text('Title is required'), findsOneWidget);
    expect(find.text('Description is required'), findsOneWidget);
    expect(find.text('Pay is required'), findsOneWidget);

    await fillStepOne(tester);
    await tester.enterText(find.byKey(const Key('job-location-field')), '');
    await tester.tap(find.text('Post job'));
    await tester.pumpAndSettle();
    expect(find.text('Location is required'), findsOneWidget);
  });

  testWidgets('11. Submission is disabled while in flight (no duplicate submissions)', (tester) async {
    final businessApiService = MockBusinessApiService();
    when(() => businessApiService.getMyProfile()).thenAnswer((_) async => fakeBusinessJson());
    final jobApiService = jobServiceWithNoJobs();
    final completer = Completer<Map<String, dynamic>>();
    stubCreate(jobApiService, () => completer.future);
    stubPublish(jobApiService, () async => fakeJobJson(id: 'job-new', title: 'Fix leaking pipe'));
    when(
      () => jobApiService.getJob('job-new'),
    ).thenAnswer((_) async => fakeJobJson(id: 'job-new', title: 'Fix leaking pipe'));

    await openCreateJob(
      tester,
      businessApiService: businessApiService,
      jobCategoryApiService: fakeJobCategoryApiService(),
      jobApiService: jobApiService,
    );
    await fillStepOne(tester);
    await tester.tap(find.text('Post job'));
    await tester.pump();

    final button = tester.widget<ElevatedButton>(find.byType(ElevatedButton).last);
    expect(button.onPressed, isNull);
    expect(find.byType(CircularProgressIndicator), findsWidgets);

    completer.complete(fakeJobJson(id: 'job-new', title: 'Fix leaking pipe', status: 'draft'));
    await tester.pumpAndSettle();

    verify(
      () => jobApiService.createJob(
        categoryId: any(named: 'categoryId'),
        title: any(named: 'title'),
        description: any(named: 'description'),
        budget: any(named: 'budget'),
        location: any(named: 'location'),
        duration: any(named: 'duration'),
      ),
    ).called(1);
  });

  testWidgets('12. Server error on submission is shown, not silently dropped', (tester) async {
    final businessApiService = MockBusinessApiService();
    when(() => businessApiService.getMyProfile()).thenAnswer((_) async => fakeBusinessJson());
    final jobApiService = jobServiceWithNoJobs();
    stubCreate(jobApiService, () async => throw const ServerException());

    await openCreateJob(
      tester,
      businessApiService: businessApiService,
      jobCategoryApiService: fakeJobCategoryApiService(),
      jobApiService: jobApiService,
    );
    await fillStepOne(tester);
    await tester.tap(find.text('Post job'));
    await tester.pumpAndSettle();

    expect(find.text('Something went wrong on our end. Please try again shortly.'), findsOneWidget);
    expect(find.text('Post job'), findsOneWidget); // still on the form, nothing lost
  });
}
