import 'dart:async';
import 'dart:typed_data';

import 'package:inaivu_mobile/core/errors/storage_exception.dart';
import 'package:inaivu_mobile/services/storage/storage_service.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mocktail/mocktail.dart';

class MockFirebaseStorage extends Mock implements FirebaseStorage {}

class MockReference extends Mock implements Reference {}

class MockImagePicker extends Mock implements ImagePicker {}

/// `Reference.putData()` returns an `UploadTask`, which implements
/// `Future<TaskSnapshot>` rather than just being one - a bare mocktail
/// `Mock` doesn't give `await` real `Future` semantics, so this delegates
/// every `Future` method to a real, resolved `Future<TaskSnapshot>`.
class FakeUploadTask extends Fake implements UploadTask {
  FakeUploadTask(this._future);
  final Future<TaskSnapshot> _future;

  @override
  Stream<TaskSnapshot> asStream() => _future.asStream();

  @override
  Future<TaskSnapshot> catchError(Function onError, {bool Function(Object)? test}) =>
      _future.catchError(onError, test: test);

  @override
  Future<R> then<R>(FutureOr<R> Function(TaskSnapshot) onValue, {Function? onError}) =>
      _future.then(onValue, onError: onError);

  @override
  Future<TaskSnapshot> timeout(Duration timeLimit, {FutureOr<TaskSnapshot> Function()? onTimeout}) =>
      _future.timeout(timeLimit, onTimeout: onTimeout);

  @override
  Future<TaskSnapshot> whenComplete(FutureOr<void> Function() action) => _future.whenComplete(action);
}

final _jpegBytes = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 0, 0, 0, 0, 0, 0, 0, 0]);
final _pngBytes = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0, 0, 0, 0, 0, 0, 0, 0]);

/// Task 20 Step 6/17 - `StorageService`'s own validation logic, unit
/// tested directly (no widget/network needed): file type (both by
/// extension AND by sniffing the actual leading bytes - Step 6's "Do NOT
/// accept arbitrary executable files"), size limit, and the
/// upload/pick-cancellation contract the two `*ProfileImageController`s
/// depend on.
void main() {
  setUpAll(() {
    registerFallbackValue(ImageSource.gallery);
    registerFallbackValue(Uint8List(0));
    registerFallbackValue(SettableMetadata());
  });

  late MockFirebaseStorage storage;
  late MockImagePicker picker;
  late StorageService service;

  setUp(() {
    storage = MockFirebaseStorage();
    picker = MockImagePicker();
    service = StorageService(storage, picker);
  });

  group('uploadProfileImage validation (Step 6)', () {
    test('rejects a file with a non-image extension before ever touching Storage', () async {
      final file = XFile.fromData(_jpegBytes, name: 'malware.exe', path: 'malware.exe');

      await expectLater(
        service.uploadProfileImage(firebaseUid: 'uid-1', owner: ProfileImageOwner.worker, file: file),
        throwsA(isA<InvalidImageException>()),
      );
      verifyNever(() => storage.ref(any()));
    });

    test('rejects content that does not actually look like an image, even with a .jpg name', () async {
      final file = XFile.fromData(
        Uint8List.fromList('this is not really a jpeg'.codeUnits),
        name: 'fake.jpg',
        path: 'fake.jpg',
      );

      await expectLater(
        service.uploadProfileImage(firebaseUid: 'uid-1', owner: ProfileImageOwner.worker, file: file),
        throwsA(isA<InvalidImageException>()),
      );
      verifyNever(() => storage.ref(any()));
    });

    test('rejects an empty file', () async {
      final file = XFile.fromData(Uint8List(0), name: 'empty.jpg', path: 'empty.jpg');

      await expectLater(
        service.uploadProfileImage(firebaseUid: 'uid-1', owner: ProfileImageOwner.worker, file: file),
        throwsA(isA<InvalidImageException>()),
      );
    });

    test('rejects a file over maxImageBytes', () async {
      final oversized = Uint8List(StorageService.maxImageBytes + 1);
      oversized.setRange(0, _jpegBytes.length, _jpegBytes);
      final file = XFile.fromData(oversized, name: 'huge.jpg', path: 'huge.jpg');

      await expectLater(
        service.uploadProfileImage(firebaseUid: 'uid-1', owner: ProfileImageOwner.worker, file: file),
        throwsA(isA<ImageTooLargeException>()),
      );
      verifyNever(() => storage.ref(any()));
    });

    test('accepts a real PNG (validated by magic bytes, not just its extension) and uploads it', () async {
      final file = XFile.fromData(_pngBytes, name: 'avatar.png', path: 'avatar.png');
      final ref = MockReference();
      when(() => storage.ref(any())).thenReturn(ref);
      when(() => ref.putData(any(), any())).thenAnswer((_) => FakeUploadTask(Future.value(MockTaskSnapshot())));
      when(() => ref.getDownloadURL()).thenAnswer((_) async => 'https://example.com/avatar.png');

      final url = await service.uploadProfileImage(firebaseUid: 'uid-1', owner: ProfileImageOwner.worker, file: file);

      expect(url, 'https://example.com/avatar.png');
      verify(() => storage.ref('users/uid-1/profile/worker/avatar.png')).called(1);
    });

    test('business owner uploads to the business-scoped path, not the worker one', () async {
      final file = XFile.fromData(_jpegBytes, name: 'logo.jpg', path: 'logo.jpg');
      final ref = MockReference();
      when(() => storage.ref(any())).thenReturn(ref);
      when(() => ref.putData(any(), any())).thenAnswer((_) => FakeUploadTask(Future.value(MockTaskSnapshot())));
      when(() => ref.getDownloadURL()).thenAnswer((_) async => 'https://example.com/logo.jpg');

      await service.uploadProfileImage(firebaseUid: 'uid-2', owner: ProfileImageOwner.business, file: file);

      verify(() => storage.ref('users/uid-2/profile/business/avatar.jpg')).called(1);
    });
  });

  group('pickProfileImage (Step 6)', () {
    test('returns null when the user cancels - not an error', () async {
      when(
        () => picker.pickImage(
          source: any(named: 'source'),
          maxWidth: any(named: 'maxWidth'),
          maxHeight: any(named: 'maxHeight'),
          imageQuality: any(named: 'imageQuality'),
        ),
      ).thenAnswer((_) async => null);

      expect(await service.pickProfileImage(), isNull);
    });

    test('returns the picked file on success', () async {
      final file = XFile.fromData(_jpegBytes, name: 'picked.jpg', path: 'picked.jpg');
      when(
        () => picker.pickImage(
          source: any(named: 'source'),
          maxWidth: any(named: 'maxWidth'),
          maxHeight: any(named: 'maxHeight'),
          imageQuality: any(named: 'imageQuality'),
        ),
      ).thenAnswer((_) async => file);

      final result = await service.pickProfileImage();

      expect(result?.name, 'picked.jpg');
    });
  });
}

class MockTaskSnapshot extends Mock implements TaskSnapshot {}
