import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../../core/config/api_config.dart';
import '../../core/theme/app_colors.dart';

/// Resolves Angular-style `/assets/...` or `assets/...` paths to bundled Flutter
/// asset paths (`assets/images/...`) and resolves relative backend paths via `ApiConfig`.
class RagabMedia {
  RagabMedia._();

  static const String listingFallbackAsset = 'assets/images/listing-fallback.svg';
  static const String experienceFallbackAsset = 'assets/images/exp-cairo.svg';

  /// Matches `discover.ts`: swaps full demo-stay JPEGs for lighter `-640.jpg` thumbnails on cards.
  static String cardPhotoUrl(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.startsWith('/assets/demo-stays/') &&
        trimmed.endsWith('.jpg') &&
        !trimmed.endsWith('-640.jpg')) {
      return '${trimmed.substring(0, trimmed.length - 4)}-640.jpg';
    }
    return trimmed;
  }

  /// Matches `listing-detail.ts`: expands the flagship demo stay into its 5-room gallery.
  static List<String> listingGalleryUrls(String listingId, String coverUrl) {
    if (coverUrl != '/assets/demo-stays/family.jpg' || listingId != 'dev-capital-family') {
      return [coverUrl];
    }
    const rooms = ['living', 'kitchen', 'bedroom', 'bathroom', 'balcony'];
    return [
      coverUrl,
      ...rooms.map((room) => '/assets/demo-stays/gallery/family-$room.jpg'),
    ];
  }

  static bool isDemoPhoto(String? url) {
    if (url == null) return false;
    return url.startsWith('/assets/demo-stays/') || url.startsWith('assets/images/demo-stays/');
  }

  /// Matches `experiences.ts`: resolves demo SVG icon paths to local bundled experience photography.
  static String resolveExperiencePhoto(String? imageUrl, {String titleEn = ''}) {
    if (imageUrl != null && imageUrl.startsWith('/assets/experience-photos/')) {
      return imageUrl;
    }
    final file = (imageUrl ?? '').split('/').last;
    const demoPhotos = <String, String>{
      'exp-pyramids.svg': '/assets/experience-photos/giza-pyramids.jpg',
      'exp-desert.svg': '/assets/experience-photos/desert-safari.jpg',
      'exp-cairo.svg': '/assets/experience-photos/old-cairo.jpg',
      'exp-reef.svg': '/assets/experience-photos/red-sea-snorkeling.jpg',
      'exp-nile.svg': '/assets/experience-photos/cairo-nile.jpg',
      'exp-transfer.svg': '/assets/experience-photos/airport-transfer.jpg',
    };
    if (file == 'exp-boat.svg') {
      return titleEn.toLowerCase().contains('sunset')
          ? '/assets/experience-photos/el-gouna-yacht.jpg'
          : '/assets/experience-photos/red-sea-snorkeling.jpg';
    }
    return demoPhotos[file] ?? (imageUrl?.isNotEmpty == true ? imageUrl! : '/assets/exp-cairo.svg');
  }

  /// Converts web asset paths (`/assets/...` or `assets/...`) into Flutter bundle keys (`assets/images/...`).
  static String? toLocalAssetPath(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.startsWith('assets/images/')) return trimmed;
    if (trimmed.startsWith('/assets/')) {
      return 'assets/images/${trimmed.substring('/assets/'.length)}';
    }
    if (trimmed.startsWith('assets/')) {
      return 'assets/images/${trimmed.substring('assets/'.length)}';
    }
    return null;
  }
}

/// Unified image widget supporting bundled SVGs, bundled raster images, and HTTPS network images
/// with automatic fallback to `listing-fallback.svg` or `exp-cairo.svg`.
class RagabImage extends StatelessWidget {
  const RagabImage({
    super.key,
    required this.url,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
    this.borderRadius,
    this.fallbackAsset = RagabMedia.listingFallbackAsset,
    this.semanticLabel,
  });

  final String? url;
  final BoxFit fit;
  final double? width;
  final double? height;
  final BorderRadius? borderRadius;
  final String fallbackAsset;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final content = _buildMedia();
    final framed = Container(
      width: width,
      height: height,
      color: AppColors.mediaPlaceholder,
      child: content,
    );
    if (borderRadius != null) {
      return ClipRRect(borderRadius: borderRadius!, child: framed);
    }
    return framed;
  }

  Widget _buildMedia() {
    final raw = (url ?? '').trim();
    if (raw.isEmpty) return _buildFallback();

    final localAsset = RagabMedia.toLocalAssetPath(raw);
    if (localAsset != null) {
      if (localAsset.toLowerCase().endsWith('.svg')) {
        return SvgPicture.asset(
          localAsset,
          width: width,
          height: height,
          fit: fit,
          semanticsLabel: semanticLabel,
          placeholderBuilder: (_) => _buildPlaceholder(),
        );
      }
      return Image.asset(
        localAsset,
        width: width,
        height: height,
        fit: fit,
        semanticLabel: semanticLabel,
        errorBuilder: (_, __, ___) => _buildFallback(),
      );
    }

    final resolved = ApiConfig.resolveMediaUrl(raw);
    if (resolved.isEmpty) return _buildFallback();

    if (resolved.toLowerCase().endsWith('.svg')) {
      return SvgPicture.network(
        resolved,
        width: width,
        height: height,
        fit: fit,
        semanticsLabel: semanticLabel,
        placeholderBuilder: (_) => _buildPlaceholder(),
      );
    }

    return Image.network(
      resolved,
      width: width,
      height: height,
      fit: fit,
      semanticLabel: semanticLabel,
      loadingBuilder: (context, child, loadingProgress) {
        if (loadingProgress == null) return child;
        return _buildPlaceholder();
      },
      errorBuilder: (_, __, ___) => _buildFallback(),
    );
  }

  Widget _buildPlaceholder() {
    return Container(
      width: width,
      height: height,
      color: AppColors.mediaPlaceholder,
    );
  }

  Widget _buildFallback() {
    if (fallbackAsset.toLowerCase().endsWith('.svg')) {
      return SvgPicture.asset(
        fallbackAsset,
        width: width,
        height: height,
        fit: fit,
        semanticsLabel: semanticLabel,
      );
    }
    return Image.asset(
      fallbackAsset,
      width: width,
      height: height,
      fit: fit,
      semanticLabel: semanticLabel,
    );
  }
}
