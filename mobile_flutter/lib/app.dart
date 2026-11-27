import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/i18n/i18n_service.dart';
import 'core/theme/app_theme.dart';
import 'data/services/account_service.dart';
import 'data/services/auth_service.dart';
import 'routes/app_router.dart';

class RagabPayApp extends ConsumerStatefulWidget {
  const RagabPayApp({super.key});

  @override
  ConsumerState<RagabPayApp> createState() => _RagabPayAppState();
}

class _RagabPayAppState extends ConsumerState<RagabPayApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Future.microtask(() {
      ref.read(authProvider.notifier).restoreOnStartup();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(authProvider.notifier).resumeSession();
      ref.read(unreadNotificationsProvider.notifier).refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final router = ref.watch(routerProvider);

    return MaterialApp.router(
      debugShowCheckedModeBanner: false,
      title: i18n.text('brand.name'),
      locale: i18n.locale,
      supportedLocales: const [
        Locale('ar', 'EG'),
        Locale('en', 'GB'),
      ],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: AppTheme.light(isArabic: i18n.isArabic),
      routerConfig: router,
      builder: (context, child) {
        return Directionality(
          textDirection: i18n.direction,
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
  }
}
