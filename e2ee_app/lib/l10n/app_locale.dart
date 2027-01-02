import 'dart:async';
import 'dart:ui' show Locale, PlatformDispatcher;

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'generated/app_localizations.dart';

export 'generated/app_localizations.dart';

/// Supported application languages. Adding a new language only requires adding
/// a new `app_<code >.arb` language pack and registering an entry here.
enum AppLanguage {
  zh(code: 'zh', locale: Locale('zh'), nativeName: '简体中文', englishName: 'Simplified Chinese'),
  en(code: 'en', locale: Locale('en'), nativeName: 'English', englishName: 'English');

  const AppLanguage({
    required this.code,
    required this.locale,
    required this.nativeName,
    required this.englishName,
  });

  final String code;
  final Locale locale;
  final String nativeName;
  final String englishName;

  static AppLanguage? tryParse(String? raw) {
    if (raw == null) return null;
    final normalized = raw.trim().toLowerCase();
    for (final lang in values) {
      if (lang.code == normalized) return lang;
    }
    return null;
  }
}

/// Manages the active application locale, SharedPreferences persistence,
/// first-launch language selection state, and live switching across widgets
/// and non-UI services.
class AppLocaleController extends ChangeNotifier {
  AppLocaleController._();

  static final AppLocaleController instance = AppLocaleController._();

  static const String storageKey = 'app_language';

  AppLanguage _language = AppLanguage.zh;
  bool _needsFirstLaunchSelection = false;
  FutureOr<void> Function(AppLanguage lang)? _onLanguageChanged;

  AppLanguage get language => _language;
  Locale get locale => _language.locale;
  bool get isChinese => _language == AppLanguage.zh;
  bool get isEnglish => _language == AppLanguage.en;
  bool get needsFirstLaunchSelection => _needsFirstLaunchSelection;

  /// Active typed localizations accessible from both UI and background services.
  AppLocalizations get l10n => lookupAppLocalizations(_language.locale);

  void setOnLanguageChanged(FutureOr<void> Function(AppLanguage lang)? cb) {
    _onLanguageChanged = cb;
  }

  /// Suggests an initial language based on the device/browser system locale.
  static AppLanguage detectSystemLanguage([Locale? systemLocaleOverride]) {
    final sys = systemLocaleOverride ?? PlatformDispatcher.instance.locale;
    if (sys.languageCode.toLowerCase() == 'zh') {
      return AppLanguage.zh;
    }
    return AppLanguage.en;
  }

  /// Initializes the saved language preference before `runApp`.
  ///
  /// - If a language was previously saved, loads it and skips first-launch selection.
  /// - If no language was saved but [hasExistingUserData] is true (upgrade from v2.0.0),
  ///   silently persists Simplified Chinese (`zh`) and skips first-launch selection.
  /// - Otherwise (fresh install), pre-selects the language matching the system locale
  ///   and flags [needsFirstLaunchSelection] as `true`.
  Future<void> init({
    required bool hasExistingUserData,
    Locale? systemLocaleOverride,
  }) async {
    SharedPreferences? prefs;
    String? saved;
    try {
      prefs = await SharedPreferences.getInstance();
      saved = prefs.getString(storageKey);
    } catch (_) {
      prefs = null;
    }

    final parsed = AppLanguage.tryParse(saved);
    if (parsed != null) {
      _language = parsed;
      _needsFirstLaunchSelection = false;
    } else if (hasExistingUserData) {
      _language = AppLanguage.zh;
      _needsFirstLaunchSelection = false;
      try {
        await prefs?.setString(storageKey, AppLanguage.zh.code);
      } catch (_) {}
    } else {
      _language = detectSystemLanguage(systemLocaleOverride);
      _needsFirstLaunchSelection = true;
    }

    notifyListeners();
    await _notifyHook(_language);
  }

  /// Live-previews [lang] on the first-launch selection page without persisting.
  void previewLanguage(AppLanguage lang) {
    if (_language == lang) return;
    _language = lang;
    notifyListeners();
  }

  /// Persists [lang], clears first-launch selection, and notifies all listeners.
  Future<void> setLanguage(AppLanguage lang) async {
    final changed = _language != lang || _needsFirstLaunchSelection;
    _language = lang;
    _needsFirstLaunchSelection = false;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(storageKey, lang.code);
    } catch (_) {}
    if (changed) {
      notifyListeners();
    }
    await _notifyHook(lang);
  }

  Future<void> _notifyHook(AppLanguage lang) async {
    final cb = _onLanguageChanged;
    if (cb == null) return;
    try {
      await cb(lang);
    } catch (_) {}
  }

  @visibleForTesting
  void resetForTest({
    AppLanguage language = AppLanguage.zh,
    bool needsFirstLaunchSelection = false,
  }) {
    _language = language;
    _needsFirstLaunchSelection = needsFirstLaunchSelection;
    _onLanguageChanged = null;
    notifyListeners();
  }
}

/// Global shorthand for accessing current localized strings outside widget trees.
AppLocalizations get appL10n => AppLocaleController.instance.l10n;

extension L10nBuildContext on BuildContext {
  AppLocalizations get l10n =>
      Localizations.of<AppLocalizations>(this, AppLocalizations) ??
      AppLocaleController.instance.l10n;
}
