import 'dart:async';

import 'package:auronix_app/core/core.dart';
import 'package:auronix_app/features/auth/domain/models/user_role.dart';
import 'package:auronix_app/features/client_profile/domain/entities/user_profile.dart';
import 'package:auronix_app/features/client_profile/domain/repositories/profile_repository.dart';
import 'package:auronix_app/features/client_profile/presentation/bloc/profile_bloc.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';

const original = UserProfile(
  nombre: 'Ana',
  telefono: '5551234',
  email: 'ana@example.test',
  rol: UserRole.pasajero,
  avatarUrl: 'https://example.test/avatar.png',
);

const updated = UserProfile(
  nombre: 'Ana María',
  telefono: '5555678',
  email: 'ana@example.test',
  rol: UserRole.pasajero,
  avatarUrl: 'https://example.test/avatar.png',
);

class _Repository implements ProfileRepository {
  Either<Failure, UserProfile> loadResult = const Right(original);
  Either<Failure, UserProfile> updateResult = const Right(updated);
  UserProfile? submitted;
  int updateCalls = 0;
  Completer<Either<Failure, UserProfile>>? pendingUpdate;

  @override
  Future<Either<Failure, UserProfile>> getProfile() async => loadResult;

  @override
  Future<Either<Failure, UserProfile>> updateProfile(UserProfile profile) {
    submitted = profile;
    updateCalls++;
    return pendingUpdate?.future ?? Future.value(updateResult);
  }
}

void main() {
  late _Repository repository;

  setUp(() => repository = _Repository());

  blocTest<ProfileBloc, ProfileState>(
    'T42-C3: carga el perfil autenticado',
    build: () => ProfileBloc(repository: repository),
    act: (bloc) => bloc.add(const LoadUserProfile()),
    expect: () => [const ProfileLoading(), const ProfileLoaded(original)],
  );

  blocTest<ProfileBloc, ProfileState>(
    'T42-C3: informa un error de carga inicial',
    setUp: () {
      repository.loadResult = const Left(NetworkFailure(message: 'Sin red.'));
    },
    build: () => ProfileBloc(repository: repository),
    act: (bloc) => bloc.add(const LoadUserProfile()),
    expect: () => [
      const ProfileLoading(),
      const ProfileError('Sin red.'),
    ],
  );

  blocTest<ProfileBloc, ProfileState>(
    'T42-C4: valida y confirma la actualización preservando identidad y rol',
    build: () => ProfileBloc(repository: repository),
    act: (bloc) {
      bloc.add(const LoadUserProfile());
      bloc.add(
        const UpdateUserProfile(nombre: 'Ana María', telefono: '5555678'),
      );
    },
    expect: () => [
      const ProfileLoading(),
      const ProfileLoaded(original),
      const ProfileUpdating(original),
      const ProfileUpdateSuccess(updated),
    ],
    verify: (_) {
      expect(repository.submitted, updated);
      expect(repository.updateCalls, 1);
    },
  );

  for (final failure in [
    const UnauthorizedAccessFailure(),
    const NetworkFailure(message: 'Sin conexión.'),
  ]) {
    blocTest<ProfileBloc, ProfileState>(
      'T42-C5: conserva el perfil ante ${failure.runtimeType}',
      setUp: () {
        repository.updateResult = Left(failure);
      },
      build: () => ProfileBloc(repository: repository),
      act: (bloc) {
        bloc.add(const LoadUserProfile());
        bloc.add(
          const UpdateUserProfile(nombre: 'Ana María', telefono: '5555678'),
        );
      },
      expect: () => [
        const ProfileLoading(),
        const ProfileLoaded(original),
        const ProfileUpdating(original),
        ProfileError(failure.message, profile: original),
      ],
    );
  }

  for (final invalid in [
    const UpdateUserProfile(nombre: '  ', telefono: '5551234'),
    const UpdateUserProfile(nombre: 'Ana', telefono: '  '),
  ]) {
    blocTest<ProfileBloc, ProfileState>(
      'T42-C4: rechaza campos obligatorios vacíos: ${invalid.props}',
      build: () => ProfileBloc(repository: repository),
      act: (bloc) {
        bloc.add(const LoadUserProfile());
        bloc.add(invalid);
      },
      expect: () => [
        const ProfileLoading(),
        const ProfileLoaded(original),
        const ProfileError(
          'El nombre y el teléfono son obligatorios.',
          profile: original,
        ),
      ],
      verify: (_) => expect(repository.updateCalls, 0),
    );
  }

  blocTest<ProfileBloc, ProfileState>(
    'no actualiza antes de cargar un perfil',
    build: () => ProfileBloc(repository: repository),
    act: (bloc) => bloc.add(
      const UpdateUserProfile(nombre: 'Ana', telefono: '5551234'),
    ),
    expect: () => [const ProfileError('Primero debes cargar el perfil.')],
    verify: (_) => expect(repository.updateCalls, 0),
  );

  blocTest<ProfileBloc, ProfileState>(
    'informa que la carga de avatar no está disponible',
    build: () => ProfileBloc(repository: repository),
    act: (bloc) {
      bloc.add(const LoadUserProfile());
      bloc.add(const ChangeAvatar('/imagen.png'));
    },
    expect: () => [
      const ProfileLoading(),
      const ProfileLoaded(original),
      const ProfileError(
        'La actualización de avatar aún no está disponible.',
        profile: original,
      ),
    ],
    verify: (_) => expect(repository.updateCalls, 0),
  );

  blocTest<ProfileBloc, ProfileState>(
    'conserva el último perfil cuando falla una recarga',
    build: () => ProfileBloc(repository: repository),
    act: (bloc) async {
      bloc.add(const LoadUserProfile());
      await bloc.stream.firstWhere((state) => state is ProfileLoaded);
      repository.loadResult = const Left(NetworkFailure(message: 'Sin red.'));
      bloc.add(const LoadUserProfile());
    },
    expect: () => [
      const ProfileLoading(),
      const ProfileLoaded(original),
      const ProfileLoading(),
      const ProfileError('Sin red.', profile: original),
    ],
  );

  blocTest<ProfileBloc, ProfileState>(
    'procesa eventos en orden mientras una actualización está pendiente',
    setUp: () {
      repository.pendingUpdate = Completer();
    },
    build: () => ProfileBloc(repository: repository),
    act: (bloc) async {
      bloc.add(const LoadUserProfile());
      bloc.add(
        const UpdateUserProfile(nombre: 'Ana María', telefono: '5555678'),
      );
      await bloc.stream.firstWhere((state) => state is ProfileUpdating);
      bloc.add(const ChangeAvatar('/imagen.png'));
      repository.pendingUpdate!.complete(const Right(updated));
    },
    expect: () => [
      const ProfileLoading(),
      const ProfileLoaded(original),
      const ProfileUpdating(original),
      const ProfileUpdateSuccess(updated),
      const ProfileError(
        'La actualización de avatar aún no está disponible.',
        profile: updated,
      ),
    ],
  );
}
