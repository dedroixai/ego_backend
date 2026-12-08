import 'package:inaivu_mobile/models/job.dart';
import 'package:inaivu_mobile/repositories/job_repository.dart';
import 'package:inaivu_mobile/services/api/job_api_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockJobApiService extends Mock implements JobApiService {}

/// Repository-layer test (Step 7/13) - proves `JobRepository` correctly
/// maps `JobApiService`'s raw JSON into `Job` models, using a mocked API
/// service so this never touches the network. See
/// `test/core/network/api_client_test.dart` for the layer below this
/// (ApiClient/AuthInterceptor), and the manual live-backend verification
/// in docs/flutter-development.md for the full-stack proof.
void main() {
  late _MockJobApiService apiService;
  late JobRepository repository;

  setUp(() {
    apiService = _MockJobApiService();
    repository = JobRepository(apiService);
  });

  test('listJobs maps a raw JSON list to a List<Job>', () async {
    when(
      () => apiService.listJobs(
        status: any(named: 'status'),
        categoryId: any(named: 'categoryId'),
        location: any(named: 'location'),
        limit: any(named: 'limit'),
        offset: any(named: 'offset'),
      ),
    ).thenAnswer(
      (_) async => [
        {
          'job_id': 'j1',
          'hiring_party_id': 'h1',
          'category_id': 'c1',
          'title': 'Fix leaking pipe',
          'budget': '1500.00',
          'status': 'open',
          'location': 'Mumbai',
          'created_at': '2026-01-01T00:00:00Z',
        },
      ],
    );

    final jobs = await repository.listJobs();

    expect(jobs, hasLength(1));
    expect(jobs.single, isA<Job>());
    expect(jobs.single.title, 'Fix leaking pipe');
  });

  test('getJob maps a raw JSON object to a single Job', () async {
    when(() => apiService.getJob('j1')).thenAnswer(
      (_) async => {
        'job_id': 'j1',
        'hiring_party_id': 'h1',
        'category_id': 'c1',
        'title': 'Fix leaking pipe',
        'description': 'Kitchen sink leaking',
        'budget': '1500.00',
        'status': 'open',
        'location': 'Mumbai',
        'created_at': '2026-01-01T00:00:00Z',
      },
    );

    final job = await repository.getJob('j1');

    expect(job.jobId, 'j1');
    expect(job.description, 'Kitchen sink leaking');
  });
}
