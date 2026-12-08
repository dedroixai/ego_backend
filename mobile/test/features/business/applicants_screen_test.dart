import 'dart:async';

import 'package:inaivu_mobile/core/errors/app_exception.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../test_support/test_app.dart';

/// Task 19 Step 16, Applicant list cases (1-6). Every test reaches
/// `/business/jobs/:jobId/applications` the real way: sign in -> Business
/// mode -> the Applicants tab (My jobs) -> tap the job -> "View applicants".
Future<void> openApplicants(
  WidgetTester tester, {
  required MockBusinessApiService businessApiService,
  required MockJobApiService jobApiService,
  required MockApplicationApiService applicationApiService,
  required String jobTitle,
}) async {
  await tester.pumpWidget(
    buildTestApp(
      firebaseAuth: signedInFirebaseAuth().$1,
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
  await tester.tap(find.text(jobTitle));
  await tester.pumpAndSettle();
  await tester.tap(find.text('View applicants'));
  await tester.pumpAndSettle();
}

MockJobApiService jobApiServiceListing(Map<String, dynamic> job) {
  final service = fakeEmptyJobApiService();
  when(
    () => service.listMyJobs(
      limit: any(named: 'limit'),
      offset: any(named: 'offset'),
    ),
  ).thenAnswer((_) async => [job]);
  when(() => service.getJob(job['job_id'] as String)).thenAnswer((_) async => job);
  return service;
}

void main() {
  testWidgets('1. Applications load', (tester) async {
    final businessApiService = MockBusinessApiService();
    when(() => businessApiService.getMyProfile()).thenAnswer((_) async => fakeBusinessJson());
    final job = fakeJobJson(id: 'job-1', title: 'Fix leaking pipe');
    final jobApiService = jobApiServiceListing(job);
    final applicationApiService = MockApplicationApiService();
    when(
      () => applicationApiService.listApplicationsForJob(
        'job-1',
        limit: any(named: 'limit'),
        offset: any(named: 'offset'),
      ),
    ).thenAnswer((_) async => [fakeApplicantJson(matchId: 'match-1', jobId: 'job-1')]);

    await openApplicants(
      tester,
      businessApiService: businessApiService,
      jobApiService: jobApiService,
      applicationApiService: applicationApiService,
      jobTitle: 'Fix leaking pipe',
    );

    expect(find.text('Jane Doe'), findsOneWidget);
    // A pending applicant gets Hire / Reject right on the card.
    expect(find.text('Hire'), findsOneWidget);
    expect(find.byTooltip('Reject'), findsOneWidget);
  });

  testWidgets('2. Applicants loading state', (tester) async {
    final businessApiService = MockBusinessApiService();
    when(() => businessApiService.getMyProfile()).thenAnswer((_) async => fakeBusinessJson());
    final job = fakeJobJson(id: 'job-1', title: 'Fix leaking pipe');
    final jobApiService = jobApiServiceListing(job);
    final applicationApiService = MockApplicationApiService();
    final completer = Completer<List<dynamic>>();
    when(
      () => applicationApiService.listApplicationsForJob(
        'job-1',
        limit: any(named: 'limit'),
        offset: any(named: 'offset'),
      ),
    ).thenAnswer((_) => completer.future);

    await tester.pumpWidget(
      buildTestApp(
        firebaseAuth: signedInFirebaseAuth().$1,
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
    await tester.tap(find.text('Fix leaking pipe'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('View applicants'));
    await tester.pump(); // route transition
    await tester.pump(); // fetch still unresolved

    expect(find.text('Loading applicants...'), findsOneWidget);

    completer.complete([]);
    await tester.pumpAndSettle();
  });

  testWidgets('3. Empty state', (tester) async {
    final businessApiService = MockBusinessApiService();
    when(() => businessApiService.getMyProfile()).thenAnswer((_) async => fakeBusinessJson());
    final job = fakeJobJson(id: 'job-1', title: 'Fix leaking pipe');
    final jobApiService = jobApiServiceListing(job);
    final applicationApiService = MockApplicationApiService();
    when(
      () => applicationApiService.listApplicationsForJob(
        'job-1',
        limit: any(named: 'limit'),
        offset: any(named: 'offset'),
      ),
    ).thenAnswer((_) async => []);

    await openApplicants(
      tester,
      businessApiService: businessApiService,
      jobApiService: jobApiService,
      applicationApiService: applicationApiService,
      jobTitle: 'Fix leaking pipe',
    );

    expect(find.text('No applications yet.'), findsOneWidget);
  });

  testWidgets('4. Error state shows retry, never a raw exception', (tester) async {
    final businessApiService = MockBusinessApiService();
    when(() => businessApiService.getMyProfile()).thenAnswer((_) async => fakeBusinessJson());
    final job = fakeJobJson(id: 'job-1', title: 'Fix leaking pipe');
    final jobApiService = jobApiServiceListing(job);
    final applicationApiService = MockApplicationApiService();
    when(
      () => applicationApiService.listApplicationsForJob(
        'job-1',
        limit: any(named: 'limit'),
        offset: any(named: 'offset'),
      ),
    ).thenThrow(const NetworkException());

    await openApplicants(
      tester,
      businessApiService: businessApiService,
      jobApiService: jobApiService,
      applicationApiService: applicationApiService,
      jobTitle: 'Fix leaking pipe',
    );

    expect(find.text('No internet connection. Check your network and try again.'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });

  testWidgets('5. Unauthorized business (a different business owns the job) shows a clean message', (tester) async {
    final businessApiService = MockBusinessApiService();
    when(() => businessApiService.getMyProfile()).thenAnswer((_) async => fakeBusinessJson());
    final job = fakeJobJson(id: 'job-1', title: 'Fix leaking pipe');
    final jobApiService = jobApiServiceListing(job);
    final applicationApiService = MockApplicationApiService();
    when(
      () => applicationApiService.listApplicationsForJob(
        'job-1',
        limit: any(named: 'limit'),
        offset: any(named: 'offset'),
      ),
    ).thenThrow(const ForbiddenException());

    await openApplicants(
      tester,
      businessApiService: businessApiService,
      jobApiService: jobApiService,
      applicationApiService: applicationApiService,
      jobTitle: 'Fix leaking pipe',
    );

    expect(find.text('You do not have permission to do that.'), findsOneWidget);
  });

  testWidgets('6. Applicant cards display worker info, never internal IDs', (tester) async {
    final businessApiService = MockBusinessApiService();
    when(() => businessApiService.getMyProfile()).thenAnswer((_) async => fakeBusinessJson());
    final job = fakeJobJson(id: 'job-1', title: 'Fix leaking pipe');
    final jobApiService = jobApiServiceListing(job);
    final applicationApiService = MockApplicationApiService();
    when(
      () => applicationApiService.listApplicationsForJob(
        'job-1',
        limit: any(named: 'limit'),
        offset: any(named: 'offset'),
      ),
    ).thenAnswer(
      (_) async => [
        fakeApplicantJson(
          matchId: 'match-1',
          jobId: 'job-1',
          status: 'accepted',
          worker: fakeWorkerSummaryJson(name: 'Raj Kumar', skills: ['plumbing', 'electrical'], rating: '4.80'),
        ),
      ],
    );

    await openApplicants(
      tester,
      businessApiService: businessApiService,
      jobApiService: jobApiService,
      applicationApiService: applicationApiService,
      jobTitle: 'Fix leaking pipe',
    );

    expect(find.text('Raj Kumar'), findsOneWidget);
    expect(find.text('★ 4.8 · plumbing · weekdays'), findsOneWidget);
    expect(find.text('Hired'), findsNWidgets(2)); // the filter chip + this card's status pill
    expect(find.text('Hire'), findsNothing);
    expect(find.textContaining('match-1'), findsNothing);
    expect(find.textContaining('worker-1'), findsNothing);
  });
}
