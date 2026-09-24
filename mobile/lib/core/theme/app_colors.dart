import 'package:flutter/material.dart';

/// Brand/semantic color palette - sampled directly from the "Inaivu Home
/// redesign" flow (Inaivu Home redesign variations.pdf): a warm near-black
/// ink, a single vivid red-orange accent, and warm off-white surfaces.
/// Every screen should reference these constants (or the
/// `Theme.of(context)` values they seed - see `app_theme.dart`), never a
/// hardcoded `Color(0x...)` literal.
abstract final class AppColors {
  // Warm near-black - primary CTAs, selected segments/chips, the floating
  // bottom nav, dark stat tiles.
  static const primary = Color(0xFF201E1D);
  static const ink = primary;

  // The redesign's one accent - "together.", the active nav pill, arrow
  // circles on CTAs, the "Post a new job" card, OTP focus ring.
  static const accent = Color(0xFFEC3316);
  static const secondary = accent;

  // Pale blush behind accent content - letter tiles, the "Sign in to apply"
  // banner, the location-permission card, soft status pills.
  static const accentSoft = Color(0xFFFFF2EF);

  // Deep red for text/icons placed on [accentSoft] (letter tiles, "Log
  // out", soft status pills).
  static const accentDeep = Color(0xFFAE1800);

  // Kept for older call sites (promo/spotlight content) - mapped onto the
  // new accent so nothing reads as an off-palette orange.
  static const orange = accent;

  // Splash/launch backdrop - the redesign's splash is white.
  static const navy = Color(0xFFFFFFFF);

  static const success = Color(0xFF2F8F5B);
  static const warning = Color(0xFFBF8700);
  static const error = Color(0xFFC0392B);

  // Card/input fill - the warm off-white every list row and tile uses.
  static const surface = Color(0xFFF8F4F4);
  static const background = Color(0xFFFFFFFF);

  // Segmented-control track, neutral pills ("Pending", "Open").
  static const chip = Color(0xFFEAE7E7);

  static const textPrimary = primary;
  static const textSecondary = Color(0xFF605D5D);
  static const textTertiary = Color(0xFF8C8989);
  static const border = Color(0xFFE6E1E1);

  // Text on dark surfaces.
  static const cream = Color(0xFFFFFFFF);
}
