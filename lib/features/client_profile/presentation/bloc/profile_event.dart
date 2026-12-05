part of 'profile_bloc.dart';

sealed class ProfileEvent extends Equatable {
  const ProfileEvent();

  @override
  List<Object?> get props => [];
}

final class LoadUserProfile extends ProfileEvent {
  const LoadUserProfile();
}

final class UpdateUserProfile extends ProfileEvent {
  const UpdateUserProfile({required this.nombre, required this.telefono});

  final String nombre;
  final String telefono;

  @override
  List<Object?> get props => [nombre, telefono];
}

final class ChangeAvatar extends ProfileEvent {
  const ChangeAvatar(this.imagePath);

  final String imagePath;

  @override
  List<Object?> get props => [imagePath];
}
