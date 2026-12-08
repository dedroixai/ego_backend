import 'package:flutter/material.dart';

/// Brand/semantic color palette - sampled from the Inaivu logo and app icon
/// (inavu-logo.JPG / inavu-appicon.JPG): a cool near-black ink, an orange
/// accent running from #FE8101 to #F15201, and neutral off-white.
/// Every screen should reference these constants (or the
/// `Theme.of(context)` values they seed - see `app_theme.dart`), never a
/// hardcoded `Color(0x...)` literal.
abstract final class AppColors {
  // Logo ink (background of the app icon) - primary CTAs, selected
  // segments/chips, the floating bottom nav, dark stat tiles.
  static const primary = Color(0xFF18191E);
  static const ink = primary;

  // Lighter/darker ink steps for dark cards, gradients and avatars.
  static const inkMuted = Color(0xFF2B2C33);
  static const inkSoft = Color(0xFF3D3E46);

  // The logo's orange - "together.", the active nav pill, arrow circles on
  // CTAs, OTP focus ring. [accentLight] is the top of the logo's gradient.
  static const accent = Color(0xFFF15201);
  static const accentLight = Color(0xFFFE8101);
  static const secondary = accent;

  // Pale orange tint behind accent content - letter tiles, the "Sign in to
  // apply" banner, the location-permission card, soft status pills.
  static const accentSoft = Color(0xFFFFF0E8);

  // Deep burnt orange for text/icons placed on [accentSoft].
  static const accentDeep = Color(0xFFB83C00);

  // Kept for older call sites (promo/spotlight content) - mapped onto the
  // new accent so nothing reads as an off-palette orange.
  static const orange = accent;

  // Splash/launch backdrop - white (matches the native launch screens).
  static const splashBackground = Color(0xFFFFFFFF);

  static const success = Color(0xFF2F8F5B);
  static const warning = Color(0xFFBF8700);
  static const error = Color(0xFFC0392B);

  // Card/input fill - the neutral off-white (logo's white figure) every
  // list row and tile uses.
  static const surface = Color(0xFFF3F3F3);
  static const background = Color(0xFFFFFFFF);

  // Segmented-control track, neutral pills ("Pending", "Open").
  static const chip = Color(0xFFE6E6E8);

  static const textPrimary = primary;
  static const textSecondary = Color(0xFF5D5E66);
  static const textTertiary = Color(0xFF8F9099);
  static const border = Color(0xFFE4E4E7);

  // Text on dark surfaces.
  static const cream = Color(0xFFFFFFFF);
}
