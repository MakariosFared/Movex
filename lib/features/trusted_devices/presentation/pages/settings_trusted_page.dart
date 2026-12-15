import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:movex/core/constants/app_constants.dart';
import 'package:movex/core/di/service_locator.dart';
import 'package:movex/core/l10n/app_strings.dart';
import 'package:movex/core/l10n/locale_cubit.dart';
import 'package:movex/core/services/device_identity_service.dart';
import 'package:movex/core/services/update_checker_service.dart';
import 'package:movex/core/theme/app_theme.dart';
import 'package:movex/core/theme/theme_cubit.dart';
import 'package:movex/core/widgets/empty_state_view.dart';
import 'package:movex/core/widgets/movex_card.dart';
import 'package:movex/core/widgets/update_available_dialog.dart';
import 'package:movex/features/discovery/presentation/cubit/discovery_cubit.dart';
import 'package:movex/features/smart_inbox/presentation/cubit/inbox_cubit.dart';
import 'package:movex/features/trusted_devices/presentation/cubit/trusted_devices_cubit.dart';
import 'package:movex/core/theme/movex_icons.dart';

class SettingsTrustedPage extends StatefulWidget {
  const SettingsTrustedPage({super.key});

  @override
  State<SettingsTrustedPage> createState() => _SettingsTrustedPageState();
}

class _SettingsTrustedPageState extends State<SettingsTrustedPage> {
  late final TextEditingController _aliasController;
  bool _checkingUpdate = false;

  Future<void> _handleCheckUpdate(AppStrings s) async {
    if (_checkingUpdate) return;
    setState(() => _checkingUpdate = true);
    final release = await sl<UpdateCheckerService>().checkForUpdate(
      respectSkipped: false,
    );
    if (!mounted) return;
    setState(() => _checkingUpdate = false);

    if (release != null) {
      await showUpdateAvailableDialog(context, release: release, strings: s);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(s.upToDateMessage)),
      );
    }
  }

  @override
  void initState() {
    super.initState();
    _aliasController = TextEditingController(
      text: sl<DeviceIdentityService>().deviceAlias,
    );
  }

  @override
  void dispose() {
    _aliasController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleCubit>().state;
    final s = AppStrings(locale);
    final themeMode = context.watch<ThemeCubit>().state;
    final identity = sl<DeviceIdentityService>();
    final inbox = context.watch<InboxCubit>().state;
    final trusted = context.watch<TrustedDevicesCubit>().state;
    final accent = AppTheme.accentOf(context);
    final hairline = AppTheme.hairlineOf(context);

    return Scaffold(
      appBar: AppBar(title: Text(s.settings)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              _SectionTitle(s.appearanceLabel),
              const SizedBox(height: 8),
              MovexCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            s.t('المظهر', 'Theme'),
                            style: Theme.of(context).textTheme.bodyLarge,
                          ),
                        ),
                        SegmentedButton<ThemeMode>(
                          segments: [
                            ButtonSegment(
                              value: ThemeMode.dark,
                              label: Text(s.darkModeLabel),
                            ),
                            ButtonSegment(
                              value: ThemeMode.light,
                              label: Text(s.lightModeLabel),
                            ),
                          ],
                          selected: {themeMode},
                          onSelectionChanged: (set) {
                            if (set.isNotEmpty) {
                              context.read<ThemeCubit>().setTheme(set.first);
                            }
                          },
                        ),
                      ],
                    ),
                    Divider(height: 24, color: hairline),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            s.languageLabel,
                            style: Theme.of(context).textTheme.bodyLarge,
                          ),
                        ),
                        SegmentedButton<AppLocale>(
                          segments: const [
                            ButtonSegment(
                              value: AppLocale.ar,
                              label: Text('العربية'),
                            ),
                            ButtonSegment(
                              value: AppLocale.en,
                              label: Text('English'),
                            ),
                          ],
                          selected: {locale},
                          onSelectionChanged: (set) {
                            if (set.isNotEmpty) {
                              context.read<LocaleCubit>().setLocale(set.first);
                            }
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              _SectionTitle(s.deviceIdentityLabel),
              const SizedBox(height: 8),
              MovexCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _aliasController,
                            decoration: InputDecoration(
                              labelText: s.deviceNameLabel,
                              isDense: true,
                              fillColor: AppTheme.elevatedOf(context),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        FilledButton(
                          onPressed: () async {
                            await identity.setDeviceAlias(_aliasController.text);
                            if (!context.mounted) return;
                            await context.read<DiscoveryCubit>().refresh();
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(s.save)),
                              );
                            }
                          },
                          child: Text(s.save),
                        ),
                      ],
                    ),
                    Divider(height: 24, color: hairline),
                    InkWell(
                      onTap: () {
                        Clipboard.setData(
                          ClipboardData(text: identity.fingerprint),
                        );
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content:
                                Text('${s.copied}: ${identity.fingerprint}'),
                          ),
                        );
                      },
                      child: Row(
                        children: [
                          Icon(
                            MovexIcons.fingerprint,
                            size: 18,
                            color: accent,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              s.fingerprintLabel,
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                          ),
                          Directionality(
                            textDirection: TextDirection.ltr,
                            child: Text(
                              identity.fingerprint,
                              style: Theme.of(context).textTheme.bodyLarge,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              _SectionTitle(s.storageLabel),
              const SizedBox(height: 8),
              MovexCard(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.inboxFolderLabel,
                            style: Theme.of(context).textTheme.bodyLarge,
                          ),
                          const SizedBox(height: 4),
                          Directionality(
                            textDirection: TextDirection.ltr,
                            child: Text(
                              inbox.baseFolderPath,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    OutlinedButton(
                      onPressed: () async {
                        final uri = await FilePicker.pickDirectory();
                        if (uri != null &&
                            uri.isScheme('file') &&
                            context.mounted) {
                          await context
                              .read<InboxCubit>()
                              .setBaseFolder(uri.toFilePath());
                        }
                      },
                      child: Text(s.changeFolder),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              _SectionTitle(s.trustedDevicesTitle),
              const SizedBox(height: 8),
              if (trusted.devices.isEmpty)
                EmptyStateView(
                  icon: MovexIcons.verified,
                  title: s.noTrustedDevices,
                  subtitle: s.radarSubtitle,
                )
              else
                MovexCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 6,
                  ),
                  child: Column(
                    children: [
                      for (var i = 0; i < trusted.devices.length; i++) ...[
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Row(
                            children: [
                              Icon(
                                MovexIcons.verifiedFill,
                                color: accent,
                                size: 20,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      trusted.devices[i].alias,
                                      style:
                                          Theme.of(context).textTheme.bodyLarge,
                                    ),
                                    Directionality(
                                      textDirection: TextDirection.ltr,
                                      child: Text(
                                        '${trusted.devices[i].platform.toUpperCase()} · ${trusted.devices[i].fingerprint}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Switch(
                                value: trusted.devices[i].autoAccept,
                                onChanged: (v) => context
                                    .read<TrustedDevicesCubit>()
                                    .setAutoAccept(
                                      trusted.devices[i].deviceId,
                                      v,
                                    ),
                              ),
                              IconButton(
                                onPressed: () => context
                                    .read<TrustedDevicesCubit>()
                                    .removeDevice(trusted.devices[i].deviceId),
                                color: AppTheme.roseDanger,
                                icon: Icon(
                                  MovexIcons.trash,
                                  size: 18,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (i < trusted.devices.length - 1)
                          Divider(
                            height: 1,
                            thickness: 0.6,
                            color: hairline,
                          ),
                      ],
                    ],
                  ),
                ),
              const SizedBox(height: 24),
              _SectionTitle(s.updatesTitle),
              const SizedBox(height: 8),
              MovexCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                child: Row(
                  children: [
                    Icon(MovexIcons.download, color: accent, size: 20),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.currentVersionLabel,
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                          const Directionality(
                            textDirection: TextDirection.ltr,
                            child: Text('v${AppConstants.appVersion}'),
                          ),
                        ],
                      ),
                    ),
                    FilledButton.tonal(
                      onPressed:
                          _checkingUpdate ? null : () => _handleCheckUpdate(s),
                      child: Text(
                        _checkingUpdate ? s.checkingUpdates : s.checkForUpdates,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: Theme.of(context).textTheme.titleMedium,
    );
  }
}
