import 'package:flutter/material.dart';

/// Brand/semantic color palette - originally sampled from the "Ego for
/// Work" product/business walkthrough decks; `background`/`surface`/
/// `border` were later shifted from that deck's warm cream/paper canvas
/// to a white/near-white one on explicit request, for a more premium
/// feel - near-black primary actions/text and the coral-red accent are
/// unchanged. Every screen should reference these constants (or the
/// `Theme.of(context)` values they seed - see `app_theme.dart`), never a
/// hardcoded `Color(0x...)` literal.
abstract final class AppColors {
  static const primary = Color(0xFF1A1512);
  static const secondary = Color(0xFFD1392E);
  static const accent = Color(0xFFD1392E);
  // A second, warmer accent - used for the ad/promo banner space and
  // similar "spotlight" content, kept distinct from `accent` (the coral
  // used for price/progress/urgent CTAs) so the two don't compete for
  // attention on the same screen.
  static const orange = Color(0xFFE8833A);
  // A deep navy blue - used for the splash/loading screen specifically
  // (the reference UI's own launch-time header color), kept separate
  // from `primary` (near-black - every other "dark surface" in the app)
  // so the splash reads as its own moment, not just another screen.
  static const navy = Color(0xFF0B1E3D);
  static const success = Color(0xFF4F8F6E);
  static const warning = Color(0xFFBF8700);
  static const error = Color(0xFFD1392E);
  // A near-white neutral, not pure white - cards/inputs/tiles filled
  // with this still need to read as a distinct shape against the also-
  // now-white `background` (e.g. the "filled, borderless pill" input
  // style below would be invisible if the two were identical).
  static const surface = Color(0xFFF6F6F4);
  static const background = Color(0xFFFFFFFF);
  static const textPrimary = Color(0xFF1A1512);
  static const textSecondary = Color(0xFF6B5F4F);
  static const border = Color(0xFFE8E6E1);
}
