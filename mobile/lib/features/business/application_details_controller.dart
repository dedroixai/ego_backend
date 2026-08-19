import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../models/applicant_application.dart';

/// A single application, by ID (Task 19 Step 5) - `GET /applications/{id}`,
/// shared between the applicant worker and the owning business
/// (docs/access-control.md); this app only ever navigates here from the
/// Business Applicants list, but the endpoint's own authorization is what
/// actually decides who may view it, not this screen.
final applicationDetailsProvider = FutureProvider.family<ApplicantApplication, String>((ref, applicationId) {
  return ref.read(applicationRepositoryProvider).getApplication(applicationId);
});
