import 'dart:async';

import 'package:inaivu_mobile/core/errors/app_exception.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../test_support/test_app.dart';

/// Task 19 Step 16, Application details cases (7-10) and Accept/Reject
/// cases (11-16). Every test reaches `/business/applications/:id` the
/// real way: sign in -> Business mode -> "My jobs" -> the job -> "View
/// applicants" -> tap the applicant.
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

Future<void> openApplicationDetails(
  WidgetTester tester, {
  required MockBusinessApiService businessApiService,
  required MockJobApiService jobApiService,
  required MockApplicationApiService applicationApiService,
  required String jobTitle,
  required String workerName,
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
  await tester.tap(find.text(workerName));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('7. Application loads', (tester) async {
    final businessApiService = MockBusinessApiService();
    when(() => businessApiService.getMyProfile()).thenAnswer((_) async => fakeBusinessJson());
    final job = fakeJobJson(id: 'job-1', title: 'Fix leaking pipe');
    final jobApiService = jobApiServiceListing(job);
    final applicationApiService = MockApplicationApiService();
    final applicant = fakeApplicantJson(matchId: 'match-1', jobId: 'job-1');
    when(
      () => applicationApiService.listApplicationsForJob(
        'job-1',
        limit: any(named: 'limit'),
        offset: any(named: 'offset'),
      ),
    ).thenAnswer((_) async => [applicant]);
    when(() => applicationApiService.getApplication('match-1')).thenAnswer((_) async => applicant);

    await openApplicationDetails(
      tester,
      businessApiService: businessApiService,
      jobApiService: jobApiService,
      applicationApiService: applicationApiService,
      jobTitle: 'Fix leaking pipe',
      workerName: 'Jane Doe',
    );

    expect(find.text('Jane Doe'), findsOneWidget);
    expect(find.text('Pending'), findsOneWidget);
  });

  testWidgets('8. Worker information displays', (tester) async {
    final businessApiService = MockBusinessApiService();
    when(() => businessApiService.getMyProfile()).thenAnswer((_) async => fakeBusinessJson());
    final job = fakeJobJson(id: 'job-1', title: 'Fix leaking pipe');
    final jobApiService = jobApiServiceListing(job);
    final applicationApiService = MockApplicationApiService();
    final worker = fakeWorkerSummaryJson(
      name: 'Raj Kumar',
      skills: ['plumbing', 'electrical'],
      rating: '4.80',
      availability: 'weekdays',
    );
    final applicant = fakeApplicantJson(matchId: 'match-1', jobId: 'job-1', worker: worker);
    when(
      () => applicationApiService.listApplicationsForJob(
        'job-1',
        limit: any(named: 'limit'),
        offset: any(named: 'offset'),
      ),
    ).thenAnswer((_) async => [applicant]);
    when(() => applicationApiService.getApplication('match-1')).thenAnswer((_) async => applicant);

    await openApplicationDetails(
      tester,
      businessApiService: businessApiService,
      jobApiService: jobApiService,
      applicationApiService: applicationApiService,
      jobTitle: 'Fix leaking pipe',
      workerName: 'Raj Kumar',
    );

    expect(find.text('plumbing'), findsOneWidget); // skill pills
    expect(find.text('electrical'), findsOneWidget);
    expect(find.text('Weekdays'), findsOneWidget); // availability
    expect(find.text('4.8★'), findsOneWidget); // rating
  });

  testWidgets('9. Authorization error handled', (tester) async {
    final businessApiService = MockBusinessApiService();
    when(() => businessApiService.getMyProfile()).thenAnswer((_) async => fakeBusinessJson());
    final job = fakeJobJson(id: 'job-1', title: 'Fix leaking pipe');
    final jobApiService = jobApiServiceListing(job);
    final applicationApiService = MockApplicationApiService();
    final applicant = fakeApplicantJson(matchId: 'match-1', jobId: 'job-1');
    when(
      () => applicationApiService.listApplicationsForJob(
        'job-1',
        limit: any(named: 'limit'),
        offset: any(named: 'offset'),
      ),
    ).thenAnswer((_) async => [applicant]);
    when(() => applicationApiService.getApplication('match-1')).thenThrow(const ForbiddenException());

    await openApplicationDetails(
      tester,
      businessApiService: businessApiService,
      jobApiService: jobApiService,
      applicationApiService: applicationApiService,
      jobTitle: 'Fix leaking pipe',
      workerName: 'Jane Doe',
    );

    expect(find.text('You do not have permission to do that.'), findsOneWidget);
  });

  testWidgets('10. Application not found', (tester) async {
    final businessApiService = MockBusinessApiService();
    when(() => businessApiService.getMyProfile()).thenAnswer((_) async => fakeBusinessJson());
    final job = fakeJobJson(id: 'job-1', title: 'Fix leaking pipe');
    final jobApiService = jobApiServiceListing(job);
    final applicationApiService = MockApplicationApiService();
    final applicant = fakeApplicantJson(matchId: 'match-1', jobId: 'job-1');
    when(
      () => applicationApiService.listApplicationsForJob(
        'job-1',
        limit: any(named: 'limit'),
        offset: any(named: 'offset'),
      ),
    ).thenAnswer((_) async => [applicant]);
    when(() => applicationApiService.getApplication('match-1')).thenThrow(const NotFoundException());

    await openApplicationDetails(
      tester,
      businessApiService: businessApiService,
      jobApiService: jobApiService,
      applicationApiService: applicationApiService,
      jobTitle: 'Fix leaking pipe',
      workerName: 'Jane Doe',
    );

    expect(find.text('This application could not be found.'), findsOneWidget);
  });

  testWidgets('11. Confirmation appears before Accept', (tester) async {
    final businessApiService = MockBusinessApiService();
    when(() => businessApiService.getMyProfile()).thenAnswer((_) async => fakeBusinessJson());
    final job = fakeJobJson(id: 'job-1', title: 'Fix leaking pipe');
    final jobApiService = jobApiServiceListing(job);
    final applicationApiService = MockApplicationApiService();
    final applicant = fakeApplicantJson(matchId: 'match-1', jobId: 'job-1');
    when(
      () => applicationApiService.listApplicationsForJob(
        'job-1',
        limit: any(named: 'limit'),
        offset: any(named: 'offset'),
      ),
    ).thenAnswer((_) async => [applicant]);
    when(() => applicationApiService.getApplication('match-1')).thenAnswer((_) async => applicant);

    await openApplicationDetails(
      tester,
      businessApiService: businessApiService,
      jobApiService: jobApiService,
      applicationApiService: applicationApiService,
      jobTitle: 'Fix leaking pipe',
      workerName: 'Jane Doe',
    );
    await tester.tap(find.widgetWithText(ElevatedButton, 'Hire Jane'));
    await tester.pumpAndSettle();

    expect(find.text('Hire Jane?'), findsOneWidget);
    verifyNever(() => applicationApiService.reviewApplication(any(), status: any(named: 'status')));
  });

  testWidgets('12. Accept request succeeds', (tester) async {
    final businessApiService = MockBusinessApiService();
    when(() => businessApiService.getMyProfile()).thenAnswer((_) async => fakeBusinessJson());
    final job = fakeJobJson(id: 'job-1', title: 'Fix leaking pipe');
    final jobApiService = jobApiServiceListing(job);
    final applicationApiService = MockApplicationApiService();
    final applicant = fakeApplicantJson(matchId: 'match-1', jobId: 'job-1');
    when(
      () => applicationApiService.listApplicationsForJob(
        'job-1',
        limit: any(named: 'limit'),
        offset: any(named: 'offset'),
      ),
    ).thenAnswer((_) async => [applicant]);
    when(() => applicationApiService.getApplication('match-1')).thenAnswer((_) async => applicant);
    when(
      () => applicationApiService.reviewApplication('match-1', status: 'accepted'),
    ).thenAnswer((_) async => fakeApplicantJson(matchId: 'match-1', jobId: 'job-1', status: 'accepted'));

    await openApplicationDetails(
      tester,
      businessApiService: businessApiService,
      jobApiService: jobApiService,
      applicationApiService: applicationApiService,
      jobTitle: 'Fix leaking pipe',
      workerName: 'Jane Doe',
    );
    await tester.tap(find.widgetWithText(ElevatedButton, 'Hire Jane'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Hire'));
    await tester.pumpAndSettle();

    verify(() => applicationApiService.reviewApplication('match-1', status: 'accepted')).called(1);
    expect(find.text('Jane hired'), findsOneWidget);
  });

  testWidgets('13. Reject request succeeds', (tester) async {
    final businessApiService = MockBusinessApiService();
    when(() => businessApiService.getMyProfile()).thenAnswer((_) async => fakeBusinessJson());
    final job = fakeJobJson(id: 'job-1', title: 'Fix leaking pipe');
    final jobApiService = jobApiServiceListing(job);
    final applicationApiService = MockApplicationApiService();
    final applicant = fakeApplicantJson(matchId: 'match-1', jobId: 'job-1');
    when(
      () => applicationApiService.listApplicationsForJob(
        'job-1',
        limit: any(named: 'limit'),
        offset: any(named: 'offset'),
      ),
    ).thenAnswer((_) async => [applicant]);
    when(() => applicationApiService.getApplication('match-1')).thenAnswer((_) async => applicant);
    when(
      () => applicationApiService.reviewApplication('match-1', status: 'rejected'),
    ).thenAnswer((_) async => fakeApplicantJson(matchId: 'match-1', jobId: 'job-1', status: 'rejected'));

    await openApplicationDetails(
      tester,
      businessApiService: businessApiService,
      jobApiService: jobApiService,
      applicationApiService: applicationApiService,
      jobTitle: 'Fix leaking pipe',
      workerName: 'Jane Doe',
    );
    await tester.tap(find.byTooltip('Reject'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Reject'));
    await tester.pumpAndSettle();

    verify(() => applicationApiService.reviewApplication('match-1', status: 'rejected')).called(1);
    expect(find.text('Application rejected'), findsOneWidget);
  });

  testWidgets('14. Loading state prevents duplicate requests', (tester) async {
    final businessApiService = MockBusinessApiService();
    when(() => businessApiService.getMyProfile()).thenAnswer((_) async => fakeBusinessJson());
    final job = fakeJobJson(id: 'job-1', title: 'Fix leaking pipe');
    final jobApiService = jobApiServiceListing(job);
    final applicationApiService = MockApplicationApiService();
    final applicant = fakeApplicantJson(matchId: 'match-1', jobId: 'job-1');
    when(
      () => applicationApiService.listApplicationsForJob(
        'job-1',
        limit: any(named: 'limit'),
        offset: any(named: 'offset'),
      ),
    ).thenAnswer((_) async => [applicant]);
    when(() => applicationApiService.getApplication('match-1')).thenAnswer((_) async => applicant);
    final completer = Completer<Map<String, dynamic>>();
    when(
      () => applicationApiService.reviewApplication('match-1', status: 'accepted'),
    ).thenAnswer((_) => completer.future);

    await openApplicationDetails(
      tester,
      businessApiService: businessApiService,
      jobApiService: jobApiService,
      applicationApiService: applicationApiService,
      jobTitle: 'Fix leaking pipe',
      workerName: 'Jane Doe',
    );
    await tester.tap(find.widgetWithText(ElevatedButton, 'Hire Jane'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Hire'));
    await tester.pump();

    // Accept shows a spinner and is disabled; Reject is disabled too -
    // neither can be tapped again while the request is in flight (Step 9).
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    final rejectButton = tester.widget<InkWell>(
      find.descendant(of: find.byTooltip('Reject'), matching: find.byType(InkWell)),
    );
    expect(rejectButton.onTap, isNull);

    completer.complete(fakeApplicantJson(matchId: 'match-1', jobId: 'job-1', status: 'accepted'));
    await tester.pumpAndSettle();

    verify(() => applicationApiService.reviewApplication('match-1', status: 'accepted')).called(1);
  });

  testWidgets('15. Failure preserves previous state', (tester) async {
    final businessApiService = MockBusinessApiService();
    when(() => businessApiService.getMyProfile()).thenAnswer((_) async => fakeBusinessJson());
    final job = fakeJobJson(id: 'job-1', title: 'Fix leaking pipe');
    final jobApiService = jobApiServiceListing(job);
    final applicationApiService = MockApplicationApiService();
    final applicant = fakeApplicantJson(matchId: 'match-1', jobId: 'job-1');
    when(
      () => applicationApiService.listApplicationsForJob(
        'job-1',
        limit: any(named: 'limit'),
        offset: any(named: 'offset'),
      ),
    ).thenAnswer((_) async => [applicant]);
    when(() => applicationApiService.getApplication('match-1')).thenAnswer((_) async => applicant);
    when(
      () => applicationApiService.reviewApplication('match-1', status: 'accepted'),
    ).thenThrow(const ConflictException('Cannot transition application from \'pending\' to \'accepted\'.'));

    await openApplicationDetails(
      tester,
      businessApiService: businessApiService,
      jobApiService: jobApiService,
      applicationApiService: applicationApiService,
      jobTitle: 'Fix leaking pipe',
      workerName: 'Jane Doe',
    );
    await tester.tap(find.widgetWithText(ElevatedButton, 'Hire Jane'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Hire'));
    await tester.pumpAndSettle();

    expect(find.text('Cannot transition application from \'pending\' to \'accepted\'.'), findsOneWidget);
    // Still pending - the failed request never locally faked a new status.
    expect(find.text('Pending'), findsOneWidget);
    expect(find.widgetWithText(ElevatedButton, 'Hire Jane'), findsOneWidget); // usable again, not stuck
  });

  testWidgets('16. Updated status appears after success', (tester) async {
    final businessApiService = MockBusinessApiService();
    when(() => businessApiService.getMyProfile()).thenAnswer((_) async => fakeBusinessJson());
    final job = fakeJobJson(id: 'job-1', title: 'Fix leaking pipe');
    final jobApiService = jobApiServiceListing(job);
    final applicationApiService = MockApplicationApiService();
    final applicant = fakeApplicantJson(matchId: 'match-1', jobId: 'job-1');
    when(
      () => applicationApiService.listApplicationsForJob(
        'job-1',
        limit: any(named: 'limit'),
        offset: any(named: 'offset'),
      ),
    ).thenAnswer((_) async => [applicant]);
    var reviewed = false;
    when(() => applicationApiService.getApplication('match-1')).thenAnswer((_) async {
      return fakeApplicantJson(matchId: 'match-1', jobId: 'job-1', status: reviewed ? 'accepted' : 'pending');
    });
    when(() => applicationApiService.reviewApplication('match-1', status: 'accepted')).thenAnswer((_) async {
      reviewed = true;
      return fakeApplicantJson(matchId: 'match-1', jobId: 'job-1', status: 'accepted');
    });

    await openApplicationDetails(
      tester,
      businessApiService: businessApiService,
      jobApiService: jobApiService,
      applicationApiService: applicationApiService,
      jobTitle: 'Fix leaking pipe',
      workerName: 'Jane Doe',
    );
    expect(find.text('Pending'), findsOneWidget);

    await tester.tap(find.widgetWithText(ElevatedButton, 'Hire Jane'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Hire'));
    await tester.pumpAndSettle();

    expect(find.text('Hired'), findsOneWidget);
    expect(find.text('Pending'), findsNothing);
    // Terminal now - Accept/Reject buttons are gone.
    expect(find.widgetWithText(ElevatedButton, 'Hire Jane'), findsNothing);
  });
}
