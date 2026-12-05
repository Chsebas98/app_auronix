import 'package:auronix_app/features/client_profile/domain/entities/user_profile.dart';
import 'package:auronix_app/features/client_profile/domain/repositories/profile_repository.dart';
import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';

part 'profile_event.dart';
part 'profile_state.dart';

class ProfileBloc extends Bloc<ProfileEvent, ProfileState> {
  ProfileBloc({required ProfileRepository repository})
    : _repository = repository,
      super(const ProfileInitial()) {
    on<ProfileEvent>(
      _onEvent,
      transformer: (events, mapper) => events.asyncExpand(mapper),
    );
  }

  final ProfileRepository _repository;
  UserProfile? _profile;

  Future<void> _onEvent(ProfileEvent event, Emitter<ProfileState> emit) async {
    switch (event) {
      case LoadUserProfile():
        emit(const ProfileLoading());
        final loadResult = await _repository.getProfile();
        loadResult.fold(
          (failure) => emit(ProfileError(failure.message, profile: _profile)),
          (profile) {
            _profile = profile;
            emit(ProfileLoaded(profile));
          },
        );
      case UpdateUserProfile():
        final previous = _profile;
        if (previous == null) {
          emit(const ProfileError('Primero debes cargar el perfil.'));
          return;
        }
        if (event.nombre.trim().isEmpty || event.telefono.trim().isEmpty) {
          emit(
            ProfileError(
              'El nombre y el teléfono son obligatorios.',
              profile: previous,
            ),
          );
          return;
        }
        final updated = UserProfile(
          nombre: event.nombre,
          telefono: event.telefono,
          email: previous.email,
          rol: previous.rol,
          avatarUrl: previous.avatarUrl,
        );
        emit(ProfileUpdating(previous));
        final updateResult = await _repository.updateProfile(updated);
        updateResult.fold(
          (failure) => emit(ProfileError(failure.message, profile: previous)),
          (profile) {
            _profile = profile;
            emit(ProfileUpdateSuccess(profile));
          },
        );
      case ChangeAvatar():
        // El repositorio todavía no permite subir imágenes de avatar.
        emit(
          ProfileError(
            'La actualización de avatar aún no está disponible.',
            profile: _profile,
          ),
        );
    }
  }
}
