import 'package:material_ui/material_ui.dart';
import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/frontend/appearance/appearance_visuals.dart';

/// The client's motion scale.
///
/// Every animated surface reads its duration and curve from here so timing
/// stays coherent across the shell, the conversation surface, and the
/// monitoring panes. Feature code must not invent millisecond literals.
///
/// Durations are deliberately few. If a value does not exist on this scale,
/// the interaction is either a state change ([micro]) or a layout change
/// ([medium]) — pick the nearer one rather than adding a step.
abstract final class LicoMotion {
  /// No animation. Used when a change must read as an immediate fact.
  static const Duration instant = Duration.zero;

  /// Hover, press, focus, and other pointer feedback. Must stay under the
  /// threshold where a control feels laggy to click.
  static const Duration micro = DsLicoMotion.micro;

  /// Icon state changes, badge pops, small crossfades.
  static const Duration short = DsLicoMotion.short;

  /// Panel reveals, list item entry, selection moves.
  static const Duration medium = DsLicoMotion.medium;

  /// Full-surface transitions and first-paint reveals.
  static const Duration long = DsLicoMotion.long;

  /// One cycle of a continuous activity loop (spinner sweep).
  static const Duration loopShort = DsLicoMotion.loopShort;

  /// One cycle of an ambient activity loop (edge pulse, shimmer).
  static const Duration loopLong = DsLicoMotion.loopLong;

  /// One cycle of a slow ambient drift loop (selection stardust).
  static const Duration driftLong = DsLicoMotion.driftLong;

  /// Standard easing for state changes that begin and end on screen.
  static const Curve standard = DsLicoMotion.standard;

  /// For elements entering the screen or growing.
  static const Curve decelerate = DsLicoMotion.decelerate;

  /// For elements leaving the screen or shrinking.
  static const Curve accelerate = DsLicoMotion.accelerate;

  /// For a change that should feel deliberate and slightly weighted, such as
  /// a brand indicator settling onto a new destination.
  static const Curve emphasized = DsLicoMotion.emphasized;

  /// Continuous loops must not ease, or the loop seam becomes visible.
  static const Curve linear = DsLicoMotion.linear;

  /// The tooltip reveal delay. Shared so every icon-only control agrees.
  static const Duration tooltipWait = DsLicoMotion.tooltipWait;

  /// How long a floating toast stays visible by default. Not an animation,
  /// but shared so every surface agrees on the dwell.
  static const Duration toastDwell = DsLicoMotion.toastDwell;

  /// Pointer-trail slot refresh cadence for ambient surfaces (a new slot is
  /// pushed when the previous one is older than this).
  static const Duration ambientTrailSlotAge = DsLicoMotion.ambientTrailSlotAge;

  /// Frame interval cap for ambient surfaces — 30 fps.
  static const Duration ambientFrame = DsLicoMotion.ambientFrame;
}

/// Resolves a motion duration against the platform's reduced-motion setting.
///
/// Accessibility requirement: every animation in the client must route through
/// this so a user who disables animations gets a static interface instead of a
/// shortened one.
extension LicoMotionContext on BuildContext {
  /// Returns [duration], or [Duration.zero] when the user has asked for
  /// reduced motion.
  Duration motion(Duration duration) {
    if (MediaQuery.disableAnimationsOf(this)) return Duration.zero;
    return duration * appearanceVisuals.motionScale;
  }

  /// Whether continuous, ambient loops should run at all.
  ///
  /// Looping activity indicators must be replaced by a static state rather
  /// than sped up, because a zero-duration loop busy-spins the ticker.
  bool get allowsAmbientMotion =>
      !MediaQuery.disableAnimationsOf(this) &&
      TickerMode.valuesOf(this).enabled;
}
