import 'package:auronix_app/core/core.dart';
import 'package:auronix_app/features/client_profile/domain/entities/user_profile.dart';
import 'package:dartz/dartz.dart';

abstract class ProfileRepository {
  Future<Either<Failure, UserProfile>> getProfile();

  Future<Either<Failure, UserProfile>> updateProfile(UserProfile profile);
}
