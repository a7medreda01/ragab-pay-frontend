import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';

/// Matches `src/app/shared/skeleton/skeleton.html` variants.
enum SkeletonVariant {
  cards,
  detail,
  rows,
  review,
  map,
  form,
}

/// Animated shimmer skeleton loader (`1.35s ease-in-out infinite`, respects `disableAnimations`).
class SkeletonLoader extends StatefulWidget {
  const SkeletonLoader({
    super.key,
    this.variant = SkeletonVariant.rows,
    this.count = 3,
    this.semanticsLabel,
  });

  final SkeletonVariant variant;
  final int count;
  final String? semanticsLabel;

  @override
  State<SkeletonLoader> createState() => _SkeletonLoaderState();
}

class _SkeletonLoaderState extends State<SkeletonLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: AppMotion.shimmer,
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    return Semantics(
      label: widget.semanticsLabel,
      liveRegion: true,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final progress = reduceMotion
              ? 0.0
              : AppMotion.shimmerEase.transform(_controller.value);
          return _buildVariant(progress, reduceMotion);
        },
      ),
    );
  }

  Widget _block({
    required double progress,
    required bool reduceMotion,
    double? width,
    double? height,
    double radius = 10,
    BoxShape shape = BoxShape.rectangle,
  }) {
    final slide = -1.5 + (progress * 3.0);
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        shape: shape,
        borderRadius: shape == BoxShape.circle ? null : BorderRadius.circular(radius),
        color: reduceMotion ? AppColors.skeletonBase : null,
        gradient: reduceMotion
            ? null
            : LinearGradient(
                begin: Alignment(slide - 1.0, 0),
                end: Alignment(slide + 1.0, 0),
                colors: const [
                  AppColors.skeletonBase,
                  AppColors.skeletonHighlight,
                  AppColors.skeletonBase,
                ],
                stops: const [0.25, 0.45, 0.65],
              ),
      ),
    );
  }

  Widget _buildVariant(double progress, bool reduceMotion) {
    switch (widget.variant) {
      case SkeletonVariant.cards:
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: widget.count,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 16,
            crossAxisSpacing: 12,
            childAspectRatio: 0.72,
          ),
          itemBuilder: (_, __) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 4 / 3,
                child: _block(progress: progress, reduceMotion: reduceMotion, radius: 18),
              ),
              const SizedBox(height: 10),
              FractionallySizedBox(
                widthFactor: 0.65,
                child: _block(progress: progress, reduceMotion: reduceMotion, height: 18),
              ),
              const SizedBox(height: 8),
              _block(progress: progress, reduceMotion: reduceMotion, height: 13),
              const SizedBox(height: 6),
              FractionallySizedBox(
                widthFactor: 0.45,
                child: _block(progress: progress, reduceMotion: reduceMotion, height: 13),
              ),
            ],
          ),
        );

      case SkeletonVariant.detail:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 16 / 10,
              child: _block(progress: progress, reduceMotion: reduceMotion, radius: 22),
            ),
            const SizedBox(height: 16),
            FractionallySizedBox(
              widthFactor: 0.62,
              child: _block(progress: progress, reduceMotion: reduceMotion, height: 22),
            ),
            const SizedBox(height: 10),
            _block(progress: progress, reduceMotion: reduceMotion, height: 14),
            const SizedBox(height: 8),
            _block(progress: progress, reduceMotion: reduceMotion, height: 14),
            const SizedBox(height: 8),
            FractionallySizedBox(
              widthFactor: 0.42,
              child: _block(progress: progress, reduceMotion: reduceMotion, height: 14),
            ),
            const SizedBox(height: 18),
            _block(progress: progress, reduceMotion: reduceMotion, height: 92, radius: 16),
            const SizedBox(height: 14),
            _block(progress: progress, reduceMotion: reduceMotion, height: 92, radius: 16),
          ],
        );

      case SkeletonVariant.review:
        return Column(
          children: List.generate(
            widget.count,
            (_) => Container(
              padding: const EdgeInsets.symmetric(vertical: 16),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: AppColors.lineCard)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _block(
                    progress: progress,
                    reduceMotion: reduceMotion,
                    width: 44,
                    height: 44,
                    shape: BoxShape.circle,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        FractionallySizedBox(
                          widthFactor: 0.55,
                          child: _block(progress: progress, reduceMotion: reduceMotion, height: 18),
                        ),
                        const SizedBox(height: 8),
                        FractionallySizedBox(
                          widthFactor: 0.35,
                          child: _block(progress: progress, reduceMotion: reduceMotion, height: 13),
                        ),
                        const SizedBox(height: 8),
                        _block(progress: progress, reduceMotion: reduceMotion, height: 13),
                        const SizedBox(height: 6),
                        _block(progress: progress, reduceMotion: reduceMotion, height: 13),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );

      case SkeletonVariant.map:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _block(progress: progress, reduceMotion: reduceMotion, height: 340, radius: 18),
            const SizedBox(height: 16),
            Row(
              children: [
                _block(progress: progress, reduceMotion: reduceMotion, width: 100, height: 14),
                const SizedBox(width: 12),
                _block(progress: progress, reduceMotion: reduceMotion, width: 100, height: 14),
                const SizedBox(width: 12),
                _block(progress: progress, reduceMotion: reduceMotion, width: 70, height: 14),
              ],
            ),
          ],
        );

      case SkeletonVariant.form:
        return Column(
          children: List.generate(
            widget.count,
            (_) => Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FractionallySizedBox(
                    widthFactor: 0.4,
                    child: _block(progress: progress, reduceMotion: reduceMotion, height: 14),
                  ),
                  const SizedBox(height: 8),
                  _block(progress: progress, reduceMotion: reduceMotion, height: 48, radius: 10),
                ],
              ),
            ),
          ),
        );

      case SkeletonVariant.rows:
        return Column(
          children: List.generate(
            widget.count,
            (_) => Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(AppRadius.tile),
                border: Border.all(color: AppColors.lineCard),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _block(
                    progress: progress,
                    reduceMotion: reduceMotion,
                    width: 44,
                    height: 44,
                    shape: BoxShape.circle,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        FractionallySizedBox(
                          widthFactor: 0.62,
                          child: _block(progress: progress, reduceMotion: reduceMotion, height: 18),
                        ),
                        const SizedBox(height: 8),
                        _block(progress: progress, reduceMotion: reduceMotion, height: 14),
                        const SizedBox(height: 6),
                        FractionallySizedBox(
                          widthFactor: 0.42,
                          child: _block(progress: progress, reduceMotion: reduceMotion, height: 14),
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
}
