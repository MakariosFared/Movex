import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:movex/core/di/service_locator.dart';
import 'package:movex/core/l10n/app_strings.dart';
import 'package:movex/core/l10n/locale_cubit.dart';
import 'package:movex/core/theme/app_theme.dart';
import 'package:movex/core/theme/theme_cubit.dart';
import 'package:movex/features/app_manager/presentation/cubit/apps_cubit.dart';
import 'package:movex/features/discovery/presentation/cubit/discovery_cubit.dart';
import 'package:movex/features/gallery/presentation/cubit/gallery_cubit.dart';
import 'package:movex/features/shell/presentation/pages/movex_shell_page.dart';
import 'package:movex/features/smart_inbox/presentation/cubit/inbox_cubit.dart';
import 'package:movex/features/transfer/presentation/cubit/transfer_cubit.dart';
import 'package:movex/features/trusted_devices/presentation/cubit/trusted_devices_cubit.dart';
import 'package:movex/features/web_portal/presentation/cubit/web_portal_cubit.dart';

class MovexApp extends StatelessWidget {
  const MovexApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider<LocaleCubit>(create: (_) => sl<LocaleCubit>()),
        BlocProvider<ThemeCubit>(create: (_) => sl<ThemeCubit>()),
        BlocProvider<DiscoveryCubit>(create: (_) => sl<DiscoveryCubit>()),
        BlocProvider<TransferCubit>(create: (_) => sl<TransferCubit>()),
        BlocProvider<WebPortalCubit>(create: (_) => sl<WebPortalCubit>()),
        BlocProvider<TrustedDevicesCubit>(
          create: (_) => sl<TrustedDevicesCubit>(),
        ),
        BlocProvider<InboxCubit>(create: (_) => sl<InboxCubit>()),
        BlocProvider<AppsCubit>(create: (_) => sl<AppsCubit>()),
        BlocProvider<GalleryCubit>(create: (_) => sl<GalleryCubit>()),
      ],
      child: BlocBuilder<LocaleCubit, AppLocale>(
        builder: (context, locale) {
          return BlocBuilder<ThemeCubit, ThemeMode>(
            builder: (context, themeMode) {
              return MaterialApp(
                title: 'Movex',
                debugShowCheckedModeBanner: false,
                theme: AppTheme.lightTheme(),
                darkTheme: AppTheme.darkTheme(),
                themeMode: themeMode,
                locale: Locale(locale.name),
                builder: (context, child) {
                  return Directionality(
                    textDirection: locale == AppLocale.ar
                        ? TextDirection.rtl
                        : TextDirection.ltr,
                    child: child ?? const SizedBox.shrink(),
                  );
                },
                home: const MovexShellPage(),
              );
            },
          );
        },
      ),
    );
  }
}
