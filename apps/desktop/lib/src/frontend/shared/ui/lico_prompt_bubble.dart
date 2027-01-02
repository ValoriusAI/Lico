import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'package:licoup/src/frontend/appearance/layout_glass.dart';
import 'package:licoup/src/frontend/appearance/design_styles.dart';
import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/frontend/shared/ui/continuous_stroke.dart';
import 'package:licoup/src/frontend/shared/ui/lico_content_spacing.dart';
import 'package:licoup/src/frontend/shared/ui/lico_glass.dart';
import 'package:licoup/src/frontend/shared/ui/lico_glass_region.dart';
import 'package:licoup/src/frontend/shared/ui/lico_loading_indicator.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';

enum LicoPromptActionKind { deny, secondary, primary }

final class LicoPromptAction {
  const LicoPromptAction({
    required this.label,
    this.kind = LicoPromptActionKind.secondary,
    this.onPressed,
    this.key,
  });

  final String label;
  final LicoPromptActionKind kind;

  /// Null while the decision cannot be taken.
  final VoidCallback? onPressed;
  final Key? key;
}

/// All prompt sources share the same themed surface. Light keeps the pressed
/// waffle texture. Dark uses conversation glass and reserves color for content.
class LicoPromptBubble extends StatelessWidget {
  const LicoPromptBubble({
    super.key,
    required this.child,
    this.leading,
    this.actions = const [],
    this.busy = false,
    this.embedded = false,
  });

  static const double maxWidth = DsPrompt.width;
  static const double _cardRadius = DsPrompt.radius;
  static const double _inlineWidth = DsPrompt.inlineWidth;
  static const double gap = LicoContentSpacing.compact;

  final Widget child;
  final Widget? leading;
  final List<LicoPromptAction> actions;
  final bool busy;
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    final layout = colors.isDark
        ? DsPromptDarkLayout.style
        : DsPromptLayout.style;
    final actionStyle = colors.isDark
        ? DsPromptDarkAction.style
        : DsPromptAction.style;
    final body = leading == null && !busy
        ? child
        : Row(
            children: [
              _tile(colors, layout.leadingExtent, layout.busySize),
              SizedBox(width: layout.leadingGap),
              Expanded(child: child),
            ],
          );
    // A button text style replaces the theme's, so it restates the family.
    final family = Theme.of(context).textTheme.bodyMedium;
    final label = TextStyle(
      fontFamily: family?.fontFamily,
      fontFamilyFallback: family?.fontFamilyFallback,
      fontSize: actionStyle.fontSize,
      fontWeight: actionStyle.weight,
      height: actionStyle.lineHeight,
    );
    final buttons = [
      for (final action in actions)
        _button(colors, label, action, actionStyle.radius, actionStyle.padding),
    ];
    final content = buttons.isEmpty
        ? body
        : LayoutBuilder(
            builder: (context, constraints) {
              final inline =
                  buttons.length <= 2 &&
                  constraints.maxWidth + DsPrompt.inlineAllowance >=
                      MediaQuery.textScalerOf(context).scale(_inlineWidth);
              if (inline) {
                return Row(
                  children: [
                    Expanded(child: body),
                    for (final (index, button) in buttons.indexed)
                      Padding(
                        padding: EdgeInsets.only(
                          left: index == 0
                              ? DsPrompt.firstActionGap
                              : DsPrompt.nextActionGap,
                        ),
                        child: button,
                      ),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  body,
                  const SizedBox(height: DsPrompt.stackGap),
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: DsPrompt.wrapGap,
                    runSpacing: DsPrompt.wrapRunGap,
                    children: buttons,
                  ),
                ],
              );
            },
          );
    // Embedded approvals borrow the run card's surface. In particular, they
    // must never acquire a second backdrop or the standalone width cap.
    if (embedded) return content;
    final highContrast = MediaQuery.highContrastOf(context);
    final styles = context.designStyles;
    final glass = highContrast ? styles.promptContrast : styles.promptGlass;
    final slots = LayoutGlass.of(context).role(styles, 'prompt');
    final radius = BorderRadius.circular(
      colors.isDark ? slots.value('radius', _cardRadius) : _cardRadius,
    );
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: maxWidth),
      child: colors.isDark
          ? LicoGlassRegion(
              borderRadius: radius,
              softens: false,
              child: LicoGlass(
                borderRadius: radius,
                size: LicoGlassSize.large,
                fill: slots.value('fill', glass.fill),
                ambientFill: slots.value('ambientFill', glass.ambientFill),
                slots: slots,
                readBackdrop: true,
                trackLight: true,
                blurSigma: slots.value('blur', glass.blur),
                debugMaterial: glass.binding,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient:
                        highContrast ||
                            !slots.value('sheenEnabled', glass.sheenEnabled)
                        ? null
                        : LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              slots.value('sheenStart', glass.sheenStart),
                              slots.value('sheenMiddle', glass.sheenMiddle),
                              slots.value('sheenEnd', glass.sheenEnd),
                            ],
                            stops: [
                              0,
                              slots.value('sheenStop', glass.sheenStop),
                              1,
                            ],
                          ),
                  ),
                  child: Padding(padding: layout.padding, child: content),
                ),
              ),
            )
          : ClipPath.shape(
              shape: ContinuousRoundedBorder(borderRadius: radius),
              child: DecoratedBox(
                decoration: continuousHairlineDecoration(
                  color: colors.accentSurface,
                  borderRadius: radius,
                  stroke: colors.accentBorder,
                ),
                child: CustomPaint(
                  painter: _PromptWafflePainter(
                    colors.accent.withValues(alpha: DsPromptPaper.grooveAlpha),
                  ),
                  child: Padding(padding: layout.padding, child: content),
                ),
              ),
            ),
    );
  }

  Widget _tile(LicoThemeColors colors, double extent, double busySize) {
    final ink = colors.isDark ? colors.warning : colors.accent;
    if (colors.isDark) {
      return SizedBox.square(
        dimension: extent,
        child: Center(
          child: busy
              ? LicoLoadingIndicator(size: busySize, color: ink)
              : IconTheme.merge(
                  data: IconThemeData(color: ink),
                  child: leading!,
                ),
        ),
      );
    }
    return Container(
      width: extent,
      height: extent,
      alignment: Alignment.center,
      decoration: ShapeDecoration(
        color: colors.surface,
        shape: ContinuousRoundedBorder(
          borderRadius: BorderRadius.circular(DsPrompt.controlRadius),
          side: BorderSide(color: colors.line),
        ),
      ),
      child: busy
          ? LicoLoadingIndicator(
              size: busySize,
              strokeWidth: DsPrompt.paperBusyStroke,
              color: ink,
            )
          : IconTheme.merge(
              data: IconThemeData(color: ink),
              child: leading!,
            ),
    );
  }

  Widget _button(
    LicoThemeColors colors,
    TextStyle label,
    LicoPromptAction action,
    double buttonRadius,
    EdgeInsets padding,
  ) {
    final shape = ContinuousRoundedBorder(
      borderRadius: BorderRadius.circular(buttonRadius),
    );
    final geometry = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size.zero),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.standard,
      padding: WidgetStatePropertyAll(padding),
      textStyle: WidgetStatePropertyAll(label),
    );
    final primary = action.kind == LicoPromptActionKind.primary;
    if (colors.isDark) {
      final ink = primary ? colors.selectionInk : colors.textSecondary;
      return TextButton(
        key: action.key,
        onPressed: busy ? null : action.onPressed,
        style: TextButton.styleFrom(
          foregroundColor: ink,
          backgroundColor: primary
              ? ink.withValues(alpha: DsPrompt.primaryFillAlpha)
              : Colors.transparent,
          shape: ContinuousRoundedBorder(
            borderRadius: BorderRadius.circular(buttonRadius),
            side: BorderSide(
              color: primary
                  ? ink.withValues(alpha: DsPrompt.primaryStrokeAlpha)
                  : colors.line,
            ),
          ),
          minimumSize: const Size(
            DsPrompt.actionMinWidth,
            DsPrompt.actionMinHeight,
          ),
          textStyle: label,
          padding: padding,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.standard,
        ),
        child: Text(action.label),
      );
    }
    if (primary) {
      return FilledButton(
        key: action.key,
        onPressed: busy ? null : action.onPressed,
        style: geometry.copyWith(shape: WidgetStatePropertyAll(shape)),
        child: Text(action.label),
      );
    }
    return TextButton(
      key: action.key,
      onPressed: busy ? null : action.onPressed,
      style: TextButton.styleFrom(
        foregroundColor: action.kind == LicoPromptActionKind.deny
            ? colors.error
            : colors.textSecondary,
        backgroundColor: colors.surface,
        shape: shape.copyWith(side: BorderSide(color: colors.line)),
      ).merge(geometry),
      child: Text(action.label),
    );
  }
}

/// The projected pitch keeps both diagonal passes equally spaced.
final class _PromptWafflePainter extends CustomPainter {
  const _PromptWafflePainter(this.groove);

  final Color groove;

  static const _pitch = DsPromptPaper.pitch * math.sqrt2;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = groove
      ..strokeWidth = DsPromptPaper.stroke;
    for (
      var x = -(size.height / _pitch).ceil() * _pitch;
      x <= size.width + size.height;
      x += _pitch
    ) {
      canvas
        ..drawLine(Offset(x, 0), Offset(x - size.height, size.height), paint)
        ..drawLine(Offset(x, 0), Offset(x + size.height, size.height), paint);
    }
  }

  @override
  bool shouldRepaint(_PromptWafflePainter oldDelegate) =>
      oldDelegate.groove != groove;
}

/// One scroll budget and one announcement region even if the requests originate
/// in multiple providers. Nested groups contribute only their rows.
final class LicoPromptStack extends StatelessWidget {
  const LicoPromptStack({
    super.key,
    required this.label,
    required this.children,
  });
  final String label;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();
    final rows = Column(
      mainAxisSize: MainAxisSize.min,
      spacing: LicoPromptBubble.gap,
      children: children,
    );
    if (context.dependOnInheritedWidgetOfExactType<_PromptViewport>() != null) {
      return rows;
    }
    return Semantics(
      container: true,
      liveRegion: true,
      label: label,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: LicoPromptBubble.maxWidth + 2 * LicoContentSpacing.item,
          maxHeight:
              MediaQuery.sizeOf(context).height *
              DsLicoPromptStack.maxHeightFraction,
        ),
        child: SingleChildScrollView(
          primary: false,
          padding: const EdgeInsets.fromLTRB(
            LicoContentSpacing.item,
            LicoContentSpacing.inline,
            LicoContentSpacing.item,
            DsLicoPromptStack.padding,
          ),
          child: _PromptViewport(child: rows),
        ),
      ),
    );
  }
}

final class _PromptViewport extends InheritedWidget {
  const _PromptViewport({required super.child});
  @override
  bool updateShouldNotify(_PromptViewport oldWidget) => false;
}
