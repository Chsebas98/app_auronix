/// Cooperativa del conductor autenticado (T31-C3, T34-C4: nombre).
///
/// GAP DE BACKEND (misma categoria que [VehicleInfo], ver memoria del
/// proyecto): no existe ningun contrato que expone la cooperativaId del
/// conductor autenticado al cliente — el JWT solo lleva `sub`/`roles`
/// (`JwtService.generateAccessToken`), `AuthenticationCredentials` no
/// tiene el campo, y no hay endpoint de perfil/login que la devuelva.
/// Ademas, `TripPersistenceAdapter.toEntity` (micro-auronix) graba
/// `cooperativaId=1L` fijo en todo viaje nuevo, asi que hoy no existe
/// segmentacion real por cooperativa en los datos del backend.
///
/// Mientras el backend no agregue ese contrato, [DriverCooperativeInfo.placeholder]
/// devuelve un id fijo para que el filtrado client-side (T31-C3) sea
/// real y comprobable. Cuando el backend lo agregue, reemplazar por el
/// valor real de la sesion/perfil del conductor.
class DriverCooperativeInfo {
  final int cooperativaId;
  final String nombre;

  const DriverCooperativeInfo({
    required this.cooperativaId,
    required this.nombre,
  });

  factory DriverCooperativeInfo.placeholder() =>
      const DriverCooperativeInfo(
        cooperativaId: 1,
        nombre: 'Cooperativa Demo',
      );
}
