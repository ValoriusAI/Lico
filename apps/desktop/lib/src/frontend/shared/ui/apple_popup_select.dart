import 'dart:ui';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/frontend/shared/ui/apple_control_metrics.dart';
import 'package:licoup/src/frontend/shared/ui/lico_motion.dart';
import 'package:licoup/src/frontend/shared/ui/apple_glass.dart';
import 'package:licoup/src/frontend/shared/ui/continuous_stroke.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';

/// Menu item hover / selection highlight: a soft violet tint cohesive with
/// the purple theme rather than the harsh macOS system blue. Translucent, so
/// the row text keeps its idle color for contrast over the glass fill.
const Color kAppleMenuSelectionViolet =
    DsApplePopupSelect.kAppleMenuSelectionViolet;

/// One selectable row in an [ApplePopupSelect] menu.
@immutable
class ApplePopupSelectOption<T> {
  const ApplePopupSelectOption({
    required this.value,
    required this.label,
    this.enabled = true,
  });

  final T value;
  final String label;
  final bool enabled;
}

/// High-fidelity Flutter stand-in for AppKit `NSPopUpButton` + `NSMenu`.
///
/// Closed control: glass surface, dual chevron, brand-yellow focus ring.
/// Open menu: frosted panel, checkmark gutter, inset blue selection highlight.
///
/// True AppKit hosting is not wired; this matches native visuals in Flutter.
class ApplePopupSelect<T> extends StatefulWidget {
  const ApplePopupSelect({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.enabled = true,
    this.isExpanded = false,
    this.dense = false,
    this.emphasized = false,
    this.warningBorder = false,
    this.hint,
    this.menuMaxHeight = DsApplePopupSelect.menuMaxHeight,
  });

  final T? value;
  final List<ApplePopupSelectOption<T>> options;
  final ValueChanged<T>? onChanged;
  final bool enabled;
  final bool isExpanded;
  final bool dense;
  final bool emphasized;
  final bool warningBorder;
  final String? hint;
  final double menuMaxHeight;

  @override
  State<ApplePopupSelect<T>> createState() => _ApplePopupSelectState<T>();
}

class _ApplePopupSelectState<T> extends State<ApplePopupSelect<T>> {
  final FocusNode _focusNode = FocusNode(debugLabel: 'ApplePopupSelect');
  final LayerLink _layerLink = LayerLink();
  OverlayEntry? _overlayEntry;
  bool _menuOpen = false;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChanged);
  }

  @override
  void dispose() {
    _dismissMenu(notify: false);
    _focusNode
      ..removeListener(_onFocusChanged)
      ..dispose();
    super.dispose();
  }

  void _onFocusChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  ApplePopupSelectOption<T>? get _selectedOption {
    final value = widget.value;
    if (value == null) {
      return null;
    }
    for (final option in widget.options) {
      if (option.value == value) {
        return option;
      }
    }
    return null;
  }

  String get _displayLabel {
    final selected = _selectedOption;
    if (selected != null) {
      return selected.label;
    }
    return widget.hint ?? '';
  }

  void _toggleMenu() {
    if (!widget.enabled || widget.onChanged == null) {
      return;
    }
    if (_menuOpen) {
      _dismissMenu();
      return;
    }
    _openMenu();
  }

  void _openMenu() {
    _focusNode.requestFocus();
    final overlay = Overlay.of(context);
    final renderBox = context.findRenderObject() as RenderBox?;
    if (renderBox == null || !renderBox.hasSize) {
      return;
    }
    final buttonSize = renderBox.size;
    final buttonOffset = renderBox.localToGlobal(Offset.zero);
    final media = MediaQuery.of(context);
    final colors = context.licoColors;

    _overlayEntry = OverlayEntry(
      builder: (context) {
        return _ApplePopupMenuOverlay<T>(
          link: _layerLink,
          buttonSize: buttonSize,
          buttonOffset: buttonOffset,
          viewport: media.size,
          padding: media.padding,
          maxHeight: widget.menuMaxHeight,
          colors: colors,
          options: widget.options,
          selected: widget.value,
          onSelect: (value) {
            _dismissMenu();
            widget.onChanged?.call(value);
          },
          onDismiss: _dismissMenu,
        );
      },
    );
    overlay.insert(_overlayEntry!);
    setState(() => _menuOpen = true);
  }

  void _dismissMenu({bool notify = true}) {
    _overlayEntry?.remove();
    _overlayEntry = null;
    if (_menuOpen && notify && mounted) {
      setState(() => _menuOpen = false);
    } else {
      _menuOpen = false;
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (!widget.enabled || widget.onChanged == null) {
      return KeyEventResult.ignored;
    }
    if (event is! KeyDownEvent) {
      return KeyEventResult.ignored;
    }
    if (event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.space) {
      _toggleMenu();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.escape && _menuOpen) {
      _dismissMenu();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    final enabled = widget.enabled && widget.onChanged != null;
    final focused = _focusNode.hasFocus || _menuOpen;
    final vertical = widget.dense ? 6.0 : (widget.emphasized ? 9.0 : 7.0);
    final fontSize = widget.emphasized ? 15.0 : 13.0;
    final fontWeight = widget.emphasized ? FontWeight.w600 : FontWeight.w400;
    final borderRadius = BorderRadius.circular(
      AppleControlMetrics.controlCornerRadius,
    );

    Widget control = CompositedTransformTarget(
      link: _layerLink,
      child: Focus(
        focusNode: _focusNode,
        onKeyEvent: _onKey,
        child: MouseRegion(
          cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
          child: GestureDetector(
            onTap: enabled ? _toggleMenu : null,
            behavior: HitTestBehavior.opaque,
            child: AppleGlassSurface(
              borderRadius: borderRadius,
              focused: focused && enabled,
              focusColor: colors.primaryStrong,
              focusedBorderWidth: AppleControlMetrics.searchFocusRingWidth,
              idleBorderColor: widget.warningBorder
                  ? colors.warning.withAlpha(
                      DsApplePopupSelect.controlIdleBorderColorAlphaByte,
                    )
                  : null,
              fillAlpha: focused ? 34 : 22,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  DsApplePopupSelect.controlPadding2,
                  vertical,
                  DsApplePopupSelect.controlPadding,
                  vertical,
                ),
                child: Row(
                  mainAxisSize: widget.isExpanded
                      ? MainAxisSize.max
                      : MainAxisSize.min,
                  children: [
                    Expanded(
                      child: Text(
                        _displayLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: DefaultTextStyle.of(context).style.merge(
                          TextStyle(
                            color: enabled
                                ? colors.text.withAlpha(
                                    DsApplePopupSelect.controlColorAlphaByte4,
                                  )
                                : colors.textMuted.withAlpha(
                                    DsApplePopupSelect.controlColorAlphaByte3,
                                  ),
                            fontSize: fontSize,
                            fontWeight: fontWeight,
                            letterSpacing:
                                DsApplePopupSelect.controlLetterSpacing,
                            height: DsApplePopupSelect.controlLineHeight,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: DsApplePopupSelect.controlWidth),
                    _ApplePopupChevrons(
                      color: enabled
                          ? colors.textMuted.withAlpha(
                              DsApplePopupSelect.controlColorAlphaByte2,
                            )
                          : colors.textMuted.withAlpha(
                              DsApplePopupSelect.controlColorAlphaByte,
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    return control;
  }
}

/// Labeled popup select used in policy / settings form rows.
class ApplePopupSelectField<T> extends StatelessWidget {
  const ApplePopupSelectField({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.enabled = true,
    this.hint,
  });

  final String label;
  final T? value;
  final List<ApplePopupSelectOption<T>> options;
  final ValueChanged<T>? onChanged;
  final bool enabled;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label,
          style: TextStyle(
            color: colors.textMuted,
            fontSize: DsApplePopupSelectField.fontSize,
            fontWeight: DsApplePopupSelectField.fontWeight,
            letterSpacing: DsApplePopupSelectField.letterSpacing,
          ),
        ),
        const SizedBox(height: DsApplePopupSelectField.height),
        ApplePopupSelect<T>(
          value: value,
          options: options,
          onChanged: enabled ? onChanged : null,
          enabled: enabled,
          isExpanded: true,
          dense: true,
          hint: hint,
        ),
      ],
    );
  }
}

class _ApplePopupChevrons extends StatelessWidget {
  const _ApplePopupChevrons({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: DsApplePopupChevrons.width,
      height: DsApplePopupChevrons.height,
      child: CustomPaint(painter: _DualChevronPainter(color: color)),
    );
  }
}

class _DualChevronPainter extends CustomPainter {
  const _DualChevronPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final cx = size.width / 2;
    // Up chevron
    canvas.drawPath(
      Path()
        ..moveTo(cx - 3.2, size.height * 0.42)
        ..lineTo(cx, size.height * 0.28)
        ..lineTo(cx + 3.2, size.height * 0.42),
      paint,
    );
    // Down chevron
    canvas.drawPath(
      Path()
        ..moveTo(cx - 3.2, size.height * 0.58)
        ..lineTo(cx, size.height * 0.72)
        ..lineTo(cx + 3.2, size.height * 0.58),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _DualChevronPainter oldDelegate) {
    return oldDelegate.color != color;
  }
}

class _ApplePopupMenuOverlay<T> extends StatefulWidget {
  const _ApplePopupMenuOverlay({
    required this.link,
    required this.buttonSize,
    required this.buttonOffset,
    required this.viewport,
    required this.padding,
    required this.maxHeight,
    required this.colors,
    required this.options,
    required this.selected,
    required this.onSelect,
    required this.onDismiss,
  });

  final LayerLink link;
  final Size buttonSize;
  final Offset buttonOffset;
  final Size viewport;
  final EdgeInsets padding;
  final double maxHeight;
  final LicoThemeColors colors;
  final List<ApplePopupSelectOption<T>> options;
  final T? selected;
  final ValueChanged<T> onSelect;
  final VoidCallback onDismiss;

  @override
  State<_ApplePopupMenuOverlay<T>> createState() =>
      _ApplePopupMenuOverlayState<T>();
}

class _ApplePopupMenuOverlayState<T> extends State<_ApplePopupMenuOverlay<T>> {
  int? _hoveredIndex;

  @override
  Widget build(BuildContext context) {
    final menuWidth = (widget.buttonSize.width + 24).clamp(168.0, 360.0);
    final estimatedHeight = (widget.options.length * 28.0 + 10).clamp(
      36.0,
      widget.maxHeight,
    );
    final spaceBelow =
        widget.viewport.height -
        widget.padding.bottom -
        widget.buttonOffset.dy -
        widget.buttonSize.height -
        8;
    final openUpward =
        spaceBelow < estimatedHeight &&
        widget.buttonOffset.dy > estimatedHeight + 8;
    final followerOffset = openUpward
        ? Offset(0, -(estimatedHeight + 4))
        : Offset(0, widget.buttonSize.height + 4);

    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onDismiss,
            child: const ColoredBox(color: DsApplePopupMenuOverlay.color),
          ),
        ),
        CompositedTransformFollower(
          link: widget.link,
          showWhenUnlinked: false,
          offset: followerOffset,
          child: Material(
            color: Colors.transparent,
            elevation: 0,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minWidth: menuWidth,
                maxWidth: menuWidth,
                maxHeight: widget.maxHeight,
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(
                    AppleControlMetrics.menuCornerRadius,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withAlpha(
                        widget.colors.isDark
                            ? DsApplePopupMenuOverlay
                                  .boxShadowColorDarkAlphaByte2
                            : DsApplePopupMenuOverlay
                                  .boxShadowColorLightAlphaByte2,
                      ),
                      blurRadius: DsApplePopupMenuOverlay.boxShadowBlurRadius2,
                      spreadRadius: 0,
                      offset: const Offset(0, 10),
                    ),
                    BoxShadow(
                      color: Colors.black.withAlpha(
                        widget.colors.isDark
                            ? DsApplePopupMenuOverlay
                                  .boxShadowColorDarkAlphaByte
                            : DsApplePopupMenuOverlay
                                  .boxShadowColorLightAlphaByte,
                      ),
                      blurRadius: DsApplePopupMenuOverlay.boxShadowBlurRadius,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(
                    AppleControlMetrics.menuCornerRadius,
                  ),
                  child: Builder(
                    builder: (context) {
                      // No live blur over the animated ambient ground: the
                      // nearly-opaque fill already carries the frosted read,
                      // so dropping the framebuffer readback costs nothing
                      // visually and keeps hover at full frame rate.
                      final menuBody = DecoratedBox(
                        decoration: continuousHairlineDecoration(
                          color: widget.colors.isDark
                              ? DsApplePopupMenuOverlay.menuBodyDarkColor
                              : widget.colors.surfaceRaised,
                          borderRadius: BorderRadius.circular(
                            AppleControlMetrics.menuCornerRadius,
                          ),
                          stroke: widget.colors.isDark
                              ? Colors.white.withAlpha(
                                  DsApplePopupMenuOverlay
                                      .menuBodyStrokeAlphaByte,
                                )
                              : widget.colors.line,
                          strokeWidth: AppleControlMetrics.hairline,
                        ),
                        child: Padding(
                          padding: DsApplePopupMenuOverlay.menuBodyPadding,
                          child: SingleChildScrollView(
                            padding: EdgeInsets.zero,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                for (var i = 0; i < widget.options.length; i++)
                                  _ApplePopupMenuItem<T>(
                                    option: widget.options[i],
                                    selected:
                                        widget.options[i].value ==
                                        widget.selected,
                                    hovered: _hoveredIndex == i,
                                    colors: widget.colors,
                                    onHover: (hovering) {
                                      setState(() {
                                        _hoveredIndex = hovering ? i : null;
                                      });
                                    },
                                    onTap: widget.options[i].enabled
                                        ? () => widget.onSelect(
                                            widget.options[i].value,
                                          )
                                        : null,
                                  ),
                              ],
                            ),
                          ),
                        ),
                      );
                      return BackdropFilter(
                        enabled: widget.colors.isDark,
                        filter: ImageFilter.blur(
                          sigmaX: DsApplePopupMenuOverlay.filterSigmaX,
                          sigmaY: DsApplePopupMenuOverlay.filterSigmaY,
                        ),
                        child: menuBody,
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ApplePopupMenuItem<T> extends StatelessWidget {
  const _ApplePopupMenuItem({
    required this.option,
    required this.selected,
    required this.hovered,
    required this.onHover,
    required this.onTap,
    required this.colors,
  });

  final ApplePopupSelectOption<T> option;
  final bool selected;
  final bool hovered;
  final ValueChanged<bool> onHover;
  final VoidCallback? onTap;
  final LicoThemeColors colors;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final highlight = hovered && enabled;
    final dark = colors.isDark;
    final textColor = dark
        ? Colors.white.withAlpha(
            enabled
                ? DsApplePopupMenuItem.textColorEnabledAlphaByte
                : DsApplePopupMenuItem.textColorDisabledAlphaByte,
          )
        : enabled
        ? colors.text
        : colors.textDisabled;
    final checkColor = dark
        ? Colors.white.withAlpha(DsApplePopupMenuItem.checkColorAlphaByte)
        : colors.selectionInk;

    return MouseRegion(
      onEnter: (_) => onHover(true),
      onExit: (_) => onHover(false),
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Padding(
          padding: DsApplePopupMenuItem.padding2,
          child: AnimatedContainer(
            duration: LicoMotion.micro,
            curve: Curves.easeOut,
            padding: DsApplePopupMenuItem.padding,
            decoration: BoxDecoration(
              color: highlight
                  ? (dark
                        ? kAppleMenuSelectionViolet.withValues(
                            alpha: DsApplePopupMenuItem.colorAlpha,
                          )
                        : colors.selectedSurface)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(
                DsApplePopupMenuItem.borderRadius,
              ),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: DsApplePopupMenuItem.width2,
                  child: selected
                      ? Icon(
                          Icons.check,
                          size: DsApplePopupMenuItem.size,
                          color: checkColor,
                        )
                      : null,
                ),
                const SizedBox(width: DsApplePopupMenuItem.width),
                Expanded(
                  child: Text(
                    option.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: DefaultTextStyle.of(context).style.merge(
                      TextStyle(
                        color: textColor,
                        fontSize: DsApplePopupMenuItem.fontSize,
                        fontWeight: DsApplePopupMenuItem.fontWeight,
                        letterSpacing: DsApplePopupMenuItem.letterSpacing,
                        height: DsApplePopupMenuItem.lineHeight,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
