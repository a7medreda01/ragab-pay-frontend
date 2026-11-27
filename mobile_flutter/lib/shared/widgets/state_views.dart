import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/i18n/i18n_service.dart';
import '../../core/icons/app_icons.dart';
import '../../core/network/dio_client.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';

enum StatusTone {
  confirmed,
  pending,
  error,
  verified,
  neutral,
}

/// Semantic pill badge matching Ragab Pay status tokens (`Confirmed`, `Pending`, `Error`, `Verified`).
class StatusBadge extends StatelessWidget {
  const StatusBadge({
    super.key,
    required this.label,
    required this.tone,
    this.icon,
  });

  final String label;
  final StatusTone tone;
  final AppIconName? icon;

  static StatusTone toneForStatus(String rawStatus) {
    final normalized = rawStatus.toLowerCase();
    if (normalized.contains('confirm') ||
        normalized.contains('paid') ||
        normalized.contains('approved') ||
        normalized.contains('accepted') ||
        normalized.contains('active') ||
        normalized.contains('verified') ||
        normalized.contains('resolved') ||
        normalized.contains('completed') ||
        normalized.contains('simulated') ||
        normalized.contains('recorded')) {
      return StatusTone.confirmed;
    }
    if (normalized.contains('cancel') ||
        normalized.contains('reject') ||
        normalized.contains('declin') ||
        normalized.contains('expir') ||
        normalized.contains('revok') ||
        normalized.contains('fail') ||
        normalized.contains('dispute')) {
      return StatusTone.error;
    }
    if (normalized.contains('pending') ||
        normalized.contains('held') ||
        normalized.contains('open') ||
        normalized.contains('processing') ||
        normalized.contains('counter') ||
        normalized.contains('review') ||
        normalized.contains('draft')) {
      return StatusTone.pending;
    }
    return StatusTone.neutral;
  }

  @override
  Widget build(BuildContext context) {
    final (bg, fg, border) = switch (tone) {
      StatusTone.confirmed => (AppColors.successBg, AppColors.successText, Colors.transparent),
      StatusTone.pending => (AppColors.warningBg, AppColors.warningText, Colors.transparent),
      StatusTone.error => (AppColors.errorBg, AppColors.errorText, AppColors.errorBorder),
      StatusTone.verified => (AppColors.verifiedBg, AppColors.verifiedText, Colors.transparent),
      StatusTone.neutral => (AppColors.surfaceSubtle, AppColors.muted, AppColors.line),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: AppRadius.pillRadius,
        border: border == Colors.transparent ? null : Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            AppIcon(icon!, size: 13, color: fg),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: fg,
              height: 1.2,
            ),
          ),
        ],
      ),
    );
  }
}

/// Unified error state card with automatic offline detection & Retry button.
class ErrorStateView extends ConsumerWidget {
  const ErrorStateView({
    super.key,
    required this.message,
    this.error,
    this.onRetry,
  });

  final String message;
  final Object? error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final isOffline = error != null && isNetworkOfflineError(error!);
    final displayText = isOffline
        ? (i18n.isArabic
            ? 'لا يوجد اتصال بالإنترنت. تحقق من الشبكة وحاول مجدداً.'
            : 'No internet connection. Please check your network and try again.')
        : message;

    return Center(
      child: Container(
        margin: const EdgeInsets.all(16),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppColors.errorBg,
          borderRadius: AppRadius.cardRadius,
          border: Border.all(color: AppColors.errorBorder),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isOffline ? Icons.wifi_off_rounded : Icons.error_outline_rounded,
              color: AppColors.errorText,
              size: 32,
            ),
            const SizedBox(height: 10),
            Text(
              displayText,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
                color: AppColors.errorText,
              ),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 14),
              ElevatedButton(
                onPressed: onRetry,
                child: Text(i18n.text('state.retry')),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Unified empty state panel matching Ragab Pay surface card style.
class EmptyStateView extends StatelessWidget {
  const EmptyStateView({
    super.key,
    required this.title,
    this.subtitle,
    this.icon = AppIconName.discover,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String? subtitle;
  final AppIconName icon;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        margin: const EdgeInsets.all(16),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 28),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: AppRadius.cardRadius,
          border: Border.all(color: AppColors.lineCard),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: const BoxDecoration(
                color: AppColors.surfaceSubtle,
                shape: BoxShape.circle,
              ),
              child: Center(
                child: AppIcon(icon, size: 24, color: AppColors.blue),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
            if (subtitle != null && subtitle!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                subtitle!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13.5,
                  color: AppColors.muted,
                ),
              ),
            ],
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: onAction,
                child: Text(actionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Top inline banner displayed when connectivity drops.
class OfflineBanner extends ConsumerWidget {
  const OfflineBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      color: AppColors.warningBg,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.wifi_off_rounded, size: 16, color: AppColors.warningText),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              i18n.isArabic
                  ? 'أنت غير متصل بالإنترنت حالياً'
                  : 'You are currently offline',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppColors.warningText,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
