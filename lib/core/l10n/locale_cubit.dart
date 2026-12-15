import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:movex/core/l10n/app_strings.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists and switches between Arabic (RTL) and English (LTR).
class LocaleCubit extends Cubit<AppLocale> {
  LocaleCubit(this._prefs) : super(_loadInitial(_prefs));

  static const _keyLocale = 'movex_locale';
  final SharedPreferences _prefs;

  static AppLocale _loadInitial(SharedPreferences prefs) {
    final code = prefs.getString(_keyLocale);
    return code == 'en' ? AppLocale.en : AppLocale.ar;
  }

  Future<void> toggleLocale() async {
    final next = state == AppLocale.ar ? AppLocale.en : AppLocale.ar;
    await _prefs.setString(_keyLocale, next.name);
    emit(next);
  }

  Future<void> setLocale(AppLocale locale) async {
    await _prefs.setString(_keyLocale, locale.name);
    emit(locale);
  }
}
