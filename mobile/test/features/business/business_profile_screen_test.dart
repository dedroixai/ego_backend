import 'dart:async';

import 'package:inaivu_mobile/core/errors/app_exception.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../test_support/test_app.dart';

/// Task 18 Step 17, Business Profile cases (1-6). Every test reaches
/// `/business/profile` the real way a signed-in user would: pump the app
/// -> switch to Business mode -> tap "My business profile" -
/// `businessApiService`'s mocked response then drives which of the four
/// real states (Step 3) renders.
Future<void> openBusinessProfile(WidgetTester tester, {required MockBusinessApiService businessApiService}) async {
  await tester.pumpWidget(
    buildTestApp(firebaseAuth: signedInFirebaseAuth().$1, businessApiService: businessApiService),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Hire workers'));
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.byTooltip('Profile'));
  await tester.tap(find.byTooltip('Profile'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('1. Business Profile loading state', (tester) async {
    final businessApiService = MockBusinessApiService();
    final completer = Completer<Map<String, dynamic>>();
    when(() => businessApiService.getMyProfile()).thenAnswer((_) => completer.future);

    final auth = signedInFirebaseAuth().$1;
    await tester.pumpWidget(buildTestApp(firebaseAuth: auth, businessApiService: businessApiService));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hire workers'));
    // Not `pumpAndSettle()` here - `businessProfileStatusProvider` is
    // still pending (the completer is deliberately unresolved), and the
    // dashboard's own Business-mode loading indicator
    // (`BusinessCapabilitiesSection`'s `LinearProgressIndicator`) is
    // indeterminate - it animates forever, so `pumpAndSettle` would never
    // find a settled frame and time out.
    await tester.pump();
    await tester.pump();
    await tester.ensureVisible(find.byTooltip('Profile'));
    await tester.tap(find.byTooltip('Profile'));
    await tester.pump(); // route transition
    await tester.pump(); // fetch still unresolved

    expect(find.text('Loading your business profile...'), findsOneWidget);

    completer.complete(fakeBusinessJson());
    await tester.pumpAndSettle();
  });

  testWidgets('2. No profile shows the create form', (tester) async {
    final businessApiService = MockBusinessApiService();
    when(() => businessApiService.getMyProfile()).thenThrow(const NotFoundException());

    await openBusinessProfile(tester, businessApiService: businessApiService);

    expect(find.text('Set up your business'), findsOneWidget);
    expect(find.text('Continue'), findsOneWidget);
  });

  testWidgets('3. Creating a profile succeeds and shows the profile view', (tester) async {
    final businessApiService = MockBusinessApiService();
    // `_BusinessProfileForm.submit` refreshes `businessProfileStatusProvider`
    // right after `createMyProfile` succeeds (see
    // `BusinessProfileFormController.create`'s doc comment) - that refresh
    // calls `getMyProfile()` again, so the mock has to reflect the
    // just-created profile on that SECOND call, not keep returning `404`.
    var created = false;
    when(() => businessApiService.getMyProfile()).thenAnswer((_) async {
      if (!created) throw const NotFoundException();
      return fakeBusinessJson(businessName: 'Acme Repairs');
    });
    when(
      () => businessApiService.createMyProfile(
        accountType: any(named: 'accountType'),
        businessName: any(named: 'businessName'),
        address: any(named: 'address'),
      ),
    ).thenAnswer((_) async {
      created = true;
      return fakeBusinessJson(businessName: 'Acme Repairs');
    });

    await openBusinessProfile(tester, businessApiService: businessApiService);
    await tester.enterText(find.byKey(const Key('business-name-field')), 'Acme Repairs');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Company / Organization'));
    await tester.pump();
    await tester.tap(find.text('Create profile'));
    await tester.pumpAndSettle();

    verify(
      () => businessApiService.createMyProfile(
        accountType: 'company',
        businessName: 'Acme Repairs',
        address: any(named: 'address'),
      ),
    ).called(1);
    expect(find.text('Acme Repairs'), findsOneWidget);
    expect(find.text('Business details'), findsOneWidget); // the profile page's edit entry
  });

  testWidgets('4. Existing profile view never shows internal/ownership fields', (tester) async {
    final businessApiService = MockBusinessApiService();
    when(
      () => businessApiService.getMyProfile(),
    ).thenAnswer((_) async => fakeBusinessJson(businessName: 'Acme Repairs'));

    await openBusinessProfile(tester, businessApiService: businessApiService);

    expect(find.text('Acme Repairs'), findsOneWidget);
    expect(find.textContaining('business-1'), findsNothing); // user_id (ownership field)
    expect(find.textContaining('created_at'), findsNothing);
  });

  testWidgets('5. Editing pre-populates the form and saves via update', (tester) async {
    final businessApiService = MockBusinessApiService();
    // Same "the post-submit refresh re-fetches" reasoning as test 3 -
    // `getMyProfile()` must reflect the update on its SECOND call.
    var updated = false;
    when(() => businessApiService.getMyProfile()).thenAnswer((_) async {
      return fakeBusinessJson(businessName: updated ? 'Acme Repairs Ltd' : 'Acme Repairs');
    });
    when(
      () => businessApiService.updateMyProfile(
        businessName: any(named: 'businessName'),
        address: any(named: 'address'),
      ),
    ).thenAnswer((_) async {
      updated = true;
      return fakeBusinessJson(businessName: 'Acme Repairs Ltd');
    });

    await openBusinessProfile(tester, businessApiService: businessApiService);
    await tester.tap(find.text('Business details'));
    await tester.pumpAndSettle();

    // Pre-populated (Step 11's principle) - the existing name is already there.
    expect(find.text('Acme Repairs'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('business-name-field')), 'Acme Repairs Ltd');
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();

    verify(
      () => businessApiService.updateMyProfile(
        businessName: 'Acme Repairs Ltd',
        address: any(named: 'address'),
      ),
    ).called(1);
    expect(find.text('Acme Repairs Ltd'), findsOneWidget);
  });

  testWidgets('6. Error state shows retry, never a raw exception', (tester) async {
    final businessApiService = MockBusinessApiService();
    when(() => businessApiService.getMyProfile()).thenThrow(const ServerException());

    await openBusinessProfile(tester, businessApiService: businessApiService);

    expect(find.text('Something went wrong on our end. Please try again shortly.'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);

    when(
      () => businessApiService.getMyProfile(),
    ).thenAnswer((_) async => fakeBusinessJson(businessName: 'Acme Repairs'));
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();

    expect(find.text('Acme Repairs'), findsOneWidget);
  });
}
