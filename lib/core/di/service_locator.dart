import 'package:get_it/get_it.dart';
import 'package:movex/core/l10n/locale_cubit.dart';
import 'package:movex/core/network/movex_local_server.dart';
import 'package:movex/core/services/background_transfer_service.dart';
import 'package:movex/core/services/device_identity_service.dart';
import 'package:movex/core/services/update_checker_service.dart';
import 'package:movex/core/theme/theme_cubit.dart';
import 'package:movex/features/app_manager/data/apk_manager_service.dart';
import 'package:movex/features/app_manager/data/apk_packer_service.dart';
import 'package:movex/features/app_manager/presentation/cubit/apps_cubit.dart';
import 'package:movex/features/discovery/data/udp_discovery_service.dart';
import 'package:movex/features/discovery/presentation/cubit/discovery_cubit.dart';
import 'package:movex/features/gallery/data/gallery_scanner_service.dart';
import 'package:movex/features/gallery/data/image_compressor_service.dart';
import 'package:movex/features/gallery/presentation/cubit/gallery_cubit.dart';
import 'package:movex/features/smart_inbox/data/smart_inbox_router.dart';
import 'package:movex/features/smart_inbox/presentation/cubit/inbox_cubit.dart';
import 'package:movex/features/transfer/data/lan_http_transport.dart';
import 'package:movex/features/transfer/presentation/cubit/transfer_cubit.dart';
import 'package:movex/features/trusted_devices/data/trusted_devices_repository.dart';
import 'package:movex/features/trusted_devices/presentation/cubit/trusted_devices_cubit.dart';
import 'package:movex/features/web_portal/data/portal_share_registry.dart';
import 'package:movex/features/web_portal/presentation/cubit/web_portal_cubit.dart';
import 'package:shared_preferences/shared_preferences.dart';

final sl = GetIt.instance;

/// Initializes all Movex services, repositories, and Cubits in GetIt.
Future<void> configureDependencies({
  SharedPreferences? sharedPreferencesOverride,
  String? portalHtmlOverride,
}) async {
  await sl.reset();

  final prefs =
      sharedPreferencesOverride ?? await SharedPreferences.getInstance();
  sl.registerSingleton<SharedPreferences>(prefs);

  final identity = DeviceIdentityService(prefs);
  await identity.init();
  sl.registerSingleton<DeviceIdentityService>(identity);

  sl.registerLazySingleton(() => BackgroundTransferService());
  sl.registerLazySingleton(() => TrustedDevicesRepository(sl()));
  sl.registerLazySingleton(() => SmartInboxRouter(sl()));
  sl.registerLazySingleton(() => PortalShareRegistry());
  sl.registerLazySingleton(() => ImageCompressorService());
  sl.registerLazySingleton(() => GalleryScannerService(sl(), sl()));
  sl.registerLazySingleton(() => ApkManagerService());
  sl.registerLazySingleton(() => UpdateCheckerService(sl(), sl()));
  sl.registerLazySingleton(() => ApkPackerService());
  sl.registerLazySingleton(() => UdpDiscoveryService(sl()));

  sl.registerLazySingleton(
    () => MovexLocalServer(
      identity: sl(),
      smartInbox: sl(),
      trustedDevices: sl(),
      portalShares: sl(),
      galleryScanner: sl(),
      imageCompressor: sl(),
      apkManager: sl(),
      apkPacker: sl(),
      portalHtmlOverride: portalHtmlOverride,
    ),
  );

  sl.registerLazySingleton(
    () => LanHttpTransport(
      identity: sl(),
      backgroundService: sl(),
    ),
  );

  // Cubits
  sl.registerFactory(() => LocaleCubit(sl()));
  sl.registerFactory(() => ThemeCubit(sl()));
  sl.registerLazySingleton(
    () => DiscoveryCubit(discovery: sl(), server: sl()),
  );
  sl.registerLazySingleton(
    () => TransferCubit(transport: sl(), server: sl(), prefs: sl()),
  );
  sl.registerLazySingleton(
    () => WebPortalCubit(server: sl(), registry: sl(), discovery: sl()),
  );
  sl.registerLazySingleton(() => TrustedDevicesCubit(sl()));
  sl.registerLazySingleton(
    () => InboxCubit(router: sl(), apkManager: sl()),
  );
  sl.registerLazySingleton(
    () => AppsCubit(
      apkManager: sl(),
      apkPacker: sl(),
      portalShares: sl(),
      smartInbox: sl(),
      transferCubit: sl(),
    ),
  );
  sl.registerLazySingleton(
    () => GalleryCubit(
      scanner: sl(),
      compressor: sl(),
      smartInbox: sl(),
      transferCubit: sl(),
      apkManager: sl(),
    ),
  );
}
