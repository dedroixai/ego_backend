import 'package:ego_mobile/core/errors/storage_exception.dart';
import 'package:ego_mobile/services/storage/storage_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../test_support/test_app.dart';

/// Task 20 Step 17, Business cases (8-12). Every test reaches
/// `/business/profile` the real way: sign in -> Business mode -> "My
/// business profile". Mirrors `worker_profile_screen_test.dart` exactly -
/// same `CachedNetworkImage`-can't-resolve-real-URLs-in-`flutter
/// test` limitation, same bounded-pump workaround where a real image URL
/// is involved.
void main() {
  setUpAll(() {
    registerFallbackValue(ProfileImageOwner.business);
    registerFallbackValue(fakePickedImageFile());
  });

  Future<void> openBusinessProfile(
    WidgetTester tester, {
    required MockBusinessApiService businessApiService,
    required MockStorageService storageService,
  }) async {
    await tester.pumpWidget(
      buildTestApp(
        firebaseAuth: signedInFirebaseAuth().$1,
        businessApiService: businessApiService,
        storageService: storageService,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Business'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('My business profile'));
    await tester.tap(find.text('My business profile'));
    await tester.pumpAndSettle();
  }

  testWidgets('8. View profile without image shows a placeholder, not a broken image', (tester) async {
    final businessApiService = MockBusinessApiService();
    when(() => businessApiService.getMyProfile()).thenAnswer((_) async => fakeBusinessJson());
    final storageService = MockStorageService();

    await openBusinessProfile(tester, businessApiService: businessApiService, storageService: storageService);

    expect(find.byIcon(Icons.storefront), findsOneWidget); // ProfileAvatarPicker's business placeholder icon
    expect(find.byType(Image), findsNothing);
  });

  testWidgets('9. Upload a valid logo succeeds and updates the profile', (tester) async {
    final businessApiService = MockBusinessApiService();
    var uploaded = false;
    when(() => businessApiService.getMyProfile()).thenAnswer((_) async {
      return fakeBusinessJson(profileImageUrl: uploaded ? 'https://example.com/logo.jpg' : null);
    });
    when(
      () => businessApiService.updateMyProfile(
        accountType: any(named: 'accountType'),
        businessName: any(named: 'businessName'),
        address: any(named: 'address'),
        profileImageUrl: any(named: 'profileImageUrl'),
      ),
    ).thenAnswer((_) async {
      uploaded = true;
      return fakeBusinessJson(profileImageUrl: 'https://example.com/logo.jpg');
    });

    final storageService = MockStorageService();
    when(() => storageService.pickProfileImage()).thenAnswer((_) async => fakePickedImageFile());
    when(
      () => storageService.uploadProfileImage(
        firebaseUid: any(named: 'firebaseUid'),
        owner: any(named: 'owner'),
        file: any(named: 'file'),
      ),
    ).thenAnswer((_) async => 'https://example.com/logo.jpg');

    await openBusinessProfile(tester, businessApiService: businessApiService, storageService: storageService);
    await tester.tap(find.byIcon(Icons.camera_alt));
    // Bounded pumps, not `pumpAndSettle()` - see
    // `worker_profile_screen_test.dart` test 2's identical comment.
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    verify(
      () => businessApiService.updateMyProfile(
        accountType: any(named: 'accountType'),
        businessName: any(named: 'businessName'),
        address: any(named: 'address'),
        profileImageUrl: 'https://example.com/logo.jpg',
      ),
    ).called(1);
    expect(find.text('Logo updated'), findsOneWidget);
  });

  testWidgets('10. Replacing an existing logo uploads and reflects the new one', (tester) async {
    final businessApiService = MockBusinessApiService();
    var replaced = false;
    when(() => businessApiService.getMyProfile()).thenAnswer((_) async {
      return fakeBusinessJson(
        profileImageUrl: replaced ? 'https://example.com/new-logo.jpg' : 'https://example.com/old-logo.jpg',
      );
    });
    when(
      () => businessApiService.updateMyProfile(
        accountType: any(named: 'accountType'),
        businessName: any(named: 'businessName'),
        address: any(named: 'address'),
        profileImageUrl: any(named: 'profileImageUrl'),
      ),
    ).thenAnswer((_) async {
      replaced = true;
      return fakeBusinessJson(profileImageUrl: 'https://example.com/new-logo.jpg');
    });

    final storageService = MockStorageService();
    when(() => storageService.pickProfileImage()).thenAnswer((_) async => fakePickedImageFile());
    when(
      () => storageService.uploadProfileImage(
        firebaseUid: any(named: 'firebaseUid'),
        owner: any(named: 'owner'),
        file: any(named: 'file'),
      ),
    ).thenAnswer((_) async => 'https://example.com/new-logo.jpg');

    // Not `openBusinessProfile`/`pumpAndSettle()` throughout - this
    // profile already has a real image URL from the very first fetch.
    await tester.pumpWidget(
      buildTestApp(
        firebaseAuth: signedInFirebaseAuth().$1,
        businessApiService: businessApiService,
        storageService: storageService,
      ),
    );
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.tap(find.text('Business'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.ensureVisible(find.text('My business profile'));
    await tester.tap(find.text('My business profile'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.tap(find.byIcon(Icons.camera_alt));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    verify(
      () => storageService.uploadProfileImage(
        firebaseUid: any(named: 'firebaseUid'),
        owner: any(named: 'owner'),
        file: any(named: 'file'),
      ),
    ).called(1);
    expect(find.text('Logo updated'), findsOneWidget);
  });

  testWidgets('11. Invalid image is rejected with a clear message, profile unchanged', (tester) async {
    final businessApiService = MockBusinessApiService();
    when(() => businessApiService.getMyProfile()).thenAnswer((_) async => fakeBusinessJson());
    final storageService = MockStorageService();
    when(() => storageService.pickProfileImage()).thenAnswer((_) async => fakePickedImageFile());
    when(
      () => storageService.uploadProfileImage(
        firebaseUid: any(named: 'firebaseUid'),
        owner: any(named: 'owner'),
        file: any(named: 'file'),
      ),
    ).thenThrow(const InvalidImageException());

    await openBusinessProfile(tester, businessApiService: businessApiService, storageService: storageService);
    await tester.tap(find.byIcon(Icons.camera_alt));
    await tester.pumpAndSettle();

    expect(find.text('Please select a valid image file (JPG, PNG, or WebP).'), findsOneWidget);
    verifyNever(
      () => businessApiService.updateMyProfile(
        accountType: any(named: 'accountType'),
        businessName: any(named: 'businessName'),
        address: any(named: 'address'),
        profileImageUrl: any(named: 'profileImageUrl'),
      ),
    );
  });

  testWidgets('12. Upload failure is handled with a retry-friendly state', (tester) async {
    final businessApiService = MockBusinessApiService();
    when(() => businessApiService.getMyProfile()).thenAnswer((_) async => fakeBusinessJson());
    final storageService = MockStorageService();
    when(() => storageService.pickProfileImage()).thenAnswer((_) async => fakePickedImageFile());
    when(
      () => storageService.uploadProfileImage(
        firebaseUid: any(named: 'firebaseUid'),
        owner: any(named: 'owner'),
        file: any(named: 'file'),
      ),
    ).thenThrow(const StoragePermissionDeniedException());

    await openBusinessProfile(tester, businessApiService: businessApiService, storageService: storageService);
    await tester.tap(find.byIcon(Icons.camera_alt));
    await tester.pumpAndSettle();

    expect(find.text('You do not have permission to do that.'), findsOneWidget);
    expect(find.byIcon(Icons.camera_alt), findsOneWidget); // still tappable, not stuck
  });
}
