import 'dart:async';

import 'package:ego_mobile/core/errors/app_exception.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../test_support/test_app.dart';

/// Task 18 Step 17, Job creation cases (7-12). Reaches
/// `/business/jobs/create` the real way: sign in -> Business mode -> "My
/// Jobs" -> the "Create job" FAB. Only used by tests whose mocked fetches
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
  await tester.tap(find.text('Business'));
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.text('My jobs'));
  await tester.tap(find.text('My jobs'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Create job'));
  await tester.pumpAndSettle();
}

/// The form (Category dropdown + 5 text fields + submit button) is taller
/// than the default 800x600 test surface, so the submit button can start
/// out below the fold - `ensureVisible` scrolls it into the hit-testable
/// area before every tap, exactly like a real user would scroll to it.
Future<void> tapCreateJobButton(WidgetTester tester) async {
  final finder = find.widgetWithText(ElevatedButton, 'Create job');
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
}

void main() {
  testWidgets('7. Missing business profile blocks the form and guides to profile setup', (tester) async {
    final businessApiService = MockBusinessApiService();
    when(() => businessApiService.getMyProfile()).thenThrow(const NotFoundException());

    await openCreateJob(tester, businessApiService: businessApiService);

    expect(find.text('You need a business profile before you can post a job.'), findsOneWidget);
    expect(find.text('Set up business profile'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, 'Title'), findsNothing);
  });

  testWidgets('8. Categories loading state', (tester) async {
    final businessApiService = MockBusinessApiService();
    when(() => businessApiService.getMyProfile()).thenAnswer((_) async => fakeBusinessJson());
    final jobCategoryApiService = MockJobCategoryApiService();
    final completer = Completer<List<dynamic>>();
    when(
      () => jobCategoryApiService.listJobCategories(limit: any(named: 'limit'), offset: any(named: 'offset')),
    ).thenAnswer((_) => completer.future);

    await tester.pumpWidget(
      buildTestApp(
        firebaseAuth: signedInFirebaseAuth().$1,
        businessApiService: businessApiService,
        jobCategoryApiService: jobCategoryApiService,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Business'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('My jobs'));
    await tester.tap(find.text('My jobs'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create job'));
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

  testWidgets('9. Successful job creation navigates to job management with confirmation', (tester) async {
    final businessApiService = MockBusinessApiService();
    when(() => businessApiService.getMyProfile()).thenAnswer((_) async => fakeBusinessJson());
    final jobApiService = fakeEmptyJobApiService();
    when(() => jobApiService.listMyJobs(limit: any(named: 'limit'), offset: any(named: 'offset'))).thenAnswer((_) async => []);
    when(
      () => jobApiService.createJob(
        categoryId: any(named: 'categoryId'),
        title: any(named: 'title'),
        description: any(named: 'description'),
        budget: any(named: 'budget'),
        location: any(named: 'location'),
        duration: any(named: 'duration'),
      ),
    ).thenAnswer((_) async => fakeJobJson(id: 'job-new', title: 'Fix leaking pipe', status: 'draft'));
    when(() => jobApiService.getJob('job-new')).thenAnswer((_) async => fakeJobJson(id: 'job-new', title: 'Fix leaking pipe', status: 'draft'));

    await openCreateJob(
      tester,
      businessApiService: businessApiService,
      jobCategoryApiService: fakeJobCategoryApiService(),
      jobApiService: jobApiService,
    );
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Plumbing').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Title'), 'Fix leaking pipe');
    await tester.enterText(find.widgetWithText(TextFormField, 'Description'), 'Kitchen sink is leaking badly.');
    await tester.enterText(find.widgetWithText(TextFormField, 'Budget'), '1500');
    await tester.enterText(find.widgetWithText(TextFormField, 'Location'), 'Mumbai, Maharashtra');
    await tapCreateJobButton(tester);
    await tester.pumpAndSettle();

    verify(
      () => jobApiService.createJob(
        categoryId: 'category-1',
        title: 'Fix leaking pipe',
        description: 'Kitchen sink is leaking badly.',
        budget: '1500',
        location: 'Mumbai, Maharashtra',
        duration: null,
      ),
    ).called(1);
    expect(find.text('Job created as a draft'), findsOneWidget);
    expect(find.text('Fix leaking pipe'), findsOneWidget); // now on the Job Management screen
  });

  testWidgets('10. Validation errors are shown for empty required fields', (tester) async {
    final businessApiService = MockBusinessApiService();
    when(() => businessApiService.getMyProfile()).thenAnswer((_) async => fakeBusinessJson());

    await openCreateJob(tester, businessApiService: businessApiService, jobCategoryApiService: fakeJobCategoryApiService());
    await tapCreateJobButton(tester);
    await tester.pumpAndSettle();

    expect(find.text('Title is required'), findsOneWidget);
    expect(find.text('Description is required'), findsOneWidget);
    expect(find.text('Budget is required'), findsOneWidget);
    expect(find.text('Location is required'), findsOneWidget);
  });

  testWidgets('11. Submission is disabled while in flight (no duplicate submissions)', (tester) async {
    final businessApiService = MockBusinessApiService();
    when(() => businessApiService.getMyProfile()).thenAnswer((_) async => fakeBusinessJson());
    final jobApiService = fakeEmptyJobApiService();
    when(() => jobApiService.listMyJobs(limit: any(named: 'limit'), offset: any(named: 'offset'))).thenAnswer((_) async => []);
    final completer = Completer<Map<String, dynamic>>();
    when(
      () => jobApiService.createJob(
        categoryId: any(named: 'categoryId'),
        title: any(named: 'title'),
        description: any(named: 'description'),
        budget: any(named: 'budget'),
        location: any(named: 'location'),
        duration: any(named: 'duration'),
      ),
    ).thenAnswer((_) => completer.future);

    await openCreateJob(
      tester,
      businessApiService: businessApiService,
      jobCategoryApiService: fakeJobCategoryApiService(),
      jobApiService: jobApiService,
    );
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Plumbing').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Title'), 'Fix leaking pipe');
    await tester.enterText(find.widgetWithText(TextFormField, 'Description'), 'Kitchen sink is leaking badly.');
    await tester.enterText(find.widgetWithText(TextFormField, 'Budget'), '1500');
    await tester.enterText(find.widgetWithText(TextFormField, 'Location'), 'Mumbai, Maharashtra');
    await tapCreateJobButton(tester);
    await tester.pump();

    final button = tester.widget<ElevatedButton>(find.byType(ElevatedButton).last);
    expect(button.onPressed, isNull);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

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
    ).called(1); // only ever submitted once, even though the button was tapped while disabled couldn't retrigger it
  });

  testWidgets('12. Server error on submission is shown, not silently dropped', (tester) async {
    final businessApiService = MockBusinessApiService();
    when(() => businessApiService.getMyProfile()).thenAnswer((_) async => fakeBusinessJson());
    final jobApiService = fakeEmptyJobApiService();
    when(() => jobApiService.listMyJobs(limit: any(named: 'limit'), offset: any(named: 'offset'))).thenAnswer((_) async => []);
    when(
      () => jobApiService.createJob(
        categoryId: any(named: 'categoryId'),
        title: any(named: 'title'),
        description: any(named: 'description'),
        budget: any(named: 'budget'),
        location: any(named: 'location'),
        duration: any(named: 'duration'),
      ),
    ).thenThrow(const ServerException());

    await openCreateJob(
      tester,
      businessApiService: businessApiService,
      jobCategoryApiService: fakeJobCategoryApiService(),
      jobApiService: jobApiService,
    );
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Plumbing').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Title'), 'Fix leaking pipe');
    await tester.enterText(find.widgetWithText(TextFormField, 'Description'), 'Kitchen sink is leaking badly.');
    await tester.enterText(find.widgetWithText(TextFormField, 'Budget'), '1500');
    await tester.enterText(find.widgetWithText(TextFormField, 'Location'), 'Mumbai, Maharashtra');
    await tapCreateJobButton(tester);
    await tester.pumpAndSettle();

    expect(find.text('Something went wrong on our end. Please try again shortly.'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, 'Title'), findsOneWidget); // still on the form, nothing lost
  });
}
