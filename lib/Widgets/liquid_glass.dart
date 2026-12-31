/// The liquid glass look: a soft coloured background, panels that blur and
/// brighten what is behind them, and a floating navigation bar.
library;

import 'dart:ui';

import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

/// Blurs the background and makes its colours richer, as thick glass does.
ImageFilter _glassFilter(double blur) {
  const s = 1.6; // saturation
  const r = 0.213 * (1 - s), g = 0.715 * (1 - s), b = 0.072 * (1 - s);
  return ImageFilter.compose(
    outer: const ColorFilter.matrix(<double>[
      r + s, g, b, 0, 0, //
      r, g + s, b, 0, 0,
      r, g, b + s, 0, 0,
      0, 0, 0, 1, 0,
    ]),
    inner: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
  );
}

/// A see-through panel with a lit edge.
///
/// With the device's high contrast setting on it is drawn solid instead.
class LiquidGlass extends StatelessWidget {
  final Widget child;
  final double radius;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;

  /// Colours the glass, for example blue for a suggestion
  final Color? tint;

  /// Light or dark glass. Follows the theme if not given.
  final Brightness? brightness;

  /// Fainter glass, for something that is done or less important
  final bool faded;

  /// Set for glass that lies over other glass, such as a bar, so that it blurs
  /// the panels below it too.
  final bool floating;

  const LiquidGlass({
    super.key,
    required this.child,
    this.radius = 20,
    this.padding,
    this.margin,
    this.tint,
    this.brightness,
    this.faded = false,
    this.floating = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = (brightness ?? theme.brightness) == Brightness.dark;
    final solid = MediaQuery.highContrastOf(context);
    final shape = BorderRadius.circular(radius);

    final base = isDark ? const Color(0xFF9CC9E0) : Colors.white;
    final strength = faded ? 0.5 : 1.0;
    var fill = [
      base.withValues(alpha: (isDark ? 0.20 : 0.72) * strength),
      base.withValues(alpha: (isDark ? 0.09 : 0.46) * strength),
    ];
    if (tint != null) {
      final wash = tint!.withValues(alpha: isDark ? 0.24 : 0.20);
      fill = [for (final c in fill) Color.alphaBlend(wash, c)];
    }
    if (solid) {
      final surface = isDark ? const Color(0xFF12202B) : Colors.white;
      fill = [surface, surface];
    }

    final panel = CustomPaint(
      foregroundPainter: _RimPainter(radius: radius, isDark: isDark),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: fill,
          ),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: Padding(padding: padding ?? EdgeInsets.zero, child: child),
        ),
      ),
    );
    final filter = _glassFilter(floating ? 14 : 18);

    return Padding(
      padding: margin ?? EdgeInsets.zero,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: shape,
          boxShadow: [
            // Only around the panel: a normal shadow would show through it.
            BoxShadow(
              color: isDark
                  ? Colors.black.withValues(alpha: 0.35)
                  : const Color(0xFF1B4A66).withValues(alpha: 0.16),
              blurRadius: 14,
              blurStyle: BlurStyle.outer,
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: shape,
          child: solid
              ? panel
              : floating
                  ? BackdropFilter(filter: filter, child: panel)
                  : BackdropFilter.grouped(filter: filter, child: panel),
        ),
      ),
    );
  }
}

/// Light caught on the edge of the glass: bright at the top left, fading along
/// the sides and returning at the bottom right.
class _RimPainter extends CustomPainter {
  final double radius;
  final bool isDark;

  const _RimPainter({required this.radius, required this.isDark});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    const width = 1.4;
    Color light(double alpha) => Colors.white.withValues(alpha: alpha);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        rect.deflate(width / 2),
        Radius.circular(radius - width / 2),
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? [light(0.60), light(0.10), light(0.06), light(0.34)]
              : [light(1), light(0.45), light(0.35), light(0.95)],
          stops: const [0, 0.35, 0.65, 1],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_RimPainter old) =>
      old.radius != radius || old.isDark != isDark;
}

/// The coloured light behind every page. Glass needs something to show
/// through it.
class LiquidBackground extends StatelessWidget {
  final Widget child;

  const LiquidBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        Positioned.fill(
          child: RepaintBoundary(
            child: CustomPaint(painter: _LightPainter(isDark)),
          ),
        ),
        // The panels of a page share one blur, which keeps long lists smooth.
        BackdropGroup(child: child),
      ],
    );
  }
}

class _LightPainter extends CustomPainter {
  final bool isDark;

  const _LightPainter(this.isDark);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..color = isDark ? const Color(0xFF0A151E) : const Color(0xFFE6F2FA),
    );
    // Centre, radius (of the longer side) and colour
    final lights = isDark
        ? const [
            (Alignment(-0.9, -0.85), 0.50, Color(0xB32A7FA3)),
            (Alignment(1.0, -0.25), 0.42, Color(0x99384A9E)),
            (Alignment(-0.8, 0.45), 0.42, Color(0x801F7F86)),
            (Alignment(0.9, 1.0), 0.48, Color(0x993A5FA8)),
          ]
        : const [
            (Alignment(-0.9, -0.85), 0.50, Color(0xE68FD0EE)),
            (Alignment(1.0, -0.25), 0.42, Color(0xCCBFC4F7)),
            (Alignment(-0.8, 0.45), 0.42, Color(0xCCA8E6DD)),
            (Alignment(0.9, 1.0), 0.48, Color(0xE69CCBF2)),
          ];
    for (final (at, reach, color) in lights) {
      final circle = Rect.fromCircle(
        center: at.alongSize(size),
        radius: size.longestSide * reach,
      );
      canvas.drawRect(
        rect,
        Paint()
          ..shader = RadialGradient(
            colors: [color, color.withValues(alpha: 0)],
          ).createShader(circle),
      );
    }
  }

  @override
  bool shouldRepaint(_LightPainter old) => old.isDark != isDark;
}

/// Puts [LiquidBackground] behind every page, so screens stay see-through and
/// don't each need to add it.
class LiquidPageTransitions extends PageTransitionsBuilder {
  final PageTransitionsBuilder transition;

  const LiquidPageTransitions(this.transition);

  static const theme = PageTransitionsTheme(builders: {
    TargetPlatform.android:
        LiquidPageTransitions(FadeForwardsPageTransitionsBuilder()),
    TargetPlatform.iOS:
        LiquidPageTransitions(CupertinoPageTransitionsBuilder()),
    TargetPlatform.macOS:
        LiquidPageTransitions(CupertinoPageTransitionsBuilder()),
    TargetPlatform.windows: LiquidPageTransitions(ZoomPageTransitionsBuilder()),
    TargetPlatform.linux: LiquidPageTransitions(ZoomPageTransitionsBuilder()),
    TargetPlatform.fuchsia: LiquidPageTransitions(ZoomPageTransitionsBuilder()),
  });

  @override
  Duration get transitionDuration => transition.transitionDuration;

  @override
  Duration get reverseTransitionDuration =>
      transition.reverseTransitionDuration;

  @override
  DelegatedTransitionBuilder? get delegatedTransition =>
      transition.delegatedTransition;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) =>
      transition.buildTransitions(route, context, animation, secondaryAnimation,
          LiquidBackground(child: child));
}

/// A floating glass bar with a drop of brighter glass that slides to the
/// selected item.
class LiquidNavBar extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;
  final List<BottomNavigationBarItem> items;

  const LiquidNavBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
    required this.items,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final onSurface = theme.colorScheme.onSurface;
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: LiquidGlass(
        radius: 32,
        floating: true,
        padding: const EdgeInsets.all(5),
        child: Stack(
          children: [
            Positioned.fill(
              child: AnimatedAlign(
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 380),
                curve: Curves.easeOutBack,
                alignment: Alignment(
                    items.length < 2
                        ? 0
                        : currentIndex * 2 / (items.length - 1) - 1,
                    0),
                child: FractionallySizedBox(
                  widthFactor: 1 / items.length,
                  heightFactor: 1,
                  child: CustomPaint(
                    foregroundPainter: _RimPainter(
                      radius: 27,
                      isDark: theme.brightness == Brightness.dark,
                    ),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(27),
                        color:
                            theme.colorScheme.primary.withValues(alpha: 0.22),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            // The bar already keeps clear of the bottom of the screen.
            MediaQuery.removePadding(
              context: context,
              removeBottom: true,
              removeLeft: true,
              removeRight: true,
              child: Theme(
                data: theme.copyWith(
                  splashColor: Colors.transparent,
                  highlightColor: Colors.transparent,
                ),
                child: BottomNavigationBar(
                  items: items,
                  currentIndex: currentIndex,
                  onTap: onTap,
                  type: BottomNavigationBarType.fixed,
                  backgroundColor: Colors.transparent,
                  elevation: 0,
                  selectedItemColor: onSurface,
                  unselectedItemColor: onSurface.withValues(alpha: 0.65),
                  selectedFontSize: 12,
                  showUnselectedLabels: MediaQuery.sizeOf(context).width >= 600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The round glass + button of a list page.
class GlassAddButton extends StatelessWidget {
  final VoidCallback onPressed;
  final String tooltip;

  const GlassAddButton({
    super.key,
    required this.onPressed,
    required this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return LiquidGlass(
      radius: 30,
      floating: true,
      tint: scheme.primary,
      child: IconButton(
        onPressed: onPressed,
        tooltip: tooltip,
        iconSize: 30,
        padding: const EdgeInsets.all(15),
        color: scheme.onSurface,
        icon: const Icon(Icons.add_rounded),
      ),
    );
  }
}
