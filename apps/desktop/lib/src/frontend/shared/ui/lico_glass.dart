import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import 'package:licoup/src/frontend/appearance/layout_glass.dart';
import 'package:licoup/src/frontend/appearance/design_inspector.dart';
import 'package:licoup/src/frontend/appearance/design_styles.dart';
import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/frontend/shared/ui/continuous_stroke.dart';
import 'package:licoup/src/frontend/shared/ui/glass_lens.dart';
import 'package:licoup/src/frontend/shared/ui/lico_window_ground.dart';
import 'package:licoup/src/frontend/shared/ui/lico_motion.dart';
import 'package:licoup/src/frontend/shared/ui/messaging_desktop_tokens.dart';
import 'package:licoup/src/frontend/shared/ui/theme_colors.dart';

/// Size of a glass slab. Large surfaces are thicker (more blur, more fill).
enum LicoGlassSize { small, large }

/// Saturate + contrast with brightness held at 1. Applied after blur so the
/// backdrop reads as luminous glass rather than a grey veil.
const ColorFilter _glassLuminosity = ColorFilter.matrix(DsGlass.luminosity);

/// Control-layer Liquid Glass: shadows, optional lensed blur, luminosity
/// fill, then a thin, softly lit rim in the foreground. Content-layer
/// cards must not use this widget.
///
/// Light presets are paper, not glass: a translucent wash over cream only
/// greys it. The same slab there is an opaque raised surface inside a
/// hairline, with no backdrop read and no specular rim.
class LicoGlass extends StatefulWidget {
  const LicoGlass({
    super.key,
    required this.child,
    required this.borderRadius,
    required this.fill,
    this.ambientFill,
    this.shadows,
    this.size = LicoGlassSize.small,
    this.readBackdrop = false,
    this.blurSigma,
    this.slots = GlassSlots.defaults,
    this.debugBlurRole,
    this.debugMaterial,
    this.drawRim = true,
    this.trackLight = false,
    this.gelPress = false,
    this.pressed = false,
    this.chroma = false,
    this.focused = false,
    this.allowBackdropOverAmbient = false,
    this.focusColor,
    this.focusWidth = DsGlass.focusWidth,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final Color fill;

  /// Translucent wash for surfaces whose ambient ground already softens
  /// the backdrop. Other surfaces retain the usual smoke base.
  final Color? ambientFill;
  final List<BoxShadow>? shadows;
  final LicoGlassSize size;
  final bool readBackdrop;
  final double? blurSigma;
  final GlassSlots slots;
  final String? debugBlurRole;

  /// Diagnostic identity of a material with fill, ambientFill and blur.
  final String? debugMaterial;
  final bool drawRim;
  final bool trackLight;
  final bool gelPress;
  final bool pressed;
  final bool chroma;
  final bool focused;

  /// Small interactive popovers (model pickers, placement menus) keep their
  /// frosted read even over an animated ambient ground: they are compact,
  /// short-lived, and modal in practice, so the blur cost is negligible.
  final bool allowBackdropOverAmbient;
  final Color? focusColor;
  final double focusWidth;

  /// Resting light comes from above-left (east is zero, clockwise is positive).
  static const restLightAngle = -135 * math.pi / 180;

  @override
  State<LicoGlass> createState() => _LicoGlassState();
}

class _LicoGlassState extends State<LicoGlass>
    with TickerProviderStateMixin
    implements DesignTraceTarget {
  String? _blurRole;
  String? _fillRole;
  int? _renderedArgb;
  double? _effectiveBlur;
  String? _bypass;
  @override
  Map<String, Object>? debugDesignDecision(String id) {
    final matchesFill = DesignStyles.uses(_fillRole, id);
    if (!matchesFill && !DesignStyles.uses(_blurRole, id)) return null;
    return {
      'component': 'LicoGlass',
      'id': id,
      'binding': ?(matchesFill ? _fillRole : _blurRole),
      'renderedArgb': ?_renderedArgb,
      'effectiveBlur': ?_effectiveBlur,
      'fallback': ?_bypass,
    };
  }

  static const _flexX = DsGlass.flexX;
  static const _flexY = DsGlass.flexY;

  late final AnimationController _light;
  late final AnimationController _press;
  final GlobalKey _hoverKey = GlobalKey();
  Size? _slabSize;
  GlassLensFilter? _lens;
  ({double radius, double displace, double chroma})? _lensParameters;
  double _fromAngle = LicoGlass.restLightAngle;
  double _toAngle = LicoGlass.restLightAngle;

  @override
  void initState() {
    super.initState();
    _light = AnimationController(vsync: this, duration: LicoMotion.short)
      ..value = 1;
    _press = AnimationController(
      vsync: this,
      duration: LicoMotion.micro,
      value: widget.pressed ? 1 : 0,
    );
    if (GlassLens.isSupported) {
      unawaited(
        GlassLens.ensureLoaded().then((_) {
          if (mounted) setState(() {});
        }),
      );
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _press.duration = context.motion(LicoMotion.micro);
    _light.duration = context.motion(LicoMotion.short);
  }

  @override
  void didUpdateWidget(LicoGlass oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.pressed != oldWidget.pressed) {
      if (widget.pressed) {
        _press.forward();
      } else {
        _press.reverse();
      }
    }
  }

  @override
  void dispose() {
    _lens?.dispose();
    _light.dispose();
    _press.dispose();
    super.dispose();
  }

  double get _angle {
    final t = Curves.easeOutCubic.transform(_light.value);
    return _fromAngle + (_toAngle - _fromAngle) * t;
  }

  void _aim(double next, {required bool animate}) {
    var target = next;
    var delta = target - _angle;
    while (delta > math.pi) {
      target -= 2 * math.pi;
      delta = target - _angle;
    }
    while (delta < -math.pi) {
      target += 2 * math.pi;
      delta = target - _angle;
    }
    if (!animate) {
      _fromAngle = target;
      _toAngle = target;
      _light.value = 1;
      setState(() {});
      return;
    }
    _fromAngle = _angle;
    _toAngle = target;
    _light
      ..duration = context.motion(LicoMotion.short)
      ..forward(from: 0);
  }

  Color _resolvedFill({required bool liftOpacity}) {
    if (!liftOpacity || widget.fill.a >= DsGlass.contrastCeiling) {
      return widget.fill;
    }
    return widget.fill.withValues(
      alpha:
          (widget.fill.a +
                  (DsGlass.contrastCeiling - widget.fill.a) *
                      DsGlass.contrastLift)
              .clamp(0.0, DsGlass.contrastCeiling),
    );
  }

  void _captureSlabSize(BuildContext context) {
    if (!GlassLens.isSupported) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final box = context.findRenderObject();
      if (box is! RenderBox || !box.hasSize) return;
      if (_slabSize == box.size) return;
      setState(() => _slabSize = box.size);
    });
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final highContrast = MediaQuery.highContrastOf(context);
    // Flutter 3.44 does not expose Reduce Transparency. Increased Contrast
    // is the accessible-material switch we can honor: skip lensing, lift fill.
    final reduceTransparency = highContrast;
    final colors = context.licoColors;
    final isDark = colors.isDark;
    // Spec §9: no live blur over animated content — when the owning ground
    // animates its ambient layer, this slab drops the backdrop filter and
    // re-grounds the wash on the smoke base instead of lifting its alpha
    // (a lifted white wash reads as a grey slab).
    final ambientAnimates =
        LicoWindowGroundScope.animatesAmbientOf(context) &&
        !highContrast &&
        !widget.allowBackdropOverAmbient;
    final fill = !isDark
        ? Color.alphaBlend(widget.fill, colors.surfaceRaised)
        : ambientAnimates
        ? widget.ambientFill ??
              Color.alphaBlend(widget.fill, DsGlass.ambientBase)
        : _resolvedFill(liftOpacity: reduceTransparency);
    final blur =
        widget.blurSigma ??
        (widget.size == LicoGlassSize.large
            ? GlassSlots.of(
                context,
                'largeFallback',
              ).value('blur', context.designStyles.glassStandardBlur)
            : GlassSlots.of(
                context,
                'smallFallback',
              ).value('blur', context.designStyles.glassSmallBlur));

    final useBackdrop =
        widget.readBackdrop &&
        blur > 0 &&
        fill.a < DsGlass.opaqueCutoff &&
        !reduceTransparency &&
        !ambientAnimates;
    assert(() {
      final group = widget.debugMaterial;
      _fillRole = group == null
          ? null
          : ambientAnimates && widget.ambientFill != null
          ? '$group.ambientFill'
          : '$group.fill';
      _renderedArgb = fill.toARGB32();
      _blurRole = group != null
          ? '$group.blur'
          : widget.debugBlurRole ??
                (widget.blurSigma != null
                    ? null
                    : widget.size == LicoGlassSize.large
                    ? 'glass.standardBlur'
                    : 'glass.smallBlur');
      _effectiveBlur = useBackdrop ? blur : 0;
      _bypass = useBackdrop
          ? null
          : !widget.readBackdrop
          ? 'backdrop disabled'
          : highContrast
          ? 'high contrast'
          : ambientAnimates
          ? 'animated ground'
          : blur <= 0
          ? 'zero blur'
          : 'opaque fill';
      return true;
    }());
    ImageFilter filter = ImageFilter.blur(sigmaX: 0, sigmaY: 0);
    if (useBackdrop) {
      filter = ImageFilter.blur(
        sigmaX: blur,
        sigmaY: blur,
        tileMode: TileMode.clamp,
      );
      final size = _slabSize;
      if (size != null &&
          size.width > 0 &&
          size.height > 0 &&
          GlassLens.isSupported) {
        final parameters = (
          radius: _uniformRadius(widget.borderRadius, size),
          displace: widget.size == LicoGlassSize.large
              ? DsGlass.lensLarge
              : DsGlass.lensSmall,
          chroma: widget.chroma ? DsGlass.chroma : 0.0,
        );
        if (_lens == null || _lensParameters != parameters) {
          _lens?.dispose();
          _lens = GlassLens.createFilter(
            size: size,
            radius: parameters.radius,
            displace: parameters.displace,
            chroma: parameters.chroma,
          );
          _lensParameters = parameters;
        }
        final lens = _lens;
        if (lens != null) {
          filter = ImageFilter.compose(inner: lens.filter, outer: filter);
        }
      }
      filter = ImageFilter.compose(inner: filter, outer: _glassLuminosity);
    }
    final inner = BackdropFilter(
      enabled: useBackdrop,
      filter: filter,
      child: ColoredBox(color: fill, child: widget.child),
    );

    Widget slab = ClipRRect(
      borderRadius: widget.borderRadius,
      clipBehavior: Clip.antiAlias,
      child: Builder(
        builder: (context) {
          _captureSlabSize(context);
          return inner;
        },
      ),
    );

    // Keep the child at the same element position as interaction and
    // accessibility settings change. Replacing wrappers would close an
    // EditableText connection and discard descendant state on focus.
    final rimWidth = widget.slots.value(
      'glassEdgeRimWidth',
      MessagingDesktopMetrics.glassEdgeRimWidth,
    );
    final rimHi = MessagingDesktopMetrics.glassEdgeRimHi(
      isDark: isDark,
      slots: widget.slots,
    );
    final rimLo = MessagingDesktopMetrics.glassEdgeRimLo(
      isDark: isDark,
      slots: widget.slots,
    );
    slab = AnimatedBuilder(
      animation: _light,
      builder: (context, child) => CustomPaint(
        foregroundPainter:
            isDark && widget.drawRim && !widget.focused && !highContrast
            ? GlassSpecularRimPainter(
                borderRadius: widget.borderRadius,
                rimWidth: rimWidth,
                lightAngle: widget.trackLight && !reduceMotion
                    ? _angle
                    : LicoGlass.restLightAngle,
                rimHi: rimHi,
                rimLo: rimLo,
              )
            : null,
        child: child,
      ),
      child: slab,
    );

    final trackLight = widget.trackLight && !reduceMotion;
    slab = MouseRegion(
      key: _hoverKey,
      opaque: trackLight,
      onHover: trackLight
          ? (event) {
              final box = _hoverKey.currentContext?.findRenderObject();
              if (box is! RenderBox || !box.hasSize) return;
              final center = box.size.center(Offset.zero);
              final local = event.localPosition;
              _aim(
                math.atan2(local.dy - center.dy, local.dx - center.dx),
                animate: false,
              );
            }
          : null,
      onExit: trackLight
          ? (_) => _aim(LicoGlass.restLightAngle, animate: true)
          : null,
      child: slab,
    );

    final BorderSide interactionSide;
    if (widget.focused && widget.focusColor != null && widget.focusWidth > 0) {
      interactionSide = BorderSide(
        color: widget.focusColor!,
        width: widget.focusWidth,
      );
    } else if (highContrast && widget.drawRim) {
      interactionSide = BorderSide(color: isDark ? Colors.white : Colors.black);
    } else if (!isDark && widget.drawRim) {
      interactionSide = BorderSide(color: colors.line);
    } else {
      interactionSide = BorderSide.none;
    }
    slab = DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: ShapeDecoration(
        shape: ContinuousRoundedBorder(
          borderRadius: widget.borderRadius,
          side: interactionSide,
        ),
      ),
      child: slab,
    );
    slab = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: widget.borderRadius,
        boxShadow: widget.shadows,
      ),
      child: slab,
    );
    slab = AnimatedBuilder(
      animation: _press,
      builder: (context, child) {
        final value = widget.gelPress && !reduceMotion
            ? LicoMotion.emphasized.transform(_press.value)
            : 0.0;
        return Transform.scale(
          scaleX: 1 + (_flexX - 1) * value,
          scaleY: 1 + (_flexY - 1) * value,
          child: child,
        );
      },
      child: slab,
    );

    return slab;
  }

  double _uniformRadius(BorderRadius radius, Size size) {
    final resolved = radius.topLeft.x;
    return math.min(resolved, math.min(size.width, size.height) / 2);
  }
}

/// Foreground edge light fades broadly toward the far side. Its brightness
/// varies continuously along straight edges and corners without a bright pole.
class GlassEdgeLight extends StatelessWidget {
  const GlassEdgeLight({
    super.key,
    required this.borderRadius,
    required this.child,
    this.drawRim = true,
    this.lightAngle = LicoGlass.restLightAngle,
    this.rimWidth = MessagingDesktopMetrics.glassEdgeRimWidth,
    this.rimHi,
    this.rimLo,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final bool drawRim;
  final double lightAngle;
  final double rimWidth;
  final Color? rimHi;
  final Color? rimLo;

  @override
  Widget build(BuildContext context) {
    if (!drawRim || rimWidth <= 0) return child;
    final isDark = context.licoColors.isDark;
    return CustomPaint(
      foregroundPainter: GlassSpecularRimPainter(
        borderRadius: borderRadius,
        rimWidth: rimWidth,
        lightAngle: lightAngle,
        rimHi: rimHi ?? MessagingDesktopMetrics.glassEdgeRimHi(isDark: isDark),
        rimLo: rimLo ?? MessagingDesktopMetrics.glassEdgeRimLo(isDark: isDark),
      ),
      child: child,
    );
  }
}

class GlassSpecularRimPainter extends CustomPainter {
  const GlassSpecularRimPainter({
    required this.borderRadius,
    required this.rimHi,
    required this.rimLo,
    required this.lightAngle,
    this.rimWidth = DsGlass.rimWidth,
  });

  final BorderRadius borderRadius;
  final Color rimHi;
  final Color rimLo;
  final double lightAngle;
  final double rimWidth;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || rimWidth <= 0) return;
    final rect = Offset.zero & size;
    final outer = borderRadius.toRRect(rect).scaleRadii();
    final inner = outer.deflate(rimWidth);
    if (inner.width <= 0 || inner.height <= 0) return;
    // Project the entire slab onto the light direction. A broad ramp avoids
    // the concentrated bright pole a conic gradient creates on long edges.
    final dx = math.cos(lightAngle);
    final dy = math.sin(lightAngle);
    final extent = dx.abs() * size.width + dy.abs() * size.height;
    final direction = Alignment(
      dx * extent / size.width,
      dy * extent / size.height,
    );
    final shader = LinearGradient(
      begin: -direction,
      end: direction,
      colors: [rimLo, rimHi],
    ).createShader(rect);
    canvas.drawDRRect(
      outer,
      inner,
      Paint()
        ..isAntiAlias = true
        ..style = PaintingStyle.fill
        ..shader = shader,
    );
  }

  @override
  bool shouldRepaint(GlassSpecularRimPainter oldDelegate) =>
      oldDelegate.borderRadius != borderRadius ||
      oldDelegate.rimHi != rimHi ||
      oldDelegate.rimLo != rimLo ||
      oldDelegate.lightAngle != lightAngle ||
      oldDelegate.rimWidth != rimWidth;
}
