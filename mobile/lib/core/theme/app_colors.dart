import 'package:flutter/material.dart';

/// Brand/semantic color palette - sampled from the Inaivu logo/app-icon
/// (an orange-to-gold gradient mark on near-black, with cream wordmark
/// text). `background`/`surface`/`border` stay the light/near-white
/// premium canvas the app already used pre-rebrand; only the brand accent
/// (previously a coral-red carried over from the old EGO deck) and the
/// splash's dark backdrop were retuned to match the new mark. Every
/// screen should reference these constants (or the `Theme.of(context)`
/// values they seed - see `app_theme.dart`), never a hardcoded
/// `Color(0x...)` literal.
abstract final class AppColors {
  static const primary = Color(0xFF1A1512);
  static const secondary = Color(0xFFE86A12);
  // The logo mark's vivid orange - CTAs, price/progress tags, selected
  // states, focus rings. Sampled from the gradient's mid-tone.
  static const accent = Color(0xFFE86A12);
  // The gradient's warmer/golden end - used for the ad/promo banner
  // space and similar "spotlight" content, kept distinct from `accent`
  // so the two don't compete for attention on the same screen.
  static const orange = Color(0xFFF2A93B);
  // Brand near-black - the app-icon/logo card's own backdrop - used for
  // the splash/loading screen specifically, kept separate from `primary`
  // (also near-black, but a warmer shade used throughout the rest of the
  // app) so the splash can match the icon/logo exactly.
  static const navy = Color(0xFF0D0D10);
  static const success = Color(0xFF4F8F6E);
  static const warning = Color(0xFFBF8700);
  // A true red, independent of `accent` now that the brand accent is
  // orange - errors/rejections should never visually read as "on-brand".
  static const error = Color(0xFFC0392B);
  // A near-white neutral, not pure white - cards/inputs/tiles filled
  // with this still need to read as a distinct shape against the also-
  // now-white `background` (e.g. the "filled, borderless pill" input
  // style below would be invisible if the two were identical).
  static const surface = Color(0xFFF6F6F4);
  static const background = Color(0xFFFFFFFF);
  static const textPrimary = Color(0xFF1A1512);
  static const textSecondary = Color(0xFF6B5F4F);
  static const border = Color(0xFFE8E6E1);
  // Off-white/cream used for text/wordmarks laid directly on `navy` (the
  // splash) - a true white was slightly too stark against the brand's
  // warm dark backdrop.
  static const cream = Color(0xFFF5F0E8);
}
