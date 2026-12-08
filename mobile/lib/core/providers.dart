import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../features/auth/auth_state.dart';
import '../repositories/application_repository.dart';
import '../repositories/auth_repository.dart';
import '../repositories/business_repository.dart';
import '../repositories/check_in_repository.dart';
import '../repositories/completion_verification_repository.dart';
import '../repositories/device_token_repository.dart';
import '../repositories/job_category_repository.dart';
import '../repositories/job_repository.dart';
import '../repositories/message_repository.dart';
import '../repositories/notification_repository.dart';
import '../repositories/payment_repository.dart';
import '../repositories/user_repository.dart';
import '../repositories/worker_repository.dart';
import '../services/api/application_api_service.dart';
import '../services/api/business_api_service.dart';
import '../services/api/check_in_api_service.dart';
import '../services/api/completion_verification_api_service.dart';
import '../services/api/device_token_api_service.dart';
import '../services/api/job_api_service.dart';
import '../services/api/job_category_api_service.dart';
import '../services/api/message_api_service.dart';
import '../services/api/notification_api_service.dart';
import '../services/api/payment_api_service.dart';
import '../services/api/user_api_service.dart';
import '../services/api/worker_api_service.dart';
import '../services/auth/firebase_auth_service.dart';
import '../services/location/location_service.dart';
import '../services/notifications/notification_service.dart';
import '../services/storage/storage_service.dart';
import 'config/app_config.dart';
import 'network/api_client.dart';
import 'network/auth_interceptor.dart';

/// The app's full dependency-injection graph, in one place, wired bottom
/// (config/Firebase) to top (repositories) - see
/// `docs/flutter-architecture.md`'s "Data flow" section for the layer
/// diagram this graph implements. Every provider here is a plain
/// `Provider` (not a `NotifierProvider`) because none of this is mutable
/// UI state - it's dependency wiring, created once and reused. Feature
/// state (auth session, Worker/Business mode, etc.) lives in each
/// feature's own folder instead - see `lib/features/*`.
///
/// [AppConfig] itself is provided via an override in `main.dart` (it
/// needs `AppConfig.load()` called once before `runApp`); every provider
/// below just reads it with `ref.watch(appConfigProvider)`.
final appConfigProvider = Provider<AppConfig>((ref) {
  throw UnimplementedError('appConfigProvider must be overridden in main.dart via AppConfig.load()');
});

final firebaseAuthProvider = Provider<FirebaseAuth>((ref) => FirebaseAuth.instance);

final firebaseAuthServiceProvider = Provider<FirebaseAuthService>((ref) {
  return FirebaseAuthService(ref.watch(firebaseAuthProvider));
});

/// `AuthRepository` is defined here (ahead of the API/network providers
/// below) deliberately - it depends only on `firebaseAuthServiceProvider`,
/// nothing below it needs it, and `authStateProvider` right after this
/// depends ON it, matching Step 4's diagram exactly: Firebase Auth State
/// -> Auth Repository -> Auth State -> Router/UI.
final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository(ref.watch(firebaseAuthServiceProvider));
});

/// The raw Firebase auth stream, wrapped in Riverpod's own `AsyncValue`
/// (loading/data/error) - an internal building block for
/// [authStateProvider] below. Nothing outside this file should read this
/// directly; read [authStateProvider] instead, which has already resolved
/// the loading/error cases into Step 4's clean three-state [AuthState].
final _firebaseUserStreamProvider = StreamProvider<User?>((ref) {
  return ref.watch(authRepositoryProvider).authStateChanges;
});

/// Centralized authentication state (Step 4) - `lib/routing/app_router.dart`'s
/// redirect logic and every widget that needs "is someone signed in right
/// now" read this, never `FirebaseAuth`/`FirebaseAuthService` directly.
/// See `lib/features/auth/auth_state.dart` for what each state means and
/// why there are exactly three.
final authStateProvider = Provider<AuthState>((ref) {
  final asyncUser = ref.watch(_firebaseUserStreamProvider);
  return asyncUser.when(
    loading: () => const AuthState.initializing(),
    error: (_, _) => const AuthState.unauthenticated(),
    data: (user) => user == null ? const AuthState.unauthenticated() : AuthState.authenticated(user),
  );
});

final authInterceptorProvider = Provider<AuthInterceptor>((ref) {
  return AuthInterceptor(ref.watch(firebaseAuthServiceProvider));
});

final apiClientProvider = Provider<ApiClient>((ref) {
  return ApiClient(config: ref.watch(appConfigProvider), authInterceptor: ref.watch(authInterceptorProvider));
});

// --- API services (one per backend feature slice) --------------------

final userApiServiceProvider = Provider<UserApiService>((ref) => UserApiService(ref.watch(apiClientProvider)));

final workerApiServiceProvider = Provider<WorkerApiService>((ref) => WorkerApiService(ref.watch(apiClientProvider)));

final businessApiServiceProvider = Provider<BusinessApiService>(
  (ref) => BusinessApiService(ref.watch(apiClientProvider)),
);

final jobApiServiceProvider = Provider<JobApiService>((ref) => JobApiService(ref.watch(apiClientProvider)));

final jobCategoryApiServiceProvider = Provider<JobCategoryApiService>(
  (ref) => JobCategoryApiService(ref.watch(apiClientProvider)),
);

final applicationApiServiceProvider = Provider<ApplicationApiService>(
  (ref) => ApplicationApiService(ref.watch(apiClientProvider)),
);

final deviceTokenApiServiceProvider = Provider<DeviceTokenApiService>(
  (ref) => DeviceTokenApiService(ref.watch(apiClientProvider)),
);

final notificationApiServiceProvider = Provider<NotificationApiService>(
  (ref) => NotificationApiService(ref.watch(apiClientProvider)),
);

final messageApiServiceProvider = Provider<MessageApiService>((ref) => MessageApiService(ref.watch(apiClientProvider)));

final paymentApiServiceProvider = Provider<PaymentApiService>((ref) => PaymentApiService(ref.watch(apiClientProvider)));

final checkInApiServiceProvider = Provider<CheckInApiService>((ref) => CheckInApiService(ref.watch(apiClientProvider)));

final completionVerificationApiServiceProvider = Provider<CompletionVerificationApiService>(
  (ref) => CompletionVerificationApiService(ref.watch(apiClientProvider)),
);

// --- Repositories (what controllers/widgets actually depend on) -------
// authRepositoryProvider is defined above, next to authStateProvider.

final userRepositoryProvider = Provider<UserRepository>((ref) => UserRepository(ref.watch(userApiServiceProvider)));

final workerRepositoryProvider = Provider<WorkerRepository>(
  (ref) => WorkerRepository(ref.watch(workerApiServiceProvider)),
);

final businessRepositoryProvider = Provider<BusinessRepository>(
  (ref) => BusinessRepository(ref.watch(businessApiServiceProvider)),
);

final jobRepositoryProvider = Provider<JobRepository>((ref) => JobRepository(ref.watch(jobApiServiceProvider)));

final jobCategoryRepositoryProvider = Provider<JobCategoryRepository>(
  (ref) => JobCategoryRepository(ref.watch(jobCategoryApiServiceProvider)),
);

final applicationRepositoryProvider = Provider<ApplicationRepository>(
  (ref) => ApplicationRepository(ref.watch(applicationApiServiceProvider)),
);

final deviceTokenRepositoryProvider = Provider<DeviceTokenRepository>(
  (ref) => DeviceTokenRepository(ref.watch(deviceTokenApiServiceProvider)),
);

final messageRepositoryProvider = Provider<MessageRepository>(
  (ref) => MessageRepository(ref.watch(messageApiServiceProvider)),
);

final notificationRepositoryProvider = Provider<NotificationRepository>(
  (ref) => NotificationRepository(ref.watch(notificationApiServiceProvider)),
);

final paymentRepositoryProvider = Provider<PaymentRepository>(
  (ref) => PaymentRepository(ref.watch(paymentApiServiceProvider)),
);

final checkInRepositoryProvider = Provider<CheckInRepository>(
  (ref) => CheckInRepository(ref.watch(checkInApiServiceProvider)),
);

final completionVerificationRepositoryProvider = Provider<CompletionVerificationRepository>(
  (ref) => CompletionVerificationRepository(ref.watch(completionVerificationApiServiceProvider)),
);

// --- Storage (Task 20 - profile images) --------------------------------

final firebaseStorageProvider = Provider<FirebaseStorage>((ref) => FirebaseStorage.instance);

final imagePickerProvider = Provider<ImagePicker>((ref) => ImagePicker());

final storageServiceProvider = Provider<StorageService>((ref) {
  return StorageService(ref.watch(firebaseStorageProvider), ref.watch(imagePickerProvider));
});

// --- Notifications (Task 21 - FCM) --------------------------------------

final firebaseMessagingProvider = Provider<FirebaseMessaging>((ref) => FirebaseMessaging.instance);

final notificationServiceProvider = Provider<NotificationService>((ref) {
  return NotificationService(ref.watch(firebaseMessagingProvider));
});

// --- Device location (dashboard title bar) ------------------------------

final locationServiceProvider = Provider<LocationService>((ref) => LocationService());
