import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:movex/app.dart';
import 'package:movex/core/di/service_locator.dart';
import 'package:movex/core/l10n/app_strings.dart';
import 'package:movex/core/l10n/locale_cubit.dart';
import 'package:movex/core/network/movex_local_server.dart';
import 'package:movex/core/widgets/hero_heading.dart';
import 'package:movex/core/widgets/movex_logo.dart';
import 'package:movex/features/discovery/data/udp_discovery_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  Future<void> pumpAppAtSize(
    WidgetTester tester, {
    required Size size,
    required AppLocale locale,
  }) async {
    SharedPreferences.setMockInitialValues({'movex_locale': locale.name});
    await configureDependencies(
      portalHtmlOverride: '<html><body>Movex Portal</body></html>',
    );
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      await sl<UdpDiscoveryService>().dispose();
      await sl<MovexLocalServer>().dispose();
      await sl.reset();
    });

    await tester.pumpWidget(const MovexApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(tester.takeException(), isNull);
  }

  testWidgets('renders redesigned 4-tab MovexApp in Arabic RTL at mobile size', (
    tester,
  ) async {
    await pumpAppAtSize(
      tester,
      size: const Size(375, 812),
      locale: AppLocale.ar,
    );

    const strings = AppStrings(AppLocale.ar);
    expect(find.byType(HeroHeading), findsWidgets);
    expect(find.text(strings.navSend), findsWidgets);
    expect(find.text(strings.navPortal), findsWidgets);
    expect(find.text(strings.navLibrary), findsWidgets);
    expect(find.text(strings.navInbox), findsWidgets);

    // Switch through all 4 tabs and verify zero layout/overflow errors
    for (final tab in [strings.navPortal, strings.navLibrary, strings.navInbox]) {
      await tester.tap(find.text(tab).last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('renders redesigned MovexApp in English LTR at desktop size', (
    tester,
  ) async {
    await pumpAppAtSize(
      tester,
      size: const Size(1280, 800),
      locale: AppLocale.en,
    );

    const strings = AppStrings(AppLocale.en);
    expect(find.byType(MovexLogo), findsOneWidget);
    expect(find.byType(HeroHeading), findsWidgets);
    expect(find.text(strings.navSend), findsWidgets);
    expect(find.text(strings.navPortal), findsWidgets);
    expect(find.text(strings.navLibrary), findsWidgets);
    expect(find.text(strings.navInbox), findsWidgets);
    expect(sl<LocaleCubit>().state, AppLocale.en);

    for (final tab in [strings.navPortal, strings.navLibrary, strings.navInbox]) {
      await tester.tap(find.text(tab).first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      expect(tester.takeException(), isNull);
    }
  });
}
