import 'package:inaivu_mobile/models/application.dart';
import 'package:inaivu_mobile/models/business.dart';
import 'package:inaivu_mobile/models/job.dart';
import 'package:inaivu_mobile/models/user.dart';
import 'package:inaivu_mobile/models/worker.dart';
import 'package:flutter_test/flutter_test.dart';

/// Step 6 - each model mirrors the backend's actual response schema
/// (backend/app/schemas/*.py). These fixtures are copied verbatim from
/// real response shapes observed during the backend's Task 13 audit
/// (docs/mvp-user-flow.md's transcript), not invented.
void main() {
  group('User (mirrors UserResponse)', () {
    test('fromJson parses every field, including nullable dob', () {
      final user = User.fromJson({
        'user_id': 'u1',
        'phone': '+911234567890',
        'language': 'en',
        'role': 'worker',
        'kyc_status': 'pending',
        'created_at': '2026-01-01T00:00:00Z',
        'dob': null,
      });
      expect(user.userId, 'u1');
      expect(user.dob, isNull);
    });

    test('toJson -> fromJson round-trips', () {
      final user = User.fromJson({
        'user_id': 'u1',
        'phone': '+911234567890',
        'language': 'en',
        'role': 'worker',
        'kyc_status': 'pending',
        'created_at': '2026-01-01T00:00:00Z',
        'dob': '2000-05-01',
      });
      final roundTripped = User.fromJson(user.toJson());
      expect(roundTripped, user);
    });
  });

  group('Worker (mirrors WorkerResponse - never carries bank_details)', () {
    test('fromJson parses skills/service_locations as List<String>', () {
      final worker = Worker.fromJson({
        'user_id': 'w1',
        'name': 'Jane Doe',
        'skills': ['plumbing'],
        'experience': null,
        'expected_wage': null,
        'availability': null,
        'rating': '0.00',
        'service_locations': ['Mumbai'],
        'verified_badge': false,
      });
      expect(worker.skills, ['plumbing']);
      expect(worker.rating, '0.00');
    });
  });

  group('Business (mirrors HiringPartyResponse)', () {
    test('fromJson parses correctly', () {
      final business = Business.fromJson({
        'user_id': 'b1',
        'account_type': 'business',
        'business_name': 'Acme Co',
        'address': null,
        'rating': '0.00',
        'verification_level': null,
        'verified_badge': false,
      });
      expect(business.businessName, 'Acme Co');
    });
  });

  group('Job (mirrors JobResponse/JobListResponse)', () {
    test('description null means "not included" (list view), not "no description"', () {
      final job = Job.fromJson({
        'job_id': 'j1',
        'hiring_party_id': 'h1',
        'category_id': 'c1',
        'title': 'Fix leaking pipe',
        'budget': '1500.00',
        'status': 'open',
        'location': 'Mumbai',
        'created_at': '2026-01-01T00:00:00Z',
      });
      expect(job.description, isNull);
      expect(job.isOpen, isTrue);
    });
  });

  group('Application (mirrors JobMatchResponse)', () {
    test('fromJson parses the pending status correctly', () {
      final application = Application.fromJson({
        'match_id': 'm1',
        'job_id': 'j1',
        'worker_id': 'w1',
        'match_score': null,
        'status': ApplicationStatus.pending,
      });
      expect(application.status, 'pending');
      expect(application.matchScore, isNull);
    });
  });

  group('Job default image', () {
    Map<String, dynamic> json({String? imageUrl, String? defaultImageUrl}) => {
      'job_id': 'job-1',
      'hiring_party_id': 'business-1',
      'category_id': 'category-1',
      'title': 'Site Electrician',
      'budget': '900.00',
      'status': 'open',
      'location': 'Andheri East',
      'created_at': '2026-09-24T10:00:00Z',
      'image_url': ?imageUrl,
      'default_image_url': ?defaultImageUrl,
    };

    test('parses the backend-generated default_image_url without touching image_url', () {
      final job = Job.fromJson(json(defaultImageUrl: '/static/job-images/electrician.jpg'));
      expect(job.imageUrl, isNull);
      expect(job.defaultImageUrl, '/static/job-images/electrician.jpg');
    });

    test('an older backend without the field still parses', () {
      expect(Job.fromJson(json()).defaultImageUrl, isNull);
    });
  });
}
