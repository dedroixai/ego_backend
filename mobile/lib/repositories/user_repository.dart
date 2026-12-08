import '../models/user.dart';
import '../services/api/user_api_service.dart';

/// Everything a widget/controller needs for the Inaivu `User` profile -
/// JSON-to-model mapping happens here, exactly once, so nothing above
/// this layer ever touches a raw `Map<String, dynamic>` from the network.
class UserRepository {
  UserRepository(this._userApiService);

  final UserApiService _userApiService;

  Future<User> getCurrentUser() async {
    final json = await _userApiService.getCurrentUser();
    return User.fromJson(json);
  }

  Future<User> updateCurrentUser({String? language, String? dob}) async {
    final json = await _userApiService.updateCurrentUser(language: language, dob: dob);
    return User.fromJson(json);
  }
}
