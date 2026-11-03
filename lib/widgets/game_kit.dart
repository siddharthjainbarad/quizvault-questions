/// Game-feel UI kit (QuizVault style). Screens build from these pieces only, so every
/// topic app looks and presses the same: chunky 3D buttons and tiles on a darker lip,
/// tinted rounded-square badges, uppercase section labels, gradient progress bars.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Darker (negative [amount]) or lighter (positive) variant of [c] in HSL.
/// Used for the 3D "lip" under buttons and tiles.
Color shade(Color c, double amount) {
  final hsl = HSLColor.fromColor(c);
  return hsl.withLightness((hsl.lightness + amount).clamp(0.0, 1.0)).toColor();
}

Color onColor(Color c) =>
    ThemeData.estimateBrightnessForColor(c) == Brightness.dark ? Colors.white : Colors.black87;

enum GameButtonStyle { primary, secondary, neutral }

/// Chunky "3D" button: a coloured face on a darker lip that sinks when pressed.
/// Use for every primary call-to-action.
class GameButton extends StatefulWidget {
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final GameButtonStyle style;

  /// Overrides the face colour (e.g. a subject colour). Foreground contrast is automatic.
  final Color? color;
  final bool expand;
  final double height;

  const GameButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.style = GameButtonStyle.primary,
    this.color,
    this.expand = true,
    this.height = 52,
  });

  static const double depth = 4;
  static const double radius = 16;

  @override
  State<GameButton> createState() => _GameButtonState();
}

class _GameButtonState extends State<GameButton> {
  bool _down = false;

  bool get _enabled => widget.onPressed != null;

  void _set(bool down) {
    if (_enabled && _down != down) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final (Color face, Color fg) = switch (widget.style) {
      _ when widget.color != null => (widget.color!, onColor(widget.color!)),
      GameButtonStyle.primary => (cs.primary, cs.onPrimary),
      GameButtonStyle.secondary => (cs.secondaryContainer, cs.onSecondaryContainer),
      GameButtonStyle.neutral => (cs.surfaceContainerHighest, cs.onSurface),
    };
    final fgColor = _enabled ? fg : cs.onSurface.withValues(alpha: 0.38);
    final lip = _enabled ? shade(face, -0.16) : Colors.transparent;
    const depth = GameButton.depth;
    final offset = _down ? depth : 0.0;
    final radius = BorderRadius.circular(GameButton.radius);

    return Semantics(
      button: true,
      enabled: _enabled,
      label: widget.label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _set(true),
        onTapUp: (_) => _set(false),
        onTapCancel: () => _set(false),
        onTap: _enabled
            ? () {
                HapticFeedback.lightImpact();
                widget.onPressed!();
              }
            : null,
        child: SizedBox(
          height: widget.height + depth,
          width: widget.expand ? double.infinity : null,
          child: Stack(
            children: [
              Positioned.fill(
                top: depth,
                child: DecoratedBox(decoration: BoxDecoration(color: lip, borderRadius: radius)),
              ),
              AnimatedPadding(
                duration: const Duration(milliseconds: 70),
                curve: Curves.easeOut,
                padding: EdgeInsets.only(top: offset, bottom: depth - offset),
                child: Container(
                  height: widget.height,
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  decoration: BoxDecoration(
                    borderRadius: radius,
                    gradient: _enabled
                        ? LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [shade(face, 0.05), face],
                          )
                        : null,
                    color: _enabled ? null : cs.onSurface.withValues(alpha: 0.12),
                  ),
                  child: Row(
                    mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (widget.icon != null) ...[
                        Icon(widget.icon, color: fgColor, size: 22),
                        const SizedBox(width: 8),
                      ],
                      Flexible(
                        child: Text(
                          widget.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                color: fgColor,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.2,
                              ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tappable card with the same chunky lip as [GameButton]; for list rows and tiles.
class GameSurface extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final Color? color;
  final double radius;
  final EdgeInsetsGeometry padding;

  const GameSurface({
    super.key,
    required this.child,
    this.onTap,
    this.color,
    this.radius = 18,
    this.padding = const EdgeInsets.all(12),
  });

  static const double depth = 4;

  @override
  State<GameSurface> createState() => _GameSurfaceState();
}

class _GameSurfaceState extends State<GameSurface> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final color = widget.color ?? cs.surfaceContainerHigh;
    final enabled = widget.onTap != null;
    final lip = enabled ? (_down ? 1.0 : GameSurface.depth) : 1.0;
    final radius = BorderRadius.circular(widget.radius);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 90),
      curve: Curves.easeOut,
      transform: Matrix4.translationValues(0, GameSurface.depth - lip, 0),
      decoration: BoxDecoration(
        color: color,
        borderRadius: radius,
        boxShadow: [
          BoxShadow(color: shade(color, -0.1).withValues(alpha: enabled ? 1 : 0.5), offset: Offset(0, lip)),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: radius,
          onTap: widget.onTap,
          onHighlightChanged: enabled ? (v) => setState(() => _down = v) : null,
          child: Padding(padding: widget.padding, child: widget.child),
        ),
      ),
    );
  }
}

/// Uppercase label above every group of content.
class SectionLabel extends StatelessWidget {
  final String text;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;

  const SectionLabel(this.text, {super.key, this.trailing, this.padding = const EdgeInsets.fromLTRB(4, 20, 4, 8)});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: padding,
      child: Row(
        children: [
          Expanded(
            child: Text(
              text.toUpperCase(),
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1.1, color: cs.onSurfaceVariant),
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// Rounded-square tinted badge holding an icon or short text (e.g. a chapter number).
class IconBadge extends StatelessWidget {
  final IconData? icon;
  final String? text;
  final Color tint;
  final double size;

  /// Solid fill instead of a 14% tint (e.g. a completed chapter).
  final bool filled;

  const IconBadge({super.key, this.icon, this.text, required this.tint, this.size = 44, this.filled = false})
      : assert(icon != null || text != null);

  @override
  Widget build(BuildContext context) {
    final fg = filled ? onColor(tint) : tint;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: filled ? tint : tint.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      alignment: Alignment.center,
      child: icon != null
          ? Icon(icon, size: size * 0.52, color: fg)
          : Text(text!, style: TextStyle(fontSize: size * 0.38, fontWeight: FontWeight.w800, color: fg)),
    );
  }
}

/// Pill progress bar with a glowing gradient fill.
class GameProgressBar extends StatelessWidget {
  final double value;
  final Color color;
  final double height;

  const GameProgressBar({super.key, required this.value, required this.color, this.height = 10});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      height: height,
      decoration: BoxDecoration(color: cs.surfaceContainerHighest, borderRadius: BorderRadius.circular(height)),
      alignment: Alignment.centerLeft,
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: value.clamp(0.0, 1.0)),
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeOutCubic,
        builder: (_, v, __) => FractionallySizedBox(
          widthFactor: v,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(height),
              gradient: LinearGradient(colors: [shade(color, 0.12), color]),
              boxShadow: [BoxShadow(color: color.withValues(alpha: 0.35), blurRadius: 6)],
            ),
          ),
        ),
      ),
    );
  }
}

/// Small rounded pill: icon + bold value (e.g. "✓ 12").
class StatPill extends StatelessWidget {
  final IconData icon;
  final String value;
  final Color? color;

  const StatPill({super.key, required this.icon, required this.value, this.color});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final c = color ?? cs.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(color: cs.surfaceContainerHigh, borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: c),
          const SizedBox(width: 6),
          Text(value, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: cs.onSurface)),
        ],
      ),
    );
  }
}

/// Loading indicator: a pulsing icon with three dots orbiting it in theme colours.
class GameLoader extends StatefulWidget {
  final double size;
  final IconData icon;

  const GameLoader({super.key, this.size = 72, this.icon = Icons.menu_book_rounded});

  @override
  State<GameLoader> createState() => _GameLoaderState();
}

class _GameLoaderState extends State<GameLoader> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final s = widget.size;
    final still = MediaQuery.of(context).disableAnimations;
    final dots = [cs.primary, cs.tertiary, cs.secondary];
    return Semantics(
      label: 'Loading',
      child: SizedBox.square(
        dimension: s,
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, __) {
            final v = still ? 0.0 : _c.value;
            return Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  width: s * 0.62,
                  height: s * 0.62,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: cs.primaryContainer),
                ),
                Transform.scale(
                  scale: 1 + 0.08 * math.sin(v * math.pi * 2),
                  child: Icon(widget.icon, size: s * 0.36, color: cs.onPrimaryContainer),
                ),
                for (var i = 0; i < dots.length; i++) _dot(s, v + i / dots.length, dots[i]),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _dot(double s, double t, Color color) {
    final angle = t * math.pi * 2 - math.pi / 2;
    final r = s * 0.42, d = s * 0.14;
    return Transform.translate(
      offset: Offset(math.cos(angle) * r, math.sin(angle) * r),
      child: Container(width: d, height: d, decoration: BoxDecoration(shape: BoxShape.circle, color: color)),
    );
  }
}
