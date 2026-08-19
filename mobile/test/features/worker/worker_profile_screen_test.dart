import 'package:ego_mobile/core/errors/storage_exception.dart';
import 'package:ego_mobile/services/storage/storage_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../test_support/test_app.dart';

/// Task 20 Step 17, Worker cases (1-7). Every test reaches
/// `/worker/profile` the real way: sign in (Worker is the default mode,
/// no mode switch needed) -> tap "My worker profile".
Future<void> openWorkerProfile(
  WidgetTester tester, {
  required MockWorkerApiService workerApiService,
  required MockStorageService storageService,
}) async {
  await tester.pumpWidget(
    buildTestApp(firebaseAuth: signedInFirebaseAuth().$1, workerApiService: workerApiService, storageService: storageService),
  );
  await tester.pumpAndSettle();
  // The dashboard's ad-space banner made "My worker profile" fall below
  // the default test viewport's fold - scroll it into view first (a real
  // user would just scroll down too; this isn't a widget that should be
  // findable-but-untappable).
  await tester.ensureVisible(find.text('My worker profile'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('My worker profile'));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() {
    // mocktail needs a fallback instance for any custom type used with
    // `any(named: ...)` - registered per test FILE (isolate), not shared
    // with `storage_service_test.dart`'s own registration.
    registerFallbackValue(ProfileImageOwner.worker);
    registerFallbackValue(fakePickedImageFile());
  });


  testWidgets('1. View profile without image shows a placeholder, not a broken image', (tester) async {
    final workerApiService = MockWorkerApiService();
    when(() => workerApiService.getMyProfile()).thenAnswer((_) async => fakeWorkerJson());
    final storageService = MockStorageService();

    await openWorkerProfile(tester, workerApiService: workerApiService, storageService: storageService);

    expect(find.byIcon(Icons.person), findsOneWidget); // ProfileAvatarPicker's default placeholder
    expect(find.byType(Image), findsNothing);
  });

  testWidgets('2. Upload a valid image succeeds and updates the profile', (tester) async {
    final workerApiService = MockWorkerApiService();
    var uploaded = false;
    when(() => workerApiService.getMyProfile()).thenAnswer((_) async {
      return fakeWorkerJson(profileImageUrl: uploaded ? 'https://example.com/new.jpg' : null);
    });
    when(
      () => workerApiService.updateMyProfile(
        name: any(named: 'name'),
        skills: any(named: 'skills'),
        serviceLocations: any(named: 'serviceLocations'),
        experience: any(named: 'experience'),
        expectedWage: any(named: 'expectedWage'),
        availability: any(named: 'availability'),
        bankDetails: any(named: 'bankDetails'),
        profileImageUrl: any(named: 'profileImageUrl'),
      ),
    ).thenAnswer((_) async {
      uploaded = true;
      return fakeWorkerJson(profileImageUrl: 'https://example.com/new.jpg');
    });

    final storageService = MockStorageService();
    when(() => storageService.pickProfileImage()).thenAnswer((_) async => fakePickedImageFile());
    when(
      () => storageService.uploadProfileImage(
        firebaseUid: any(named: 'firebaseUid'),
        owner: any(named: 'owner'),
        file: any(named: 'file'),
      ),
    ).thenAnswer((_) async => 'https://example.com/new.jpg');

    await openWorkerProfile(tester, workerApiService: workerApiService, storageService: storageService);
    await tester.tap(find.byIcon(Icons.camera_alt));
    // Not `pumpAndSettle()` - once the refreshed profile has a real
    // `profileImageUrl`, `ProfileAvatarPicker`'s `CachedNetworkImage`
    // attempts a real network fetch that `flutter test`'s environment
    // never cleanly resolves, so `pumpAndSettle` would hang. Bounded
    // pumps are enough to flush the upload -> backend PATCH -> refresh ->
    // SnackBar chain, which is what these assertions actually check.
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    verify(
      () => workerApiService.updateMyProfile(
        name: any(named: 'name'),
        skills: any(named: 'skills'),
        serviceLocations: any(named: 'serviceLocations'),
        experience: any(named: 'experience'),
        expectedWage: any(named: 'expectedWage'),
        availability: any(named: 'availability'),
        bankDetails: any(named: 'bankDetails'),
        profileImageUrl: 'https://example.com/new.jpg',
      ),
    ).called(1);
    expect(find.text('Profile photo updated'), findsOneWidget);
  });

  testWidgets('3. Replacing an existing image uploads and reflects the new one', (tester) async {
    final workerApiService = MockWorkerApiService();
    var replaced = false;
    when(() => workerApiService.getMyProfile()).thenAnswer((_) async {
      return fakeWorkerJson(
        profileImageUrl: replaced ? 'https://example.com/replacement.jpg' : 'https://example.com/old.jpg',
      );
    });
    when(
      () => workerApiService.updateMyProfile(
        name: any(named: 'name'),
        skills: any(named: 'skills'),
        serviceLocations: any(named: 'serviceLocations'),
        experience: any(named: 'experience'),
        expectedWage: any(named: 'expectedWage'),
        availability: any(named: 'availability'),
        bankDetails: any(named: 'bankDetails'),
        profileImageUrl: any(named: 'profileImageUrl'),
      ),
    ).thenAnswer((_) async {
      replaced = true;
      return fakeWorkerJson(profileImageUrl: 'https://example.com/replacement.jpg');
    });

    final storageService = MockStorageService();
    when(() => storageService.pickProfileImage()).thenAnswer((_) async => fakePickedImageFile());
    when(
      () => storageService.uploadProfileImage(
        firebaseUid: any(named: 'firebaseUid'),
        owner: any(named: 'owner'),
        file: any(named: 'file'),
      ),
    ).thenAnswer((_) async => 'https://example.com/replacement.jpg');

    // Not `openWorkerProfile`/`pumpAndSettle()` - this profile already
    // has a real image URL from the very first fetch, so
    // `CachedNetworkImage`'s network attempt would hang `pumpAndSettle`
    // immediately (see test 2's identical comment). Bounded pumps
    // throughout instead.
    await tester.pumpWidget(
      buildTestApp(firebaseAuth: signedInFirebaseAuth().$1, workerApiService: workerApiService, storageService: storageService),
    );
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    // The dashboard's ad-space banner made this fall below the default
    // test viewport's fold - see openWorkerProfile's identical comment.
    await tester.ensureVisible(find.text('My worker profile'));
    await tester.pump();
    await tester.tap(find.text('My worker profile'));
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
    expect(find.text('Profile photo updated'), findsOneWidget);
  });

  testWidgets('4. Invalid image is rejected with a clear message, profile unchanged', (tester) async {
    final workerApiService = MockWorkerApiService();
    when(() => workerApiService.getMyProfile()).thenAnswer((_) async => fakeWorkerJson());
    final storageService = MockStorageService();
    when(() => storageService.pickProfileImage()).thenAnswer((_) async => fakePickedImageFile());
    when(
      () => storageService.uploadProfileImage(
        firebaseUid: any(named: 'firebaseUid'),
        owner: any(named: 'owner'),
        file: any(named: 'file'),
      ),
    ).thenThrow(const InvalidImageException());

    await openWorkerProfile(tester, workerApiService: workerApiService, storageService: storageService);
    await tester.tap(find.byIcon(Icons.camera_alt));
    await tester.pumpAndSettle();

    expect(find.text('Please select a valid image file (JPG, PNG, or WebP).'), findsOneWidget);
    verifyNever(
      () => workerApiService.updateMyProfile(
        name: any(named: 'name'),
        skills: any(named: 'skills'),
        serviceLocations: any(named: 'serviceLocations'),
        experience: any(named: 'experience'),
        expectedWage: any(named: 'expectedWage'),
        availability: any(named: 'availability'),
        bankDetails: any(named: 'bankDetails'),
        profileImageUrl: any(named: 'profileImageUrl'),
      ),
    );
  });

  testWidgets('5. Oversized image is rejected with a clear message', (tester) async {
    final workerApiService = MockWorkerApiService();
    when(() => workerApiService.getMyProfile()).thenAnswer((_) async => fakeWorkerJson());
    final storageService = MockStorageService();
    when(() => storageService.pickProfileImage()).thenAnswer((_) async => fakePickedImageFile());
    when(
      () => storageService.uploadProfileImage(
        firebaseUid: any(named: 'firebaseUid'),
        owner: any(named: 'owner'),
        file: any(named: 'file'),
      ),
    ).thenThrow(const ImageTooLargeException());

    await openWorkerProfile(tester, workerApiService: workerApiService, storageService: storageService);
    await tester.tap(find.byIcon(Icons.camera_alt));
    await tester.pumpAndSettle();

    expect(find.text('This image is too large. Please choose one under 5 MB.'), findsOneWidget);
  });

  testWidgets('6. Upload failure is handled with a retry-friendly state', (tester) async {
    final workerApiService = MockWorkerApiService();
    when(() => workerApiService.getMyProfile()).thenAnswer((_) async => fakeWorkerJson());
    final storageService = MockStorageService();
    when(() => storageService.pickProfileImage()).thenAnswer((_) async => fakePickedImageFile());
    when(
      () => storageService.uploadProfileImage(
        firebaseUid: any(named: 'firebaseUid'),
        owner: any(named: 'owner'),
        file: any(named: 'file'),
      ),
    ).thenThrow(const StorageUnknownException());

    await openWorkerProfile(tester, workerApiService: workerApiService, storageService: storageService);
    await tester.tap(find.byIcon(Icons.camera_alt));
    await tester.pumpAndSettle();

    expect(find.text('Could not upload the image. Please try again.'), findsOneWidget);
    // Still tappable - not stuck in a permanent loading/disabled state.
    expect(find.byIcon(Icons.camera_alt), findsOneWidget);
  });

  testWidgets('7. Profile metadata (profile_image_url) is sent to the backend after a successful upload', (
    tester,
  ) async {
    final workerApiService = MockWorkerApiService();
    when(() => workerApiService.getMyProfile()).thenAnswer((_) async => fakeWorkerJson());
    when(
      () => workerApiService.updateMyProfile(
        name: any(named: 'name'),
        skills: any(named: 'skills'),
        serviceLocations: any(named: 'serviceLocations'),
        experience: any(named: 'experience'),
        expectedWage: any(named: 'expectedWage'),
        availability: any(named: 'availability'),
        bankDetails: any(named: 'bankDetails'),
        profileImageUrl: any(named: 'profileImageUrl'),
      ),
    ).thenAnswer((_) async => fakeWorkerJson(profileImageUrl: 'https://example.com/uploaded.jpg'));

    final storageService = MockStorageService();
    when(() => storageService.pickProfileImage()).thenAnswer((_) async => fakePickedImageFile());
    when(
      () => storageService.uploadProfileImage(
        firebaseUid: 'test-uid',
        owner: ProfileImageOwner.worker,
        file: any(named: 'file'),
      ),
    ).thenAnswer((_) async => 'https://example.com/uploaded.jpg');

    await openWorkerProfile(tester, workerApiService: workerApiService, storageService: storageService);
    await tester.tap(find.byIcon(Icons.camera_alt));
    await tester.pumpAndSettle();

    // Uploaded with THIS signed-in user's own Firebase UID and the
    // correct owner scope - never a different/guessed uid (Step 14).
    verify(
      () => storageService.uploadProfileImage(firebaseUid: 'test-uid', owner: ProfileImageOwner.worker, file: any(named: 'file')),
    ).called(1);
    verify(
      () => workerApiService.updateMyProfile(
        name: any(named: 'name'),
        skills: any(named: 'skills'),
        serviceLocations: any(named: 'serviceLocations'),
        experience: any(named: 'experience'),
        expectedWage: any(named: 'expectedWage'),
        availability: any(named: 'availability'),
        bankDetails: any(named: 'bankDetails'),
        profileImageUrl: 'https://example.com/uploaded.jpg',
      ),
    ).called(1);
  });
}
