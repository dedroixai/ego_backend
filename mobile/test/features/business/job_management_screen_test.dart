import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../test_support/test_app.dart';

/// Task 18 Step 17, Job Management cases (17-22). Reaches
/// `/business/jobs/:jobId` the real way: sign in -> Business mode -> "My
/// jobs" -> tap the job's `BusinessJobCard`.
Future<void> openJobManagement(
  WidgetTester tester, {
  required MockBusinessApiService businessApiService,
  required MockJobApiService jobApiService,
  required String jobTitle,
}) async {
  await tester.pumpWidget(
    buildTestApp(
      firebaseAuth: signedInFirebaseAuth().$1,
      businessApiService: businessApiService,
      jobApiService: jobApiService,
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Hire workers'));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('Applicants'));
  await tester.pumpAndSettle();
  await tester.tap(find.text(jobTitle));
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
  testWidgets('17. Job Management loading state', (tester) async {
    final businessApiService = MockBusinessApiService();
    when(() => businessApiService.getMyProfile()).thenAnswer((_) async => fakeBusinessJson());
    final job = fakeJobJson(id: 'job-1', title: 'Fix leaking pipe', status: 'draft');
    final jobApiService = fakeEmptyJobApiService();
    when(
      () => jobApiService.listMyJobs(
        limit: any(named: 'limit'),
        offset: any(named: 'offset'),
      ),
    ).thenAnswer((_) async => [job]);
    final completer = Completer<Map<String, dynamic>>();
    when(() => jobApiService.getJob('job-1')).thenAnswer((_) => completer.future);

    await tester.pumpWidget(
      buildTestApp(
        firebaseAuth: signedInFirebaseAuth().$1,
        businessApiService: businessApiService,
        jobApiService: jobApiService,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hire workers'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Applicants'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fix leaking pipe'));
    await tester.pump(); // route transition
    await tester.pump(); // fetch still unresolved

    expect(find.text('Loading job...'), findsOneWidget);

    completer.complete(job);
    await tester.pumpAndSettle();
  });

  testWidgets('18. A draft job offers Publish (Open) and Close job', (tester) async {
    final businessApiService = MockBusinessApiService();
    when(() => businessApiService.getMyProfile()).thenAnswer((_) async => fakeBusinessJson());
    final job = fakeJobJson(id: 'job-1', title: 'Fix leaking pipe', status: 'draft');
    final jobApiService = jobApiServiceListing(job);

    await openJobManagement(
      tester,
      businessApiService: businessApiService,
      jobApiService: jobApiService,
      jobTitle: 'Fix leaking pipe',
    );

    expect(find.text('Publish job'), findsOneWidget);
    expect(find.text('Close job'), findsOneWidget);
  });

  testWidgets('19. An open job offers only Close job (never back to draft)', (tester) async {
    final businessApiService = MockBusinessApiService();
    when(() => businessApiService.getMyProfile()).thenAnswer((_) async => fakeBusinessJson());
    final job = fakeJobJson(id: 'job-1', title: 'Fix leaking pipe', status: 'open');
    final jobApiService = jobApiServiceListing(job);

    await openJobManagement(
      tester,
      businessApiService: businessApiService,
      jobApiService: jobApiService,
      jobTitle: 'Fix leaking pipe',
    );

    expect(find.text('Close job'), findsOneWidget);
    expect(find.text('Publish job'), findsNothing);
  });

  testWidgets('20. A closed job offers no lifecycle transitions (terminal)', (tester) async {
    final businessApiService = MockBusinessApiService();
    when(() => businessApiService.getMyProfile()).thenAnswer((_) async => fakeBusinessJson());
    final job = fakeJobJson(id: 'job-1', title: 'Fix leaking pipe', status: 'closed');
    final jobApiService = jobApiServiceListing(job);

    await openJobManagement(
      tester,
      businessApiService: businessApiService,
      jobApiService: jobApiService,
      jobTitle: 'Fix leaking pipe',
    );

    expect(find.text('Close job'), findsNothing);
    expect(find.text('Publish job'), findsNothing);
    expect(find.text('Change status'), findsNothing);
  });

  testWidgets('21. A job owned by a different business shows a clean permission message', (tester) async {
    final businessApiService = MockBusinessApiService();
    // Signed-in business's own userId ('business-2') differs from the
    // job's `hiring_party_id` (fakeJobJson's default is 'business-1') -
    // this is a defense-in-depth client check (Step 12), not something a
    // real backend-scoped "My Jobs" list would ever actually produce.
    when(() => businessApiService.getMyProfile()).thenAnswer((_) async => fakeBusinessJson(userId: 'business-2'));
    final job = fakeJobJson(id: 'job-1', title: 'Fix leaking pipe', status: 'draft');
    final jobApiService = jobApiServiceListing(job);

    await openJobManagement(
      tester,
      businessApiService: businessApiService,
      jobApiService: jobApiService,
      jobTitle: 'Fix leaking pipe',
    );

    expect(find.text("You don't have permission to manage this job."), findsOneWidget);
    expect(find.text('Publish job'), findsNothing);
    expect(find.text('Edit job'), findsNothing);
  });

  testWidgets('22. Edit job navigates to a pre-populated Edit Job form', (tester) async {
    final businessApiService = MockBusinessApiService();
    when(() => businessApiService.getMyProfile()).thenAnswer((_) async => fakeBusinessJson());
    final job = fakeJobJson(id: 'job-1', title: 'Fix leaking pipe', status: 'draft');
    job['description'] = 'Kitchen sink is leaking badly.';
    final jobApiService = jobApiServiceListing(job);

    await openJobManagement(
      tester,
      businessApiService: businessApiService,
      jobApiService: jobApiService,
      jobTitle: 'Fix leaking pipe',
    );
    await tester.tap(find.text('Edit job'));
    await tester.pumpAndSettle();

    // A real `push` (Step 15's drill-down pattern), not a `replace` - the
    // prior screen's own "Edit job" button is still mounted underneath,
    // so assert on the new screen's AppBar specifically, not `find.text`.
    expect(find.widgetWithText(AppBar, 'Edit job'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, 'Title'), findsOneWidget);
    final titleField = tester.widget<TextFormField>(find.widgetWithText(TextFormField, 'Title'));
    expect(titleField.controller?.text, 'Fix leaking pipe'); // pre-populated
  });
}
