import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import 'inaivu/inaivu_kit.dart';

/// Reusable avatar + upload affordance - the ONE widget both Worker
/// Profile and Business Profile use. Purely presentational: it renders
/// [imageUrl]/[isLoading] and calls [onTap]; the pick-validate-upload-save
/// sequence lives in each screen's `*ProfileImageController`.
///
/// With no image yet it shows [name]'s initials (the redesign's "RK"
/// avatar) or, without a name, [placeholderIcon]. A small red camera
/// badge marks it as tappable.
class ProfileAvatarPicker extends StatelessWidget {
  const ProfileAvatarPicker({
    super.key,
    required this.imageUrl,
    required this.isLoading,
    required this.onTap,
    this.name,
    this.placeholderIcon = Icons.person,
    this.size = 96,
    this.square = false,
    this.color = const Color(0xFF3D3A39),
  });

  final String? imageUrl;
  final bool isLoading;
  final VoidCallback onTap;
  final String? name;
  final IconData placeholderIcon;
  final double size;
  final bool square;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(square ? size * 0.3 : size);
    final placeholder = name != null
        ? InitialsAvatar(name: name, size: size, square: square, color: color)
        : Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: radius,
              border: Border.all(color: AppColors.border),
            ),
            child: Icon(placeholderIcon, size: size * 0.42, color: AppColors.textSecondary),
          );

    return GestureDetector(
      onTap: isLoading ? null : onTap,
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            ClipRRect(
              borderRadius: radius,
              child: SizedBox(
                width: size,
                height: size,
                child: imageUrl == null
                    ? placeholder
                    : CachedNetworkImage(
                        imageUrl: imageUrl!,
                        fit: BoxFit.cover,
                        placeholder: (context, url) => const ColoredBox(
                          color: AppColors.surface,
                          child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                        ),
                        errorWidget: (context, url, error) => placeholder,
                      ),
              ),
            ),
            if (isLoading)
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.4), borderRadius: radius),
                  child: const Center(child: CircularProgressIndicator(color: Colors.white)),
                ),
              )
            else
              Positioned(
                bottom: -2,
                right: -2,
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: AppColors.accent,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2),
                  ),
                  child: const Icon(Icons.camera_alt, size: 14, color: Colors.white),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
