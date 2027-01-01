import 'package:material_ui/material_ui.dart';

import 'package:licoup/src/contracts/presentation/built_in_layout_spec.dart';
import 'package:licoup/src/contracts/presentation/layout_environment.dart';
import 'package:licoup/src/contracts/presentation/layout_style.dart';
import 'package:licoup/src/contracts/presentation/layout_variant.dart';
import 'package:licoup/src/frontend/appearance/design_styles.dart';
import 'package:licoup/src/frontend/appearance/layout_glass.g.dart';

enum GlassLayout {
  card,
  plain,
  dashboardMobile,
  desktop,
  desktopMobile;

  static GlassLayout? forVariant(LayoutVariantKey key, LayoutStyleId? style) {
    final mobile = key.surface == LayoutRuntimeSurface.mobile;
    if (key.profileId == BuiltInLayoutSpec.dashboard.id) {
      if (mobile) return dashboardMobile;
      return style == BuiltInLayoutSpec.dashboardPlainStyleId ? plain : card;
    }
    if (key.profileId == BuiltInLayoutSpec.desktop.id) {
      return mobile ? desktopMobile : desktop;
    }
    return null;
  }
}

/// Only the layout travels across an overlay boundary. The destination still
/// owns its theme, ambient ground, contrast and motion settings.
@immutable
final class LayoutGlass {
  const LayoutGlass(this.layout, {this.overrides = layoutGlassOverrides});

  final GlassLayout? layout;
  final Map<String, Map<String, Object>> overrides;

  static LayoutGlass of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_GlassTheme>()?.glass ??
      const LayoutGlass(null);

  static LayoutGlass capture(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_GlassTheme>()?.glass ??
      const LayoutGlass(null);

  Widget wrap(Widget child) => _GlassTheme(glass: this, child: child);

  GlassSlots role(DesignStyles styles, String role) =>
      GlassSlots._(styles, overrides[layout?.name], role);
}

final class _GlassTheme extends InheritedTheme {
  const _GlassTheme({required this.glass, required super.child});
  final LayoutGlass glass;

  @override
  Widget wrap(BuildContext context, Widget child) => glass.wrap(child);

  @override
  bool updateShouldNotify(_GlassTheme oldWidget) =>
      glass.layout != oldWidget.glass.layout ||
      !identical(glass.overrides, oldWidget.glass.overrides);
}

final class GlassSlots {
  const GlassSlots._(this._styles, this._values, this._role);

  static const defaults = GlassSlots._(null, null, '');
  final DesignStyles? _styles;
  final Map<String, Object>? _values;
  final String _role;

  static GlassSlots of(BuildContext context, String role) =>
      LayoutGlass.of(context).role(context.designStyles, role);

  T value<T extends Object>(String slot, T fallback) {
    if (_styles == null) return fallback;
    final key = '$_role.$slot';
    final token = layoutGlassTokens[key];
    final external = token == null ? null : _styles.materialOverride(token);
    return (external ?? _values?[key] ?? fallback) as T;
  }
}
