import 'package:auronix_app/features/auth/domain/models/user_role.dart';
import 'package:equatable/equatable.dart';

class UserProfile extends Equatable {
  const UserProfile({
    required this.nombre,
    required this.telefono,
    required this.email,
    required this.rol,
    this.avatarUrl,
  });

  final String nombre;
  final String telefono;
  final String email;
  final UserRole rol;
  final String? avatarUrl;

  @override
  List<Object?> get props => [nombre, telefono, email, rol, avatarUrl];
}
