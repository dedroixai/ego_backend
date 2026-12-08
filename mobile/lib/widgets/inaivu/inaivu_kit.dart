import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

/// Small, shared building blocks of the Inaivu home redesign - every
/// redesigned screen composes these rather than re-drawing its own pills,
/// avatars and headers, so the whole flow stays visually consistent.

/// "Ravi Kumar" -> "RK", "Sharma Builders" -> "SB", "" -> "?".
String initialsOf(String? name) {
  final parts = (name ?? '').trim().split(RegExp(r'\s+')).where((part) => part.isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
  return (parts.first.substring(0, 1) + parts.last.substring(0, 1)).toUpperCase();
}

/// Backend budgets arrive as decimal strings ("1500.00") - shown the way
/// the redesign prints pay: "₹900", "₹1,100", "₹18k".
String formatRupees(String? amount) {
  final value = double.tryParse(amount ?? '');
  if (value == null) return '₹${amount ?? '-'}';
  if (value >= 10000) {
    final thousands = value / 1000;
    final text = thousands == thousands.roundToDouble() ? thousands.toStringAsFixed(0) : thousands.toStringAsFixed(1);
    return '₹${text}k';
  }
  final whole = value.round().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < whole.length; i++) {
    if (i > 0 && (whole.length - i) % 3 == 0) buffer.write(',');
    buffer.write(whole[i]);
  }
  return '₹$buffer';
}

/// "2h ago", "yesterday", "3d ago".
String relativeTime(DateTime date) {
  final difference = DateTime.now().difference(date);
  if (difference.inDays >= 2) return '${difference.inDays}d ago';
  if (difference.inDays == 1) return 'yesterday';
  if (difference.inHours >= 1) return '${difference.inHours}h ago';
  if (difference.inMinutes >= 1) return '${difference.inMinutes}m ago';
  return 'just now';
}

/// First part of a "Area, City" location string.
String shortPlace(String location) => location.split(',').first.trim();

/// The grey (or dark, on dark headers) circular back/close/bookmark button.
class CircleIconButton extends StatelessWidget {
  const CircleIconButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.tooltip,
    this.size = 46,
    this.background = AppColors.chip,
    this.foreground = AppColors.textPrimary,
    this.showDot = false,
  });

  final IconData icon;
  final VoidCallback? onTap;
  final String? tooltip;
  final double size;
  final Color background;
  final Color foreground;
  final bool showDot;

  @override
  Widget build(BuildContext context) {
    final button = Material(
      color: background,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: size,
          height: size,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Icon(icon, size: size * 0.44, color: foreground),
              if (showDot)
                Positioned(
                  top: size * 0.22,
                  right: size * 0.26,
                  child: Container(
                    width: 7,
                    height: 7,
                    decoration: const BoxDecoration(color: AppColors.accent, shape: BoxShape.circle),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    return tooltip == null ? button : Tooltip(message: tooltip!, child: button);
  }
}

/// A back button that pops when possible, else runs [fallback].
class BackCircleButton extends StatelessWidget {
  const BackCircleButton({
    super.key,
    this.fallback,
    this.background = AppColors.chip,
    this.foreground = AppColors.textPrimary,
  });

  final VoidCallback? fallback;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return CircleIconButton(
      icon: Icons.chevron_left_rounded,
      tooltip: 'Back',
      background: background,
      foreground: foreground,
      onTap: () {
        final navigator = Navigator.of(context);
        if (navigator.canPop()) {
          navigator.pop();
        } else {
          fallback?.call();
        }
      },
    );
  }
}

/// Big heavy headline with the red bar on its left ("Find the right work
/// near you", "My applications").
class AccentHeadline extends StatelessWidget {
  const AccentHeadline(this.text, {super.key, this.fontSize = 30});

  final String text;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            width: 4,
            margin: const EdgeInsets.symmetric(vertical: 3),
            decoration: BoxDecoration(color: AppColors.accent, borderRadius: BorderRadius.circular(2)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: fontSize,
                fontWeight: FontWeight.w900,
                height: 1.05,
                letterSpacing: -0.8,
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// "Available jobs ......... See all".
class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.title, this.onSeeAll, this.actionLabel = 'See all'});

  final String title;
  final VoidCallback? onSeeAll;
  final String actionLabel;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: Text(title, style: Theme.of(context).textTheme.titleLarge)),
        if (onSeeAll != null)
          InkWell(
            onTap: onSeeAll,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: Text(
                actionLabel,
                style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: AppColors.textSecondary),
              ),
            ),
          ),
      ],
    );
  }
}

/// The blush square with a trade icon (a bolt for "Electrician", a truck
/// for "Delivery", ...) - the leading avatar for a job wherever one's
/// shown as a compact row (job lists, applications, the post-a-job
/// summary). [label] is the job's category name when known, else its
/// title - see `iconForTrade` below for the matching.
class TradeTile extends StatelessWidget {
  const TradeTile({super.key, required this.label, this.size = 48});

  final String label;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: AppColors.accentSoft, borderRadius: BorderRadius.circular(size * 0.3)),
      child: Icon(iconForTrade(label), size: size * 0.44, color: AppColors.accentDeep),
    );
  }
}

/// Circle (or rounded-square) avatar showing a photo when there is one,
/// otherwise the person's initials on ink/accent.
class InitialsAvatar extends StatelessWidget {
  const InitialsAvatar({
    super.key,
    required this.name,
    this.imageUrl,
    this.size = 48,
    this.color = AppColors.inkSoft,
    this.square = false,
  });

  final String? name;
  final String? imageUrl;
  final double size;
  final Color color;
  final bool square;

  @override
  Widget build(BuildContext context) {
    final radius = square ? BorderRadius.circular(size * 0.3) : BorderRadius.circular(size);
    final initials = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: color, borderRadius: radius),
      child: Text(
        initialsOf(name),
        style: TextStyle(fontSize: size * 0.34, fontWeight: FontWeight.w800, color: Colors.white),
      ),
    );
    if (imageUrl == null) return initials;
    return ClipRRect(
      borderRadius: radius,
      child: SizedBox(
        width: size,
        height: size,
        child: CachedNetworkImage(
          imageUrl: imageUrl!,
          fit: BoxFit.cover,
          placeholder: (context, url) => initials,
          errorWidget: (context, url, error) => initials,
        ),
      ),
    );
  }
}

enum PillTone { accent, soft, neutral, dark, light }

/// Small rounded status/badge pill ("Same-day", "Shortlisted", "Pending",
/// "8 new", "Aadhaar verified").
class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.label, this.tone = PillTone.neutral, this.icon, this.fontSize = 12});

  final String label;
  final PillTone tone;
  final IconData? icon;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final (background, foreground) = switch (tone) {
      PillTone.accent => (AppColors.accent, Colors.white),
      PillTone.soft => (AppColors.accentSoft, AppColors.accentDeep),
      PillTone.neutral => (AppColors.chip, AppColors.textPrimary),
      PillTone.dark => (AppColors.primary, Colors.white),
      PillTone.light => (Colors.white.withValues(alpha: 0.22), Colors.white),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: fontSize + 1, color: foreground), const SizedBox(width: 4)],
          Text(
            label,
            style: TextStyle(fontSize: fontSize, fontWeight: FontWeight.w700, color: foreground),
          ),
        ],
      ),
    );
  }
}

/// Back button + red progress bar + "1/2" - top of every multi-step form.
class StepHeader extends StatelessWidget {
  const StepHeader({super.key, required this.step, required this.total, required this.onBack});

  final int step;
  final int total;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        CircleIconButton(icon: Icons.chevron_left_rounded, tooltip: 'Back', onTap: onBack),
        const SizedBox(width: 14),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: step / total,
              minHeight: 5,
              backgroundColor: AppColors.chip,
              color: AppColors.accent,
            ),
          ),
        ),
        const SizedBox(width: 14),
        Text('$step/$total', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
      ],
    );
  }
}

/// Bold field caption above an input ("Full name", "What work do you do?").
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key, this.optional = false});

  final String text;
  final bool optional;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text.rich(
        TextSpan(
          text: text,
          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
          children: [
            if (optional)
              const TextSpan(
                text: ' (optional)',
                style: TextStyle(fontWeight: FontWeight.w400, color: AppColors.textSecondary),
              ),
          ],
        ),
      ),
    );
  }
}

/// Selectable outline pill - selected is solid ink ("Electrician",
/// "Construction", "Tomorrow").
class ChoicePill extends StatelessWidget {
  const ChoicePill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.selectedColor = AppColors.primary,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final IconData? icon;
  final Color selectedColor;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? selectedColor : AppColors.background,
      shape: StadiumBorder(side: BorderSide(color: selected ? selectedColor : AppColors.border, width: 1.2)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 16, color: selected ? Colors.white : AppColors.textPrimary),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: selected ? Colors.white : AppColors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Grey track with an ink "thumb" on the selected segment - the
/// Find work / Hire workers switch, "< 1 yr | 1–3 yrs | 3+ yrs",
/// "Active · 3 | Hired · 1 | Past", "/day | /month".
class SegmentedPills extends StatelessWidget {
  const SegmentedPills({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onChanged,
    this.icons,
    this.height = 50,
    this.fontSize = 14.5,
  });

  final List<String> labels;
  final List<IconData>? icons;
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final double height;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final count = labels.length;
    return Container(
      height: height + 8,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: AppColors.chip, borderRadius: BorderRadius.circular(999)),
      child: Stack(
        children: [
          // The ink "thumb" slides between segments rather than each
          // segment just changing color.
          if (selectedIndex >= 0 && selectedIndex < count)
            AnimatedAlign(
              duration: const Duration(milliseconds: 320),
              curve: Curves.easeOutCubic,
              alignment: Alignment(count == 1 ? 0 : -1 + 2 * selectedIndex / (count - 1), 0),
              child: FractionallySizedBox(
                widthFactor: 1 / count,
                heightFactor: 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: [
                      BoxShadow(color: Colors.black.withValues(alpha: 0.18), blurRadius: 10, offset: const Offset(0, 3)),
                    ],
                  ),
                ),
              ),
            ),
          Row(
            children: [
              for (var i = 0; i < count; i++)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: i == selectedIndex,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onChanged(i),
                      child: Center(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (icons != null) ...[
                              TweenAnimationBuilder<Color?>(
                                duration: const Duration(milliseconds: 260),
                                tween: ColorTween(end: i == selectedIndex ? Colors.white : AppColors.textSecondary),
                                builder: (context, color, _) => Icon(icons![i], size: 17, color: color),
                              ),
                              const SizedBox(width: 7),
                            ],
                            Flexible(
                              child: AnimatedDefaultTextStyle(
                                duration: const Duration(milliseconds: 260),
                                style: TextStyle(
                                  fontFamily: 'Archivo',
                                  fontSize: fontSize,
                                  fontWeight: FontWeight.w700,
                                  color: i == selectedIndex ? Colors.white : AppColors.textSecondary,
                                ),
                                child: Text(labels[i], maxLines: 1, overflow: TextOverflow.ellipsis),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Search pill + the round ink filter button beside it.
class SearchWithFilter extends StatelessWidget {
  const SearchWithFilter({super.key, required this.field, required this.onFilter, this.filterActive = false});

  final Widget field;
  final VoidCallback onFilter;
  final bool filterActive;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: field),
        const SizedBox(width: 10),
        CircleIconButton(
          icon: Icons.tune_rounded,
          tooltip: 'Filter',
          size: 54,
          background: filterActive ? AppColors.accent : AppColors.primary,
          foreground: Colors.white,
          onTap: onFilter,
        ),
      ],
    );
  }
}

/// Decoration for the search pills on the home screens.
InputDecoration searchDecoration({required String hint, Widget? suffix}) {
  OutlineInputBorder border(Color color, [double width = 1]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(999),
    borderSide: BorderSide(color: color, width: width),
  );
  return InputDecoration(
    hintText: hint,
    prefixIcon: const Padding(
      padding: EdgeInsets.only(left: 16, right: 8),
      child: Icon(Icons.search_rounded, color: AppColors.textSecondary),
    ),
    prefixIconConstraints: const BoxConstraints(minWidth: 44),
    suffixIcon: suffix,
    contentPadding: const EdgeInsets.symmetric(vertical: 16),
    border: border(AppColors.border),
    enabledBorder: border(AppColors.border),
    focusedBorder: border(AppColors.primary, 1.6),
  );
}

/// Off-white rounded card with a hairline border - list rows, tiles.
class SurfaceCard extends StatelessWidget {
  const SurfaceCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(14),
    this.color = AppColors.surface,
    this.radius = 20,
    this.borderColor = AppColors.border,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final Color color;
  final double radius;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
      side: borderColor == null ? BorderSide.none : BorderSide(color: borderColor!),
    );
    return Material(
      color: color,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// Custom in-screen number pad from the sign-in screens (05/06).
class NumericKeypad extends StatelessWidget {
  const NumericKeypad({super.key, required this.onDigit, required this.onBackspace, this.enabled = true});

  final ValueChanged<String> onDigit;
  final VoidCallback onBackspace;
  final bool enabled;

  static const _letters = {
    '2': 'ABC',
    '3': 'DEF',
    '4': 'GHI',
    '5': 'JKL',
    '6': 'MNO',
    '7': 'PQRS',
    '8': 'TUV',
    '9': 'WXYZ',
  };

  @override
  Widget build(BuildContext context) {
    Widget key(String digit) {
      return Expanded(
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: enabled ? () => onDigit(digit) : null,
              child: SizedBox(
                height: 54,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(digit, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w500, height: 1.1)),
                    if (_letters[digit] != null)
                      Text(
                        _letters[digit]!,
                        style: const TextStyle(fontSize: 8.5, letterSpacing: 1.6, fontWeight: FontWeight.w600),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      color: AppColors.surface,
      padding: const EdgeInsets.fromLTRB(6, 8, 6, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(children: [key('1'), key('2'), key('3')]),
          Row(children: [key('4'), key('5'), key('6')]),
          Row(children: [key('7'), key('8'), key('9')]),
          Row(
            children: [
              const Expanded(child: SizedBox()),
              key('0'),
              Expanded(
                child: SizedBox(
                  height: 62,
                  child: IconButton(
                    tooltip: 'Delete',
                    onPressed: enabled ? onBackspace : null,
                    icon: const Icon(Icons.backspace_outlined, size: 24, color: AppColors.textPrimary),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The blush callout with a red arrow circle ("Sign in to apply in one
/// tap", "Switch to hiring").
class AccentCallout extends StatelessWidget {
  const AccentCallout({
    super.key,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.icon = Icons.arrow_forward,
  });

  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      onTap: onTap,
      color: AppColors.accentSoft,
      borderColor: null,
      padding: const EdgeInsets.fromLTRB(18, 16, 14, 16),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700)),
                const SizedBox(height: 3),
                Text(subtitle, style: const TextStyle(fontSize: 12.5, color: AppColors.accentDeep)),
              ],
            ),
          ),
          Container(
            width: 42,
            height: 42,
            decoration: const BoxDecoration(color: AppColors.accent, shape: BoxShape.circle),
            child: Icon(icon, color: Colors.white, size: 20),
          ),
        ],
      ),
    );
  }
}

/// Icon for a trade/category name - shared by the category grid, skill
/// chips and the post-a-job picker.
IconData iconForTrade(String name) {
  final value = name.toLowerCase();
  if (value.contains('electric')) return Icons.bolt_outlined;
  if (value.contains('plumb')) return Icons.plumbing_outlined;
  if (value.contains('driv') || value.contains('deliver') || value.contains('logistic')) {
    return Icons.local_shipping_outlined;
  }
  if (value.contains('paint')) return Icons.format_paint_outlined;
  if (value.contains('cook') || value.contains('chef') || value.contains('restaurant')) {
    return Icons.soup_kitchen_outlined;
  }
  if (value.contains('carpent') || value.contains('wood')) return Icons.carpenter_outlined;
  if (value.contains('clean') || value.contains('house')) return Icons.cleaning_services_outlined;
  if (value.contains('construct') || value.contains('mason')) return Icons.construction_outlined;
  if (value.contains('security') || value.contains('guard')) return Icons.security_outlined;
  if (value.contains('garden')) return Icons.yard_outlined;
  if (value.contains('retail') || value.contains('shop')) return Icons.storefront_outlined;
  return Icons.handyman_outlined;
}
