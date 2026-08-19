import 'package:dio/dio.dart';

import '../../services/auth/token_provider.dart';

/// Attaches `Authorization: Bearer <Firebase ID token>` to every outgoing
/// request automatically (Step 5) - no `*ApiService` method ever sets this
/// header itself.
///
/// If the user is signed out, [TokenProvider.getIdToken] returns `null`
/// and this interceptor simply does not add the header - the request
/// still goes out. This is deliberate: public endpoints (`GET /jobs`,
/// `GET /jobs/{id}`) must work with no signed-in user at all (the
/// "reach the public dashboard without logging in" requirement, Step 8).
/// A protected endpoint called while signed out will instead come back as
/// a normal `401` from the backend, which `ErrorMapper` turns into an
/// `UnauthorizedException` - there is no separate "are you logged in"
/// check here, by design; the backend is the single source of truth for
/// what requires auth (Step 9: "Never rely on the UI mode as a security
/// mechanism" applies just as much to routing/UI-side auth checks).
class AuthInterceptor extends Interceptor {
  AuthInterceptor(this._tokenProvider);

  final TokenProvider _tokenProvider;

  @override
  Future<void> onRequest(RequestOptions options, RequestInterceptorHandler handler) async {
    final token = await _tokenProvider.getIdToken();
    if (token != null) {
      options.headers['Authorization'] = 'Bearer $token';
    }
    handler.next(options);
  }
}
