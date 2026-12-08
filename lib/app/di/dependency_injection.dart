import 'package:auronix_app/app/core/bloc/bloc.dart';
import 'package:auronix_app/app/core/bloc/dialog-cubit/dialog_cubit.dart';
import 'package:auronix_app/app/core/network/dio_client.dart';
import 'package:auronix_app/app/core/network/interceptors/auth_interceptor.dart';
import 'package:auronix_app/app/core/network/interceptors/idempotency_interceptor.dart';
import 'package:auronix_app/app/core/network/secure_storage_service.dart';
import 'package:auronix_app/app/database/app_database.dart';
import 'package:auronix_app/app/database/auth_local_db_datasource.dart';
import 'package:auronix_app/app/database/db_constants.dart';
import 'package:auronix_app/app/environments/environment.dart';
import 'package:auronix_app/app/environments/flavors/env_base_config.dart';
import 'package:auronix_app/app/network/connectivity_bloc.dart';
import 'package:auronix_app/app/network/crash_reporting_service.dart';
import 'package:auronix_app/app/network/websocket_manager.dart';
import 'package:auronix_app/features/auth/auth.dart';
import 'package:auronix_app/features/auth/data/datasources/auth_local_services.dart';
import 'package:auronix_app/features/client/data/datasources/remote/client_profile_remote_datasource.dart';
import 'package:auronix_app/features/client_profile/data/datasources/profile_remote_data_source.dart';
import 'package:auronix_app/features/client_profile/data/repositories/profile_repository_impl.dart';
import 'package:auronix_app/features/client_profile/domain/repositories/profile_repository.dart';
import 'package:auronix_app/features/client_profile/presentation/bloc/profile_bloc.dart';
import 'package:auronix_app/features/home/data/datasources/directions_remote_data_source.dart';
import 'package:auronix_app/features/home/data/datasources/places_remote_data_source.dart';
import 'package:auronix_app/features/home/data/repositories/directions_repository_impl.dart';
import 'package:auronix_app/features/home/data/repositories/places_repository_impl.dart';
import 'package:auronix_app/features/home/domain/repositories/directions_repository.dart';
import 'package:auronix_app/features/home/domain/repositories/places_repository.dart';
import 'package:auronix_app/features/home/presentation/bloc/location_search_bloc.dart';
import 'package:auronix_app/features/trips/data/datasources/remote/places_service.dart';
import 'package:auronix_app/features/client/presentation/bloc/client_profile_bloc.dart';
import 'package:auronix_app/features/client/data/repositories/client_profile_repository_impl.dart';
import 'package:auronix_app/features/client/domain/repositories/client_profile_repository.dart';
import 'package:auronix_app/features/client/domain/usecases/get_client_profile_usecase.dart';
import 'package:auronix_app/features/client/domain/usecases/update_client_profile_usecase.dart';
import 'package:auronix_app/features/features.dart';
import 'package:auronix_app/features/home/data/datasources/remote/home_driver_remote_datasource.dart';
import 'package:auronix_app/features/home/data/repository/home_repository_impl.dart';
import 'package:auronix_app/features/home/domain/repository/home_repository.dart';
import 'package:auronix_app/features/home/domain/usecases/get_driver_home_usecase.dart';
import 'package:auronix_app/features/home/presentation/bloc/client-bloc/home_client_bloc.dart';
import 'package:auronix_app/features/home/presentation/bloc/driver-bloc/home_driver_bloc.dart';
import 'package:auronix_app/features/trips/data/datasources/remote/client_trip_remote_datasource.dart';
import 'package:auronix_app/features/trips/data/datasources/trip_history_remote_data_source.dart';
import 'package:auronix_app/features/trips/data/datasources/remote/driver_trip_remote_datasource.dart';
import 'package:auronix_app/features/trips/data/datasources/socket/client_position_listener.dart';
import 'package:auronix_app/features/trips/data/datasources/socket/driver_position_sender.dart';
import 'package:auronix_app/features/trips/data/datasources/socket/driver_trip_socket.dart';
import 'package:auronix_app/features/trips/data/datasources/socket/trip_status_socket.dart';
import 'package:auronix_app/features/trips/data/repository/trip_repository_impl.dart';
import 'package:auronix_app/features/trips/data/repositories/trip_history_repository_impl.dart';
import 'package:auronix_app/features/trips/domain/repositories/trip_history_repository.dart';
import 'package:auronix_app/features/trips/domain/repository/trip_repository.dart';
import 'package:auronix_app/features/trips/domain/usecases/client/cancel_trip_usecase.dart';
import 'package:auronix_app/features/trips/domain/usecases/client/get_trip_status_usecase.dart';
import 'package:auronix_app/features/trips/domain/usecases/client/rate_driver_usecase.dart';
import 'package:auronix_app/features/trips/domain/usecases/client/request_trip_usecase.dart';
import 'package:auronix_app/features/trips/domain/usecases/driver/accept_trip_usecase.dart';
import 'package:auronix_app/features/trips/domain/usecases/driver/reject_trip_usecase.dart';
import 'package:auronix_app/features/trips/domain/usecases/driver/complete_trip_usecase.dart';
import 'package:auronix_app/features/trips/domain/usecases/driver/get_available_trips_usecase.dart';
import 'package:auronix_app/features/trips/domain/usecases/driver/rate_passenger_usecase.dart';
import 'package:auronix_app/features/trips/domain/usecases/driver/start_trip_usecase.dart';
import 'package:auronix_app/features/trips/presentation/bloc/client-bloc/client_trip_bloc.dart';
import 'package:auronix_app/features/trips/presentation/bloc/driver-bloc/driver_trip_bloc.dart';
import 'package:auronix_app/features/trips/presentation/bloc/trip_history_bloc.dart';
import 'package:auronix_app/shared/blocs/modals/modal_temp_cubit.dart';
import 'package:auronix_app/shared/templates/appbar/bottom-appbar/cubit/bottom_nav_cubit.dart';
import 'package:dio/dio.dart';
import 'package:dio_cache_interceptor/dio_cache_interceptor.dart';
import 'package:get_it/get_it.dart';
import 'package:rx_shared_preferences/rx_shared_preferences.dart';

final sl = GetIt.instance;

/// T2-C7: EnvironmentConfig debe poder resolverse vía GetIt, no solo vía el singleton manual
/// Environment() que ya usan otros puntos del código. Separado de initDependencies() para poder
/// probarlo sin levantar el resto del árbol de dependencias (Dio, sockets, Hive, etc.).
void registerEnvironmentConfig(GetIt getIt) {
  if (!getIt.isRegistered<EnvBaseConfig>()) {
    getIt.registerLazySingleton<EnvBaseConfig>(() => Environment().config!);
  }
}

Future<void> initDependencies() async {
  // ── 0. Configuración de ambiente ─────────────────────────────────────────
  registerEnvironmentConfig(sl);
  sl.registerLazySingleton<SecureStorageService>(
    () => SecureStorageServiceImpl(),
  );

  // ── 1. Globales ───────────────────────────────────────────────────────────

  sl.registerFactory<GlobalCubit>(() => GlobalCubit());
  sl.registerLazySingleton<ThemeCubit>(() => ThemeCubit());
  sl.registerFactory<AppLifeCycleCubit>(() => AppLifeCycleCubit());
  sl.registerFactory<PermissionCubit>(() => PermissionCubit());
  sl.registerLazySingleton<Environment>(() => Environment());

  sl.registerLazySingleton<RxSharedPreferences>(
    () => RxSharedPreferences.getInstance(),
  );

  sl.registerLazySingleton<DialogCubit>(() => DialogCubit());
  sl.registerLazySingleton<CrashReportingService>(
    () => CrashReportingService(dialogCubit: sl<DialogCubit>()),
  );
  sl<CrashReportingService>().initialize();

  sl.registerLazySingleton<CacheOptions>(
    () => CacheOptions(
      store: MemCacheStore(),
      policy: CachePolicy.request,
      hitCacheOnErrorCodes: [401, 403],
      priority: CachePriority.normal,
      maxStale: const Duration(days: 1),
      allowPostMethod: true,
    ),
  );

  // ── 2. Base de datos ──────────────────────────────────────────────────────

  sl.registerLazySingleton<AppDatabase>(() => AppDatabase.instance);

  sl.registerLazySingleton<AuthLocalDbDataSource>(
    () => AuthLocalDbDataSource(
      sl<AppDatabase>(),
      userType: DbConstants.userTypeClient,
    ),
    instanceName: DbConstants.userTypeClient,
  );

  sl.registerLazySingleton<AuthLocalDbDataSource>(
    () => AuthLocalDbDataSource(
      sl<AppDatabase>(),
      userType: DbConstants.userTypeDriver,
    ),
    instanceName: DbConstants.userTypeDriver,
  );

  // ── 3. Red ────────────────────────────────────────────────────────────────

  final dioBasic = await DioClient.getInstance(
    enableSSLPinning: false,
    connectTimeout: const Duration(seconds: 30),
    receiveTimeout: const Duration(seconds: 30),
  );

  final authRemote = AuthRemoteDatasource(dio: dioBasic);
  sl.registerLazySingleton<AuthRemoteDatasource>(() => authRemote);

  dioBasic.interceptors.insert(
    2,
    AuthInterceptor(
      db: sl<AppDatabase>(),
      dio: dioBasic,
      authRemote: authRemote,
      sessionBloc: () => sl<SessionBloc>(),
    ),
  );
  dioBasic.interceptors.add(IdempotencyInterceptor());

  sl.registerLazySingleton<Dio>(() => dioBasic);

  // ── 4. Auth — datasources locales ────────────────────────────────────────

  sl.registerLazySingleton<AuthLocalServices>(
    () => AuthLocalServices(sl<RxSharedPreferences>()),
  );

  // ── 5. Auth — repository ──────────────────────────────────────────────────

  sl.registerLazySingleton<AuthUnifiedRepository>(
    () => AuthRepositoryUnifiedImpl(
      remote: sl<AuthRemoteDatasource>(),
      clientDb: sl<AuthLocalDbDataSource>(
        instanceName: DbConstants.userTypeClient,
      ),
      driverDb: sl<AuthLocalDbDataSource>(
        instanceName: DbConstants.userTypeDriver,
      ),
      local: sl<AuthLocalServices>(),
      prefs: sl<RxSharedPreferences>(),
      secureStorage: sl<SecureStorageService>(),
    ),
  );

  // ── 6. Auth — blocs ───────────────────────────────────────────────────────

  sl.registerLazySingleton<SessionBloc>(
    () => SessionBloc(
      sl<AuthUnifiedRepository>(),
      sl<RxSharedPreferences>(),
      secureStorage: sl<SecureStorageService>(),
    ),
  );

  sl.registerFactory<AuthUnifiedBloc>(
    () => AuthUnifiedBloc(
      repository: sl<AuthUnifiedRepository>(),
      prefs: sl<RxSharedPreferences>(),
    ),
  );

  sl.registerFactory<AuthFormCubit>(
    () => AuthFormCubit(prefs: sl<RxSharedPreferences>()),
  );

  // ── 7. Home — datasource + repository + usecases ─────────────────────────

  sl.registerLazySingleton<HomeDriverRemoteDatasource>(
    () => HomeDriverRemoteDatasource(dio: sl<Dio>()),
  );

  sl.registerLazySingleton<HomeRepository>(
    () => HomeRepositoryImpl(remote: sl<HomeDriverRemoteDatasource>()),
  );

  sl.registerLazySingleton<GetDriverHomeUseCase>(
    () => GetDriverHomeUseCase(sl<HomeRepository>()),
  );

  // ── 8. Home — blocs ───────────────────────────────────────────────────────

  sl.registerFactory<HomeClientBloc>(() => HomeClientBloc());

  sl.registerFactory<HomeDriverBloc>(
    () => HomeDriverBloc(
      getDriverHome: sl<GetDriverHomeUseCase>(),
      remote: sl<HomeDriverRemoteDatasource>(),
    ),
  );

  // ── 9. Trips — datasources + repositorio + usecases ──────────────────────

  sl.registerLazySingleton<PlacesService>(
    () => PlacesService(apiKey: Environment().config!.googleMapsApiKey),
  );

  // T17: nueva capa Clean Architecture para autocompletado/detalle de
  // lugares, adaptando PlacesService (no un datasource paralelo).
  sl.registerLazySingleton<PlacesRemoteDataSource>(
    () => PlacesRemoteDataSource(sl<PlacesService>()),
  );

  sl.registerLazySingleton<PlacesRepository>(
    () => PlacesRepositoryImpl(sl<PlacesRemoteDataSource>()),
  );

  // T18: idem para rutas/tarifa estimada, misma adaptacion de PlacesService.
  sl.registerLazySingleton<DirectionsRemoteDataSource>(
    () => DirectionsRemoteDataSource(sl<PlacesService>()),
  );

  sl.registerLazySingleton<DirectionsRepository>(
    () => DirectionsRepositoryImpl(sl<DirectionsRemoteDataSource>()),
  );

  // T19: orquesta busqueda/seleccion de origen-destino sobre ambos repos.
  sl.registerFactory<LocationSearchBloc>(
    () => LocationSearchBloc(
      placesRepository: sl<PlacesRepository>(),
      directionsRepository: sl<DirectionsRepository>(),
    ),
  );

  sl.registerLazySingleton<ClientTripRemoteDatasource>(
    () => ClientTripRemoteDatasource(dio: sl<Dio>()),
  );

  sl.registerLazySingleton<DriverTripRemoteDatasource>(
    () => DriverTripRemoteDatasource(dio: sl<Dio>()),
  );

  sl.registerLazySingleton<TripHistoryRemoteDataSource>(
    () => TripHistoryRemoteDataSource(dio: sl<Dio>()),
  );
  sl.registerLazySingleton<TripHistoryRepository>(
    () => TripHistoryRepositoryImpl(remote: sl<TripHistoryRemoteDataSource>()),
  );
  sl.registerLazySingleton<ProfileRemoteDataSource>(
    () => ProfileRemoteDataSource(dio: sl<Dio>()),
  );
  sl.registerLazySingleton<ProfileRepository>(
    () => ProfileRepositoryImpl(remote: sl<ProfileRemoteDataSource>()),
  );
  sl.registerFactory<ProfileBloc>(
    () => ProfileBloc(repository: sl<ProfileRepository>()),
  );

  // WebSocket URL derivada de apiBaseUrl (T2-C6: wss:// obligatorio en
  // desarrollo/producción, antes siempre caía en ws:// sin cifrar).
  final wsBaseUrl = deriveWsBaseUrl(Environment().config!.apiBaseUrl);

  sl.registerFactory<DriverTripSocket>(
    () => DriverTripSocket(serverUrl: wsBaseUrl),
  );

  sl.registerFactory<TripStatusSocket>(
    () => TripStatusSocket(serverUrl: wsBaseUrl),
  );

  // WebSocketManager es singleton: una sola sesion STOMP (T7) compartida por
  // quien envia posicion (conductor) y quien la escucha (cliente).
  sl.registerLazySingleton<WebSocketManager>(
    () => WebSocketManager(wsBaseUrl: wsBaseUrl),
  );
  sl.registerLazySingleton<ConnectivityBloc>(
    () => ConnectivityBloc(webSocketManager: sl<WebSocketManager>()),
  );

  sl.registerFactory<DriverPositionSender>(
    () => DriverPositionSender(wsManager: sl<WebSocketManager>()),
  );

  sl.registerFactory<ClientPositionListener>(
    () => ClientPositionListener(wsManager: sl<WebSocketManager>()),
  );

  sl.registerLazySingleton<TripRepository>(
    () => TripRepositoryImpl(
      clientRemote: sl<ClientTripRemoteDatasource>(),
      driverRemote: sl<DriverTripRemoteDatasource>(),
    ),
  );

  sl.registerLazySingleton<RequestTripUseCase>(
    () => RequestTripUseCase(sl<TripRepository>()),
  );
  sl.registerLazySingleton<GetTripStatusUseCase>(
    () => GetTripStatusUseCase(sl<TripRepository>()),
  );
  sl.registerLazySingleton<CancelTripUseCase>(
    () => CancelTripUseCase(sl<TripRepository>()),
  );
  sl.registerLazySingleton<RateDriverUseCase>(
    () => RateDriverUseCase(sl<TripRepository>()),
  );
  sl.registerLazySingleton<GetAvailableTripsUseCase>(
    () => GetAvailableTripsUseCase(sl<TripRepository>()),
  );
  sl.registerLazySingleton<AcceptTripUseCase>(
    () => AcceptTripUseCase(sl<TripRepository>()),
  );
  sl.registerLazySingleton<RejectTripUseCase>(
    () => RejectTripUseCase(sl<TripRepository>()),
  );
  sl.registerLazySingleton<StartTripUseCase>(
    () => StartTripUseCase(sl<TripRepository>()),
  );
  sl.registerLazySingleton<CompleteTripUseCase>(
    () => CompleteTripUseCase(sl<TripRepository>()),
  );
  sl.registerLazySingleton<RatePassengerUseCase>(
    () => RatePassengerUseCase(sl<TripRepository>()),
  );

  // ── 10. Trips — blocs ─────────────────────────────────────────────────────

  sl.registerFactory<TripHistoryBloc>(
    () => TripHistoryBloc(repository: sl<TripHistoryRepository>()),
  );

  sl.registerLazySingleton<DriverTripBloc>(
    () => DriverTripBloc(
      getAvailableTrips: sl<GetAvailableTripsUseCase>(),
      acceptTrip: sl<AcceptTripUseCase>(),
      rejectTrip: sl<RejectTripUseCase>(),
      startTrip: sl<StartTripUseCase>(),
      completeTrip: sl<CompleteTripUseCase>(),
      ratePassenger: sl<RatePassengerUseCase>(),
      socket: sl<DriverTripSocket>(),
      positionSender: sl<DriverPositionSender>(),
    ),
  );

  sl.registerLazySingleton<ClientTripBloc>(
    () => ClientTripBloc(
      requestTrip: sl<RequestTripUseCase>(),
      cancelTrip: sl<CancelTripUseCase>(),
      rateDriver: sl<RateDriverUseCase>(),
      socket: sl<TripStatusSocket>(),
      positionListener: sl<ClientPositionListener>(),
    ),
  );

  // ── 11. Perfil cliente — datasource + repository + usecases ──────────────

  sl.registerLazySingleton<ClientProfileRemoteDatasource>(
    () => ClientProfileRemoteDatasource(dio: sl<Dio>()),
  );

  sl.registerLazySingleton<ClientProfileRepository>(
    () => ClientProfileRepositoryImpl(
      remote: sl<ClientProfileRemoteDatasource>(),
    ),
  );

  sl.registerLazySingleton<GetClientProfileUseCase>(
    () => GetClientProfileUseCase(sl<ClientProfileRepository>()),
  );

  sl.registerLazySingleton<UpdateClientProfileUseCase>(
    () => UpdateClientProfileUseCase(sl<ClientProfileRepository>()),
  );

  sl.registerFactory<ClientProfileBloc>(
    () => ClientProfileBloc(
      getProfile: sl<GetClientProfileUseCase>(),
      updateProfile: sl<UpdateClientProfileUseCase>(),
    ),
  );

  // ── 12. Globales de navegación y modales ──────────────────────────────────

  sl.registerLazySingleton<BottomNavCubit>(() => BottomNavCubit());
  sl.registerFactory<ModalTempCubit>(() => ModalTempCubit());
}
