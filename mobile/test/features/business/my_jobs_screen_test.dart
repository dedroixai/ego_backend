import 'dart:async';

import 'package:inaivu_mobile/core/errors/app_exception.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../test_support/test_app.dart';

/// Task 18 Step 17, My Jobs cases (13-16). Reaches `/business/jobs` the
/// real way: sign in -> Business mode -> "My jobs".
Future<void> openMyJobs(
  WidgetTester tester, {
  required MockBusinessApiService businessApiService,
  required MockJobApiService jobApiService,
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
}

void main() {
  testWidgets('13. My Jobs loading state', (tester) async {
    final businessApiService = MockBusinessApiService();
    when(() => businessApiService.getMyProfile()).thenAnswer((_) async => fakeBusinessJson());
    final jobApiService = fakeEmptyJobApiService();
    final completer = Completer<List<dynamic>>();
    when(
      () => jobApiService.listMyJobs(
        limit: any(named: 'limit'),
        offset: any(named: 'offset'),
      ),
    ).thenAnswer((_) => completer.future);

    await tester.pumpWidget(
      buildTestApp(
        firebaseAuth: signedInFirebaseAuth().$1,
        businessApiService: businessApiService,
        jobApiService: jobApiService,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hire workers'));
    // Bounded pumps, not pumpAndSettle - the Business home's own "Your
    // jobs" skeleton is animating while this same fetch is pending.
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.tap(find.byTooltip('Applicants'));
    await tester.pump(); // route transition
    await tester.pump(); // fetch still unresolved

    expect(find.text('Loading your jobs...'), findsOneWidget);

    completer.complete([]);
    await tester.pumpAndSettle();
  });

  testWidgets('14. Empty state guides toward Create job', (tester) async {
    final businessApiService = MockBusinessApiService();
    when(() => businessApiService.getMyProfile()).thenAnswer((_) async => fakeBusinessJson());
    final jobApiService = fakeEmptyJobApiService();
    when(
      () => jobApiService.listMyJobs(
        limit: any(named: 'limit'),
        offset: any(named: 'offset'),
      ),
    ).thenAnswer((_) async => []);

    await openMyJobs(tester, businessApiService: businessApiService, jobApiService: jobApiService);

    expect(find.textContaining("haven't posted any jobs"), findsOneWidget);
    expect(find.byTooltip('Create job'), findsOneWidget); // the + button
  });

  testWidgets("15. Shows only the business's own jobs, including non-open statuses", (tester) async {
    final businessApiService = MockBusinessApiService();
    when(() => businessApiService.getMyProfile()).thenAnswer((_) async => fakeBusinessJson());
    final jobApiService = fakeEmptyJobApiService();
    when(
      () => jobApiService.listMyJobs(
        limit: any(named: 'limit'),
        offset: any(named: 'offset'),
      ),
    ).thenAnswer(
      (_) async => [
        fakeJobJson(id: 'job-draft', title: 'A draft job', status: 'draft'),
        fakeJobJson(id: 'job-closed', title: 'A closed job', status: 'closed'),
      ],
    );

    await openMyJobs(tester, businessApiService: businessApiService, jobApiService: jobApiService);

    // Proves this reads `GET /jobs/me` (any status), NOT the public
    // open-only `GET /jobs` listing (Step 8's explicit requirement).
    expect(find.text('A draft job'), findsOneWidget);
    expect(find.text('A closed job'), findsOneWidget);
    expect(find.text('Draft'), findsOneWidget);
    expect(find.text('Closed'), findsOneWidget);
  });

  testWidgets('15b. Shows Active jobs / New applicants stats, computed from real jobs and applications', (tester) async {
    final businessApiService = MockBusinessApiService();
    when(() => businessApiService.getMyProfile()).thenAnswer((_) async => fakeBusinessJson());
    final jobApiService = fakeEmptyJobApiService();
    when(() => jobApiService.listMyJobs(limit: any(named: 'limit'), offset: any(named: 'offset'))).thenAnswer(
      (_) async => [
        fakeJobJson(id: 'job-open', title: 'Site Electrician', status: 'open'),
        fakeJobJson(id: 'job-closed', title: 'Old job', status: 'closed'),
      ],
    );
    final applicationApiService = MockApplicationApiService();
    when(
      () => applicationApiService.listApplicationsForJob('job-open', limit: any(named: 'limit'), offset: any(named: 'offset')),
    ).thenAnswer(
      (_) async => [
        fakeApplicantJson(matchId: 'm1', jobId: 'job-open', status: 'pending'),
        fakeApplicantJson(matchId: 'm2', jobId: 'job-open', status: 'pending'),
      ],
    );
    when(
      () =>
          applicationApiService.listApplicationsForJob('job-closed', limit: any(named: 'limit'), offset: any(named: 'offset')),
    ).thenAnswer((_) async => []);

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

    expect(find.text('Active jobs'), findsOneWidget);
    expect(find.text('1'), findsOneWidget); // one open job - the closed one doesn't count
    expect(find.text('New applicants'), findsOneWidget);
    expect(find.text('2'), findsOneWidget); // both pending applicants on the open job
  });

  testWidgets('16. Error state shows retry, never a raw exception', (tester) async {
    final businessApiService = MockBusinessApiService();
    when(() => businessApiService.getMyProfile()).thenAnswer((_) async => fakeBusinessJson());
    final jobApiService = fakeEmptyJobApiService();
    when(
      () => jobApiService.listMyJobs(
        limit: any(named: 'limit'),
        offset: any(named: 'offset'),
      ),
    ).thenThrow(const NetworkException());

    await openMyJobs(tester, businessApiService: businessApiService, jobApiService: jobApiService);

    expect(find.text('No internet connection. Check your network and try again.'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });
}
