import 'package:auronix_app/features/client_profile/domain/entities/user_profile.dart';
import 'package:auronix_app/features/client_profile/presentation/bloc/profile_bloc.dart';
import 'package:auronix_app/shared/atoms/buttons/app_button.dart';
import 'package:auronix_app/shared/atoms/inputs/input_default/app_text_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class EditProfileModal extends StatefulWidget {
  const EditProfileModal({required this.profile, super.key});

  final UserProfile profile;

  @override
  State<EditProfileModal> createState() => _EditProfileModalState();
}

class _EditProfileModalState extends State<EditProfileModal> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _phone;
  bool _submitted = false;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.profile.nombre);
    _phone = TextEditingController(text: widget.profile.telefono);
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  String? _validateName(String? value) =>
      value == null || value.trim().isEmpty ? 'Ingresa tu nombre' : null;

  String? _validatePhone(String? value) =>
      RegExp(
        r'^(?:\+[1-9][0-9]{6,14}|[0-9]{7,15})$',
      ).hasMatch(value?.trim() ?? '')
      ? null
      : 'Ingresa un teléfono válido';

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<ProfileBloc, ProfileState>(
      listener: (context, state) {
        if (_submitted && state is ProfileUpdateSuccess) {
          Navigator.of(context).pop();
        } else if (state is ProfileError) {
          _submitted = false;
        }
      },
      builder: (context, state) {
        final updating = _submitted || state is ProfileUpdating;
        final valid =
            _validateName(_name.text) == null &&
            _validatePhone(_phone.text) == null;
        // Se usa [Text] en lugar de [AppText] para el título y el mensaje de
        // error porque [AlertDialog] envuelve todo su contenido (título,
        // contenido y acciones) en un único [IntrinsicWidth], y el
        // RenderObject de [AppText] (basado en AutoSizeText) no soporta
        // cálculos de dimensiones intrínsecas.
        return PopScope(
          canPop: !updating,
          child: AlertDialog(
            title: Text(
              'Editar perfil',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            content: SingleChildScrollView(
              child: Form(
                key: _formKey,
                autovalidateMode: AutovalidateMode.always,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppTextField(
                      key: const Key('profile-name'),
                      controller: _name,
                      decoration: const InputDecoration(labelText: 'Nombre'),
                      obscureText: false,
                      hasShowHidePassword: false,
                      hasStrengthIndicator: false,
                      inputFormatters: const [],
                      enabled: !updating,
                      validator: _validateName,
                      onChanged: (_) => setState(() {}),
                    ),
                    AppTextField(
                      key: const Key('profile-phone'),
                      controller: _phone,
                      decoration: const InputDecoration(labelText: 'Teléfono'),
                      keyboardType: TextInputType.phone,
                      obscureText: false,
                      hasShowHidePassword: false,
                      hasStrengthIndicator: false,
                      inputFormatters: const [],
                      enabled: !updating,
                      validator: _validatePhone,
                      onChanged: (_) => setState(() {}),
                    ),
                    if (state is ProfileError)
                      Text(
                        state.message,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                  ],
                ),
              ),
            ),
            actions: [
              AppButton(
                label: 'Cancelar',
                variant: AppButtonVariant.outlined,
                onPressed: updating ? null : () => Navigator.of(context).pop(),
              ),
              AppButton(
                label: 'Guardar',
                isLoading: updating,
                onPressed: !valid || updating
                    ? null
                    : () {
                        if (!_formKey.currentState!.validate()) return;
                        setState(() => _submitted = true);
                        context.read<ProfileBloc>().add(
                          UpdateUserProfile(
                            nombre: _name.text.trim(),
                            telefono: _phone.text.trim(),
                          ),
                        );
                      },
              ),
            ],
          ),
        );
      },
    );
  }
}
