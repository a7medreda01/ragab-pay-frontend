import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../network/dio_client.dart';
import '../storage/token_store.dart';
import 'translations_data.dart';

enum AppLanguage {
  ar('ar'),
  en('en');

  const AppLanguage(this.code);
  final String code;

  TextDirection get direction =>
      this == AppLanguage.ar ? TextDirection.rtl : TextDirection.ltr;

  Locale get locale =>
      this == AppLanguage.ar ? const Locale('ar', 'EG') : const Locale('en', 'GB');

  String get intlLocale => this == AppLanguage.ar ? 'ar_EG' : 'en_GB';

  AppLanguage get opposite =>
      this == AppLanguage.ar ? AppLanguage.en : AppLanguage.ar;

  static AppLanguage fromCode(String? code) =>
      code == 'en' ? AppLanguage.en : AppLanguage.ar;
}

class I18nState {
  const I18nState({
    this.language = AppLanguage.ar,
    this.overrides = const {'ar': {}, 'en': {}},
  });

  final AppLanguage language;
  final Map<String, Map<String, String>> overrides;

  TextDirection get direction => language.direction;
  Locale get locale => language.locale;
  bool get isArabic => language == AppLanguage.ar;

  String text(String key, [Map<String, Object?>? params]) {
    final langCode = language.code;
    final defaults = kDefaultTranslations[langCode] ?? const <String, String>{};
    var resolved = defaults.containsKey(key)
        ? (overrides[langCode]?[key] ?? defaults[key] ?? key)
        : (overrides[langCode]?[key] ?? key);

    if (params != null && params.isNotEmpty) {
      params.forEach((paramKey, value) {
        resolved = resolved.replaceAll('{$paramKey}', '${value ?? ''}');
      });
    }
    return resolved;
  }

  I18nState copyWith({
    AppLanguage? language,
    Map<String, Map<String, String>>? overrides,
  }) {
    return I18nState(
      language: language ?? this.language,
      overrides: overrides ?? this.overrides,
    );
  }
}

/// Replicates `src/app/core/i18n/i18n.service.ts` including persisted language
/// preference and server override sync from `GET /api/v1/translations/{language}`.
class I18nNotifier extends Notifier<I18nState> {
  final Map<String, int> _requestVersion = {'ar': 0, 'en': 0};

  @override
  I18nState build() {
    Future.microtask(_bootstrapLanguage);
    return const I18nState();
  }

  Future<void> _bootstrapLanguage() async {
    final saved = await ref.read(tokenStoreProvider).readLanguage();
    final lang = AppLanguage.fromCode(saved);
    if (lang != state.language) {
      state = state.copyWith(language: lang);
    }
    await refresh(lang);
  }

  void setLanguage(AppLanguage language) {
    if (state.language == language) return;
    state = state.copyWith(language: language);
    ref.read(tokenStoreProvider).writeLanguage(language.code);
    refresh(language);
  }

  void toggleLanguage() => setLanguage(state.language.opposite);

  Future<void> refresh([AppLanguage? language]) async {
    final target = language ?? state.language;
    final code = target.code;
    final version = (_requestVersion[code] ?? 0) + 1;
    _requestVersion[code] = version;

    try {
      final dio = ref.read(dioProvider);
      final response = await dio.get<Map<String, dynamic>>('/translations/$code');
      if (version != _requestVersion[code]) return;
      final raw = response.data;
      if (raw == null) return;
      final parsed = raw.map((k, v) => MapEntry(k, v?.toString() ?? ''));
      final updated = Map<String, Map<String, String>>.from(state.overrides);
      updated[code] = parsed;
      state = state.copyWith(overrides: updated);
    } on DioException {
      // Keep bundled default translations silently on failure (matches Angular).
    } catch (_) {}
  }
}

final i18nProvider = NotifierProvider<I18nNotifier, I18nState>(I18nNotifier.new);
