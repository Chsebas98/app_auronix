import 'package:auronix_app/core/core.dart';
import 'package:auronix_app/features/auth/domain/models/user_role.dart';
import 'package:auronix_app/features/client_profile/domain/entities/user_profile.dart';
import 'package:auronix_app/features/client_profile/domain/repositories/profile_repository.dart';
import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';

class _ProfileRepository implements ProfileRepository {
  @override
  Future<Either<Failure, UserProfile>> getProfile() async =>
      const Right(
        UserProfile(
          nombre: 'Ana Pérez',
          telefono: '+525500000000',
          email: 'ana@example.com',
          rol: UserRole.pasajero,
        ),
      );

  @override
  Future<Either<Failure, UserProfile>> updateProfile(UserProfile profile) async =>
      Right(profile);
}

void main() {
  test('T39-C4: contrato de perfil devuelve una entidad de dominio', () async {
    final result = await _ProfileRepository().getProfile();

    expect(result.isRight(), isTrue);
  });

  group('T39-C5: perfil mínimo de usuario', () {
    test('T39-C5: construye y compara perfiles con rol reutilizado', () {
      const profile = UserProfile(
        nombre: 'Ana Pérez',
        telefono: '+525500000000',
        email: 'ana@example.com',
        rol: UserRole.pasajero,
        avatarUrl: null,
      );
      const sameProfile = UserProfile(
        nombre: 'Ana Pérez',
        telefono: '+525500000000',
        email: 'ana@example.com',
        rol: UserRole.pasajero,
      );

      expect(profile.rol, UserRole.pasajero);
      expect(profile, sameProfile);
      expect(profile.avatarUrl, isNull);
    });

    test(
      'T39-C5: solo expone los campos necesarios para mostrar el perfil',
      () {
        const profile = UserProfile(
          nombre: 'Ana Pérez',
          telefono: '+525500000000',
          email: 'ana@example.com',
          rol: UserRole.pasajero,
          avatarUrl: 'https://example.com/avatar.png',
        );

        expect(profile.props, [
          'Ana Pérez',
          '+525500000000',
          'ana@example.com',
          UserRole.pasajero,
          'https://example.com/avatar.png',
        ]);
        expect(profile.toString(), isNot(contains('password')));
        expect(profile.toString(), isNot(contains('token')));
      },
    );
  });
}
