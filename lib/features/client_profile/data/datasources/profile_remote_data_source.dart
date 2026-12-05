import 'package:auronix_app/app/network/api_v1_url.dart';
import 'package:auronix_app/app/core/network/types/request_extras.dart';
import 'package:auronix_app/features/auth/domain/models/user_role.dart';
import 'package:auronix_app/features/client_profile/domain/entities/user_profile.dart';
import 'package:dio/dio.dart';

class ProfileRemoteDataSource {
  ProfileRemoteDataSource({required Dio dio}) : _dio = dio;

  final Dio _dio;
  String get _baseUrl => apiV1BaseUrl;

  Future<UserProfile> getProfile() async {
    // Pendiente en micro-auronix: GET /users/me.
    final response = await _dio.get(
      '$_baseUrl/users/me',
      options: Options(extra: {RequestExtras.privateUserData: true}),
    );
    return _profile(response.data);
  }

  Future<UserProfile> updateProfile(UserProfile profile) async {
    // Pendiente en micro-auronix: PUT /users/me.
    final response = await _dio.put(
      '$_baseUrl/users/me',
      options: Options(extra: {RequestExtras.privateUserData: true}),
      data: {
        'nombre': profile.nombre,
        'telefono': profile.telefono,
        'email': profile.email,
        'avatarUrl': profile.avatarUrl,
      },
    );
    return _profile(response.data);
  }

  UserProfile _profile(dynamic body) {
    final json = body as Map<String, dynamic>;
    final data = (json['result'] ?? json) as Map<String, dynamic>;
    return UserProfile(
      nombre: data['nombre'] as String,
      telefono: data['telefono'] as String,
      email: data['email'] as String,
      rol: UserRole.fromBackendValue(data['rol'] as String),
      avatarUrl: data['avatarUrl'] as String?,
    );
  }
}
