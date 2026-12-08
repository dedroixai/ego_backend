import 'dart:typed_data';

import 'package:inaivu_mobile/core/config/app_config.dart';
import 'package:inaivu_mobile/core/providers.dart';
import 'package:inaivu_mobile/core/theme/app_theme.dart';
import 'package:inaivu_mobile/routing/app_router.dart';
import 'package:inaivu_mobile/services/api/application_api_service.dart';
import 'package:inaivu_mobile/services/api/business_api_service.dart';
import 'package:inaivu_mobile/services/api/job_api_service.dart';
import 'package:inaivu_mobile/features/dashboard/splash_screen.dart';
import 'package:inaivu_mobile/features/notifications/notification_registration_controller.dart';
import 'package:inaivu_mobile/features/notifications/push_notification_listener.dart';
import 'package:inaivu_mobile/services/api/device_token_api_service.dart';
import 'package:inaivu_mobile/services/api/job_category_api_service.dart';
import 'package:inaivu_mobile/services/api/message_api_service.dart';
import 'package:inaivu_mobile/services/api/notification_api_service.dart';
import 'package:inaivu_mobile/services/api/user_api_service.dart';
import 'package:inaivu_mobile/services/api/worker_api_service.dart';
import 'package:inaivu_mobile/services/location/location_service.dart';
import 'package:inaivu_mobile/services/notifications/notification_service.dart';
import 'package:inaivu_mobile/services/storage/storage_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mocktail/mocktail.dart';

/// Shared test scaffolding for widget tests that render the real
/// `goRouterProvider`/`DashboardScreen` (Task 16) - only `FirebaseAuth`
/// and the `*ApiService`s are faked; every layer above them
/// (repositories, controllers, screens, routing) runs for real, exactly
/// as in the shipped app. This is what makes these "the app, minus a
/// network and a Firebase project" rather than isolated unit tests.
class MockFirebaseAuth extends Mock implements FirebaseAuth {}

class MockUser extends Mock implements User {}

class MockJobApiService extends Mock implements JobApiService {}

class MockUserApiService extends Mock implements UserApiService {}

class MockWorkerApiService extends Mock implements WorkerApiService {}

class MockBusinessApiService extends Mock implements BusinessApiService {}

class MockApplicationApiService extends Mock implements ApplicationApiService {}

class MockJobCategoryApiService extends Mock implements JobCategoryApiService {}

class MockDeviceTokenApiService extends Mock implements DeviceTokenApiService {}

class MockNotificationApiService extends Mock implements NotificationApiService {}

class MockMessageApiService extends Mock implements MessageApiService {}

class MockLocationService extends Mock implements LocationService {}

/// A `LocationService` fake that resolves instantly to a fixed place name
/// - the default so tests that don't care about the dashboard's location
/// title never attempt a real `Geolocator`/`geocoding` platform-channel
/// call (there is no test binding for either plugin, so an un-overridden
/// `locationServiceProvider` would throw `MissingPluginException`).
MockLocationService fakeLocationService() {
  final service = MockLocationService();
  when(() => service.isLocationServiceEnabled()).thenAnswer((_) async => true);
  when(() => service.permissionStatus()).thenAnswer((_) async => LocationPermission.whileInUse);
  when(() => service.requestPermission()).thenAnswer((_) async => LocationPermission.whileInUse);
  when(() => service.getCurrentPosition()).thenAnswer(
    (_) async => Position(
      latitude: 19.0760,
      longitude: 72.8777,
      timestamp: DateTime(2026),
      accuracy: 10,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    ),
  );
  when(
    () => service.placeName(
      latitude: any(named: 'latitude'),
      longitude: any(named: 'longitude'),
    ),
  ).thenAnswer((_) async => 'Mumbai, Maharashtra');
  return service;
}

/// `notificationServiceProvider` is overridden with this directly (Task
/// 21) - same reasoning as `MockStorageService` below: `NotificationService`
/// wraps `FirebaseMessaging`, which has no usable fake in a `flutter
/// test` environment (no real platform channel). CRITICAL that this is
/// always overridden with a safe default (see `buildTestApp`) - `InaivuApp`
/// (`main.dart`) unconditionally watches
/// `notificationRegistrationControllerProvider` at the app root, so
/// EVERY widget test that renders `TestApp` activates it, not just tests
/// that care about notifications.
class MockNotificationService extends Mock implements NotificationService {}

/// A `NotificationService` fake that behaves like "permission not yet
/// granted, nothing to register" - the default so tests that don't care
/// about notifications never attempt a real Firebase Messaging call.
/// Tests that DO care override individual methods with their own `when()`
/// afterward.
MockNotificationService fakeQuietNotificationService() {
  final service = MockNotificationService();
  when(() => service.initialize()).thenAnswer((_) async {});
  when(() => service.permissionStatus()).thenAnswer((_) async => AuthorizationStatus.denied);
  when(() => service.requestPermission()).thenAnswer((_) async => AuthorizationStatus.denied);
  when(() => service.getToken()).thenAnswer((_) async => null);
  when(() => service.onTokenRefresh).thenAnswer((_) => const Stream.empty());
  when(() => service.onForegroundMessage).thenAnswer((_) => const Stream.empty());
  when(() => service.onNotificationTap).thenAnswer((_) => const Stream.empty());
  when(() => service.getInitialMessage()).thenAnswer((_) async => null);
  return service;
}

/// `storageServiceProvider` is overridden with this directly (Task 20) -
/// unlike `*ApiService`s, `StorageService` wraps the real Firebase
/// Storage SDK, which has no dependency-injectable fake and requires a
/// real Firebase project to even construct in a test environment.
/// Mocking `StorageService` itself (the layer this app's own code
/// actually depends on - Step 9's "reusable Storage service" boundary)
/// keeps every screen/controller above it exercised for real, exactly
/// like every other `*ApiService` mock in this file.
class MockStorageService extends Mock implements StorageService {}

/// A minimal real (not mocked) JPEG-shaped file for tests that need
/// `StorageService.pickProfileImage()` to return something -
/// `XFile.fromData` is a real `cross_file` constructor (not a fake), so
/// `.name`/`.readAsBytes()`/`.length()` all behave exactly like a real
/// picked file would.
XFile fakePickedImageFile({String name = 'avatar.jpg'}) {
  return XFile.fromData(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 0, 0, 0, 0, 0, 0, 0, 0]), name: name, path: name);
}

/// A `NotificationApiService` fake that resolves instantly with an empty
/// notification list - the default so tests that sign in and happen to
/// reach `/notifications` never make a real network call unless they
/// specifically care about it.
MockNotificationApiService fakeEmptyNotificationApiService() {
  final service = MockNotificationApiService();
  when(
    () => service.listMyNotifications(
      unreadOnly: any(named: 'unreadOnly'),
      limit: any(named: 'limit'),
      offset: any(named: 'offset'),
    ),
  ).thenAnswer((_) async => []);
  return service;
}

/// A `JobApiService` fake that resolves instantly with an empty job list
/// unless a test overrides its behavior with mocktail's `when()` after
/// construction - used as the default so tests that don't care about job
/// data never make a real (slow/failing) network call just because the
/// dashboard always renders a job-discovery section.
MockJobApiService fakeEmptyJobApiService() {
  final service = MockJobApiService();
  when(
    () => service.listJobs(
      status: any(named: 'status'),
      categoryId: any(named: 'categoryId'),
      location: any(named: 'location'),
      search: any(named: 'search'),
      limit: any(named: 'limit'),
      offset: any(named: 'offset'),
    ),
  ).thenAnswer((_) async => []);
  return service;
}

/// An `ApplicationApiService` fake that resolves instantly with an empty
/// applications list - the default so tests that sign in and reach
/// `/applications` or Job Details (both of which watch
/// `myApplicationsProvider`) never make a real network call.
MockApplicationApiService fakeEmptyApplicationApiService() {
  final service = MockApplicationApiService();
  when(
    () => service.listMyApplications(
      limit: any(named: 'limit'),
      offset: any(named: 'offset'),
    ),
  ).thenAnswer((_) async => []);
  return service;
}

/// A `JobCategoryApiService` fake that resolves instantly with one
/// category by default - most Business-flow tests (Create/Edit Job) need
/// at least one selectable category to reach the actual form; tests that
/// specifically exercise the "no categories" state override this
/// explicitly instead.
MockJobCategoryApiService fakeJobCategoryApiService({List<Map<String, dynamic>>? categories}) {
  final service = MockJobCategoryApiService();
  when(
    () => service.listJobCategories(
      limit: any(named: 'limit'),
      offset: any(named: 'offset'),
    ),
  ).thenAnswer((_) async => categories ?? [fakeJobCategoryJson()]);
  return service;
}

MockFirebaseAuth signedOutFirebaseAuth() {
  final auth = MockFirebaseAuth();
  when(() => auth.currentUser).thenReturn(null);
  when(() => auth.authStateChanges()).thenAnswer((_) => Stream.value(null));
  return auth;
}

(MockFirebaseAuth, MockUser) signedInFirebaseAuth({String uid = 'test-uid', String? phoneNumber = '+919876543210'}) {
  final auth = MockFirebaseAuth();
  final user = MockUser();
  when(() => user.uid).thenReturn(uid);
  when(() => user.phoneNumber).thenReturn(phoneNumber);
  when(() => auth.currentUser).thenReturn(user);
  when(() => auth.authStateChanges()).thenAnswer((_) => Stream.value(user));
  return (auth, user);
}

Map<String, dynamic> fakeJobJson({String id = 'job-1', String title = 'Fix leaking pipe', String status = 'open'}) {
  return {
    'job_id': id,
    'hiring_party_id': 'business-1',
    'category_id': 'category-1',
    'title': title,
    'budget': '1500.00',
    'status': status,
    'location': 'Mumbai, Maharashtra',
    'created_at': DateTime.now().toIso8601String(),
  };
}

Map<String, dynamic> fakeJobCategoryJson({String id = 'category-1', String name = 'Plumbing'}) {
  return {'category_id': id, 'name': name};
}

Map<String, dynamic> fakeBusinessJson({
  String userId = 'business-1',
  String? businessName = 'Acme Repairs',
  String? profileImageUrl,
}) {
  return {
    'user_id': userId,
    'account_type': 'business',
    'verified_badge': false,
    'business_name': businessName,
    'address': 'Mumbai, Maharashtra',
    'rating': null,
    'verification_level': null,
    'profile_image_url': profileImageUrl,
  };
}

Map<String, dynamic> fakeWorkerJson({String name = 'Jane Doe', String? profileImageUrl}) {
  return {
    'user_id': 'worker-1',
    'name': name,
    'skills': ['plumbing'],
    'experience': null,
    'expected_wage': null,
    'availability': null,
    'rating': '0.00',
    'service_locations': ['Mumbai'],
    'verified_badge': false,
    'profile_image_url': profileImageUrl,
  };
}

Map<String, dynamic> fakeWorkerSummaryJson({
  String userId = 'worker-1',
  String name = 'Jane Doe',
  List<String> skills = const ['plumbing'],
  bool verifiedBadge = false,
  String? rating = '4.50',
  String? availability = 'weekdays',
}) {
  return {
    'user_id': userId,
    'name': name,
    'skills': skills,
    'verified_badge': verifiedBadge,
    'rating': rating,
    'availability': availability,
  };
}

/// `JobMatchWithWorkerResponse` shape (Task 19) - what
/// `GET /jobs/{jobId}/applications` and `GET /applications/{id}` return.
Map<String, dynamic> fakeApplicantJson({
  String matchId = 'match-1',
  String jobId = 'job-1',
  String status = 'pending',
  Map<String, dynamic>? worker,
}) {
  return {
    'match_id': matchId,
    'job_id': jobId,
    'worker_id': (worker ?? fakeWorkerSummaryJson())['user_id'],
    'match_score': null,
    'status': status,
    'worker': worker ?? fakeWorkerSummaryJson(),
  };
}

Widget buildTestApp({
  required FirebaseAuth firebaseAuth,
  JobApiService? jobApiService,
  UserApiService? userApiService,
  WorkerApiService? workerApiService,
  BusinessApiService? businessApiService,
  ApplicationApiService? applicationApiService,
  JobCategoryApiService? jobCategoryApiService,
  StorageService? storageService,
  NotificationService? notificationService,
  DeviceTokenApiService? deviceTokenApiService,
  NotificationApiService? notificationApiService,
  LocationService? locationService,
  MessageApiService? messageApiService,
  String initialLocation = '/dashboard',
}) {
  return ProviderScope(
    overrides: [
      appConfigProvider.overrideWithValue(AppConfig.forTesting()),
      // Most tests exercise the dashboard onward; the welcome screen has its
      // own tests that pass `initialLocation: '/welcome'`.
      initialLocationProvider.overrideWithValue(initialLocation),
      firebaseAuthProvider.overrideWithValue(firebaseAuth),
      jobApiServiceProvider.overrideWithValue(jobApiService ?? fakeEmptyJobApiService()),
      applicationApiServiceProvider.overrideWithValue(applicationApiService ?? fakeEmptyApplicationApiService()),
      jobCategoryApiServiceProvider.overrideWithValue(jobCategoryApiService ?? fakeJobCategoryApiService()),
      storageServiceProvider.overrideWithValue(storageService ?? MockStorageService()),
      notificationServiceProvider.overrideWithValue(notificationService ?? fakeQuietNotificationService()),
      deviceTokenApiServiceProvider.overrideWithValue(deviceTokenApiService ?? MockDeviceTokenApiService()),
      notificationApiServiceProvider.overrideWithValue(notificationApiService ?? fakeEmptyNotificationApiService()),
      locationServiceProvider.overrideWithValue(locationService ?? fakeLocationService()),
      if (userApiService != null) userApiServiceProvider.overrideWithValue(userApiService),
      if (workerApiService != null) workerApiServiceProvider.overrideWithValue(workerApiService),
      if (businessApiService != null) businessApiServiceProvider.overrideWithValue(businessApiService),
      if (messageApiService != null) messageApiServiceProvider.overrideWithValue(messageApiService),
    ],
    child: const TestApp(),
  );
}

final _testScaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

/// Mirrors `main.dart`'s real `InaivuApp` structure exactly (Task 21) - it
/// must, since `NotificationRegistrationController`/`PushNotificationListener`
/// are wired at the APP ROOT, not inside any screen. A `TestApp` that
/// didn't replicate this would silently never exercise either one, no
/// matter what a test asserts - this is what `InaivuApp` itself looks like,
/// duplicated here only because widget tests render `TestApp`, not the
/// real `main.dart` entrypoint.
class TestApp extends ConsumerWidget {
  const TestApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(goRouterProvider);
    ref.watch(notificationRegistrationControllerProvider);
    final isInitializing = ref.watch(authStateProvider).isInitializing;

    return MaterialApp.router(
      theme: AppTheme.light(),
      routerConfig: router,
      scaffoldMessengerKey: _testScaffoldMessengerKey,
      builder: (context, child) {
        return PushNotificationListener(
          scaffoldMessengerKey: _testScaffoldMessengerKey,
          // Mirrors main.dart's AnimatedSwitcher exactly - see its
          // comment for why.
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 450),
            switchInCurve: Curves.easeOut,
            switchOutCurve: Curves.easeIn,
            transitionBuilder: (widget, animation) => FadeTransition(
              opacity: animation,
              child: ScaleTransition(scale: Tween(begin: 0.98, end: 1.0).animate(animation), child: widget),
            ),
            child: isInitializing
                ? const SplashScreen(key: ValueKey('splash'))
                : KeyedSubtree(key: const ValueKey('app'), child: child!),
          ),
        );
      },
    );
  }
}
