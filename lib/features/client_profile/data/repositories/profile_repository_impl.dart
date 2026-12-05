import 'package:auronix_app/app/network/history_profile_error_mapper.dart';
import 'package:auronix_app/core/core.dart';
import 'package:auronix_app/features/client_profile/data/datasources/profile_remote_data_source.dart';
import 'package:auronix_app/features/client_profile/domain/entities/user_profile.dart';
import 'package:auronix_app/features/client_profile/domain/repositories/profile_repository.dart';
import 'package:dartz/dartz.dart';
import 'package:dio/dio.dart';

class ProfileRepositoryImpl implements ProfileRepository {
  ProfileRepositoryImpl({required ProfileRemoteDataSource remote})
    : _remote = remote;

  final ProfileRemoteDataSource _remote;

  @override
  Future<Either<Failure, UserProfile>> getProfile() =>
      _execute(_remote.getProfile);

  @override
  Future<Either<Failure, UserProfile>> updateProfile(UserProfile profile) =>
      _execute(() => _remote.updateProfile(profile));

  Future<Either<Failure, UserProfile>> _execute(
    Future<UserProfile> Function() call,
  ) async {
    try {
      return Right(await call());
    } on DioException catch (error) {
      return Left(historyProfileError(error));
    } catch (_) {
      return const Left(
        UnexpectedFailure(message: 'Respuesta de perfil inválida.'),
      );
    }
  }
}
