import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';

/// Reusable avatar + upload affordance (Task 20 Steps 7-8/9) - the ONE
/// widget both Worker Profile and Business Profile use, so the visual
/// treatment (loading spinner overlay, edit badge, placeholder) is
/// identical rather than reimplemented per screen. Purely presentational -
/// it renders [imageUrl]/[isLoading] and calls [onTap]; it does not know
/// about `StorageService`, Firebase, or any repository (Step 9: "Do not
/// put Storage upload logic directly into widgets" - the actual
/// pick-validate-upload-save sequence lives in each screen's
/// `*ProfileImageController`).
///
/// [imageUrl] is loaded through `cached_network_image` (Step 15) - a
/// profile image is refetched from the network only once per URL, not on
/// every rebuild/navigation, and a placeholder/error icon covers the
/// "no image yet" and "the URL points at something that failed to load"
/// cases without a blank gap.
class ProfileAvatarPicker extends StatelessWidget {
  const ProfileAvatarPicker({
    super.key,
    required this.imageUrl,
    required this.isLoading,
    required this.onTap,
    this.placeholderIcon = Icons.person,
    this.size = 96,
  });

  final String? imageUrl;
  final bool isLoading;
  final VoidCallback onTap;
  final IconData placeholderIcon;
  final double size;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: isLoading ? null : onTap,
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            ClipOval(
              child: SizedBox(
                width: size,
                height: size,
                child: imageUrl == null
                    ? _Placeholder(icon: placeholderIcon)
                    : CachedNetworkImage(
                        imageUrl: imageUrl!,
                        fit: BoxFit.cover,
                        placeholder: (context, url) => const ColoredBox(
                          color: AppColors.background,
                          child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                        ),
                        errorWidget: (context, url, error) => _Placeholder(icon: placeholderIcon),
                      ),
              ),
            ),
            if (isLoading)
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.4), shape: BoxShape.circle),
                  child: const Center(child: CircularProgressIndicator(color: Colors.white)),
                ),
              )
            else
              Positioned(
                bottom: -2,
                right: -2,
                child: DecoratedBox(
                  decoration: const BoxDecoration(color: AppColors.primary, shape: BoxShape.circle),
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: Icon(Icons.camera_alt, size: 16, color: AppColors.surface),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.background,
      child: Icon(icon, size: 40, color: AppColors.textSecondary),
    );
  }
}
