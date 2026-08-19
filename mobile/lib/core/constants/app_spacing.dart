/// Consistent spacing scale for the whole app - every widget that needs
/// padding/gaps should reference these, not a magic number, so a future
/// design pass changes spacing in one place.
abstract final class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
  static const double xxl = 48;
}
