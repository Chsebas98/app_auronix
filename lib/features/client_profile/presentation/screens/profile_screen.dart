import 'package:auronix_app/app/core/bloc/session-bloc/session_bloc.dart';
import 'package:auronix_app/app/di/dependency_injection.dart';
import 'package:auronix_app/features/auth/domain/models/user_role.dart';
import 'package:auronix_app/features/client_profile/domain/entities/user_profile.dart';
import 'package:auronix_app/features/client_profile/presentation/bloc/profile_bloc.dart';
import 'package:auronix_app/features/client_profile/presentation/widgets/edit_profile_modal.dart';
import 'package:auronix_app/shared/atoms/buttons/app_button.dart';
import 'package:auronix_app/shared/atoms/text/app_text.dart';
import 'package:auronix_app/shared/molecules/avatar/app_editable_avatar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => sl<ProfileBloc>()..add(const LoadUserProfile()),
      child: const _ProfileView(),
    );
  }
}

class _ProfileView extends StatelessWidget {
  const _ProfileView();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const AppText('Mi perfil')),
      body: SafeArea(
        child: BlocBuilder<ProfileBloc, ProfileState>(
          builder: (context, state) {
            final profile = switch (state) {
              ProfileLoaded(:final profile) => profile,
              ProfileUpdating(:final profile) => profile,
              ProfileUpdateSuccess(:final profile) => profile,
              ProfileError(:final profile) => profile,
              _ => null,
            };
            if (profile == null) {
              if (state is ProfileError) {
                return Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppText(state.message),
                      AppButton(
                        label: 'Reintentar',
                        onPressed: () => context.read<ProfileBloc>().add(
                          const LoadUserProfile(),
                        ),
                      ),
                    ],
                  ),
                );
              }
              return const Center(child: CircularProgressIndicator());
            }
            return _profileContent(context, profile, state);
          },
        ),
      ),
    );
  }

  Widget _profileContent(
    BuildContext context,
    UserProfile profile,
    ProfileState state,
  ) {
    final avatar = profile.avatarUrl;
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Center(
          child: AppEditableAvatar(
            showEdit: false,
            image: avatar == null || avatar.isEmpty
                ? null
                : NetworkImage(avatar),
          ),
        ),
        const SizedBox(height: 16),
        Center(
          child: AppText(profile.nombre, variant: AppTextVariant.titleLarge),
        ),
        const SizedBox(height: 24),
        ListTile(
          title: const AppText('Correo'),
          subtitle: AppText(profile.email),
          trailing: const AppText('Solo lectura'),
        ),
        ListTile(
          title: const AppText('Teléfono'),
          subtitle: AppText(profile.telefono),
          trailing: const Icon(Icons.edit),
          onTap: state is ProfileUpdating
              ? null
              : () => _edit(context, profile),
        ),
        ListTile(
          title: const AppText('Rol'),
          subtitle: AppText(
            profile.rol == UserRole.pasajero ? 'Pasajero' : 'Conductor',
          ),
          trailing: const AppText('Solo lectura'),
        ),
        if (state is ProfileError) AppText(state.message),
        const SizedBox(height: 16),
        AppButton(
          label: 'Editar perfil',
          onPressed: state is ProfileUpdating
              ? null
              : () => _edit(context, profile),
        ),
        const SizedBox(height: 12),
        AppButton(
          label: 'Cerrar sesión',
          variant: AppButtonVariant.outlined,
          onPressed: () => context.read<SessionBloc>().add(LoggoutUserEvent()),
        ),
      ],
    );
  }

  void _edit(BuildContext context, UserProfile profile) {
    final bloc = context.read<ProfileBloc>();
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => BlocProvider.value(
        value: bloc,
        child: EditProfileModal(profile: profile),
      ),
    );
  }
}
