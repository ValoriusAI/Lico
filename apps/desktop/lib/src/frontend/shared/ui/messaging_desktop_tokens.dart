import 'package:material_ui/material_ui.dart';

import 'package:licoup/src/frontend/appearance/layout_glass.dart';
import 'package:licoup/src/frontend/appearance/design_values.g.dart';

/// Shared renderer measurements for the Messaging presentation.
abstract final class MessagingDesktopMetrics {
  /// Far-left destination column on the unified clear-veil shell.
  static const double navigationRailExtent =
      DsMessagingDesktopMetrics.navigationRailExtent;

  /// Default width of the shared sidebar column on first open (no persisted
  /// pane extent). The shell column owns the user-draggable width; destination
  /// lists do not. 224 is the existing layout width step also used by
  /// [composerRuntimeSelectorPrimaryWidth].
  static const double conversationListExtent =
      DsMessagingDesktopMetrics.conversationListExtent;

  /// Narrowest usable shared sidebar column.
  static const double conversationListMinExtent =
      DsMessagingDesktopMetrics.conversationListMinExtent;

  /// Widest shared sidebar column.
  static const double conversationListMaxExtent =
      DsMessagingDesktopMetrics.conversationListMaxExtent;

  /// Golden-ratio default split: the conversation detail column takes this
  /// share of the whole window width, so the list column keeps the minor
  /// 0.382 share minus whatever leading chrome (the navigation rail) owns.
  static const double conversationDetailGoldenShare =
      DsMessagingDesktopMetrics.conversationDetailGoldenShare;

  /// Ceiling on the golden-ratio list default so the column stays narrow —
  /// a dragged width may still reach [conversationListMaxExtent].
  static const double conversationListGoldenCapExtent =
      DsMessagingDesktopMetrics.conversationListGoldenCapExtent;

  /// Drag-handle hit target on the shared sidebar column.
  static const double conversationListDividerWidth =
      DsMessagingDesktopMetrics.conversationListDividerWidth;

  /// Minimum remaining width for the detail pane when the column grows.
  static const double conversationDetailMinExtent =
      DsMessagingDesktopMetrics.conversationDetailMinExtent;

  /// Inset of the floating conversation-list glass card within the main
  /// content region — the card floats 4 inside the region (6 from the window
  /// edge), keeping a visible glass gutter around the one floating card.
  static const double conversationListCardInset =
      DsMessagingDesktopMetrics.conversationListCardInset;

  /// Inner radius of the floating conversation-list glass card — concentric
  /// with the region clip: [mainCardCornerRadius] − [conversationListCardInset]
  /// = 20 − 4 = 16.
  static const double conversationListCardCornerRadius =
      DsMessagingDesktopMetrics.conversationListCardCornerRadius;

  /// Hairline border alpha on the floating list card (dark canvas).
  static const int conversationListCardBorderAlphaDark =
      DsMessagingDesktopMetrics.conversationListCardBorderAlphaDark;

  /// Hairline border alpha on the floating list card (light canvas).
  static const int conversationListCardBorderAlphaLight =
      DsMessagingDesktopMetrics.conversationListCardBorderAlphaLight;

  /// Drop-shadow alpha on the floating list card (dark canvas).
  static const int conversationListCardShadowAlphaDark =
      DsMessagingDesktopMetrics.conversationListCardShadowAlphaDark;

  /// Drop-shadow alpha on the floating list card (light canvas).
  static const int conversationListCardShadowAlphaLight =
      DsMessagingDesktopMetrics.conversationListCardShadowAlphaLight;

  /// Drop-shadow blur of the floating list card.
  static const double conversationListCardShadowBlur =
      DsMessagingDesktopMetrics.conversationListCardShadowBlur;

  /// Drop-shadow Y offset of the floating list card.
  static const double conversationListCardShadowOffsetY =
      DsMessagingDesktopMetrics.conversationListCardShadowOffsetY;

  /// One circular identity size across conversation chrome: the header
  /// capsule identity icons, message author avatars, and the floating
  /// group-member roster all render at this extent.
  static const double conversationAvatarExtent =
      DsMessagingDesktopMetrics.conversationAvatarExtent;

  /// Glyph size inside a [conversationAvatarExtent] identity circle.
  static const double conversationAvatarMarkExtent =
      DsMessagingDesktopMetrics.conversationAvatarMarkExtent;

  /// Empty bands between the group roster and the floating header/composer.
  static const double groupRosterHeaderGap =
      DsMessagingDesktopMetrics.groupRosterHeaderGap;
  static const double groupRosterComposerGap =
      DsMessagingDesktopMetrics.groupRosterComposerGap;

  /// Detached member capsule in the right transcript band: a slim stadium
  /// hugging the member avatars with [groupRosterPadH] on each side.
  static const double groupRosterPadH =
      DsMessagingDesktopMetrics.groupRosterPadH;
  static const double groupRosterExtent =
      conversationAvatarExtent + groupRosterPadH * 2;
  static const double groupRosterScrollbarThickness =
      DsMessagingDesktopMetrics.groupRosterScrollbarThickness;
  static const double groupRosterMinimumVisibleExtent =
      DsMessagingDesktopMetrics.groupRosterMinimumVisibleExtent;
  static const int groupRosterVisibleMemberCount =
      DsMessagingDesktopMetrics.groupRosterVisibleMemberCount;

  /// Bare avatar row height after member names moved into tooltips — the
  /// shared conversation avatar size.
  static const double groupRosterMemberExtent = conversationAvatarExtent;

  /// Provider-quota ring painted around a roster avatar inside the existing
  /// [groupRosterMemberExtent]: the avatar insets by the ring band so the
  /// capsule silhouette and member extent stay unchanged.
  static const double groupRosterQuotaRingThickness =
      DsMessagingDesktopMetrics.groupRosterQuotaRingThickness;
  static const double groupRosterQuotaRingInset =
      DsMessagingDesktopMetrics.groupRosterQuotaRingInset;
  static const double groupRosterQuotaAvatarExtent =
      groupRosterMemberExtent -
      (groupRosterQuotaRingThickness + groupRosterQuotaRingInset) * 2;
  static const double groupRosterQuotaAvatarMarkExtent =
      DsMessagingDesktopMetrics.groupRosterQuotaAvatarMarkExtent;

  /// Stale snapshots paint the same arc dimmed at this alpha (of 255).
  static const int groupRosterQuotaRingStaleAlpha =
      DsMessagingDesktopMetrics.groupRosterQuotaRingStaleAlpha;

  /// Hover quota-card progress bar: a full-width stadium track with a
  /// severity-colored fill, one per quota window.
  static const double quotaCardBarHeight =
      DsMessagingDesktopMetrics.quotaCardBarHeight;
  static const double quotaCardBarGapAbove =
      DsMessagingDesktopMetrics.quotaCardBarGapAbove;
  static const double quotaCardBarGapBelow =
      DsMessagingDesktopMetrics.quotaCardBarGapBelow;

  /// Stale snapshots paint the bar fill dimmed at this alpha (of 255).
  static const int quotaCardBarStaleAlpha =
      DsMessagingDesktopMetrics.quotaCardBarStaleAlpha;

  static const double groupRosterMemberGap =
      DsMessagingDesktopMetrics.groupRosterMemberGap;
  static const double groupRosterVerticalInset =
      DsMessagingDesktopMetrics.groupRosterVerticalInset;
  static const double groupRosterMaxVisibleExtent =
      groupRosterVisibleMemberCount * groupRosterMemberExtent +
      (groupRosterVisibleMemberCount - 1) * groupRosterMemberGap +
      groupRosterVerticalInset * 2;

  /// Horizontal inset of the floating conversation-header capsule.
  static const double conversationHeaderCapsuleInsetH =
      DsMessagingDesktopMetrics.conversationHeaderCapsuleInsetH;

  /// Vertical inset of the floating conversation-header capsule.
  static const double conversationHeaderCapsuleInsetV =
      DsMessagingDesktopMetrics.conversationHeaderCapsuleInsetV;

  /// Shared radius of the capsule family outside the header identity
  /// capsules (composer capsule, group failure alert). Header identity
  /// capsules and the group roster surface use a full stadium instead — see
  /// their call sites (`BorderRadius.circular(999)`).
  static const double conversationHeaderCapsuleCornerRadius =
      DsMessagingDesktopMetrics.conversationHeaderCapsuleCornerRadius;

  /// Inner horizontal padding inside the header capsule.
  static const double conversationHeaderCapsulePadH =
      DsMessagingDesktopMetrics.conversationHeaderCapsulePadH;

  /// Inner vertical padding inside the header capsule.
  static const double conversationHeaderCapsulePadV =
      DsMessagingDesktopMetrics.conversationHeaderCapsulePadV;

  /// Diameter of the single conversation overflow control.
  static const double conversationHeaderMenuExtent =
      DsMessagingDesktopMetrics.conversationHeaderMenuExtent;

  /// Gap between trailing header capsule buttons.
  static const double conversationHeaderCapsuleButtonGap =
      DsMessagingDesktopMetrics.conversationHeaderCapsuleButtonGap;

  /// Vertical space reserved under the floating header capsules so the
  /// transcript can scroll beneath them without clipping the first rows.
  /// insetV×2 + padV×2 + avatar.
  static const double conversationHeaderOverlayExtent =
      conversationHeaderCapsuleInsetV * 2 +
      conversationHeaderCapsulePadV * 2 +
      conversationAvatarExtent;

  /// Extra gap between the header overlay and the group failure alert.
  static const double conversationFailureAlertGap =
      DsMessagingDesktopMetrics.conversationFailureAlertGap;

  /// Horizontal inset of the floating composer capsule.
  static const double conversationComposerCapsuleInsetH =
      DsMessagingDesktopMetrics.conversationComposerCapsuleInsetH;

  /// Vertical inset of the floating composer capsule from the bottom edge.
  static const double conversationComposerCapsuleInsetV =
      DsMessagingDesktopMetrics.conversationComposerCapsuleInsetV;

  /// Fixed corner radius of the two-row floating composer.
  static const double conversationComposerCapsuleCornerRadius =
      conversationHeaderCapsuleCornerRadius;

  /// Shared BackdropFilter sigma for conversation overlay glass (header
  /// capsules + floating composer). One value — keep header and input matched.
  /// Kept low so the glass reads clear （清透） rather than frosted.
  static const double conversationOverlayGlassBlurSigma =
      DsMessagingDesktopMetrics.conversationOverlayGlassBlurSigma;

  /// Initial clearance until the floating composer reports its laid-out height.
  static const double conversationComposerOverlayExtent =
      DsMessagingDesktopMetrics.conversationComposerOverlayExtent;

  /// Extra transcript clearance when context capsules (workspace, model, …)
  /// sit above the floating composer.
  static const double conversationComposerCapsuleRowExtent =
      DsMessagingDesktopMetrics.conversationComposerCapsuleRowExtent;

  /// Circular jump-to-latest control above the floating composer.
  static const double conversationScrollToLatestExtent =
      DsMessagingDesktopMetrics.conversationScrollToLatestExtent;

  /// Gap between the jump-to-latest control and the composer overlay.
  static const double conversationScrollToLatestGap =
      DsMessagingDesktopMetrics.conversationScrollToLatestGap;

  /// Deprecated alias — use [conversationComposerCapsuleRowExtent].
  static const double conversationComposerWorkspaceChipExtent =
      conversationComposerCapsuleRowExtent;

  /// Primary column width for the composer runtime selector. Wide enough to
  /// keep the longest control name (Reasoning Effort) on one line beside its
  /// current value.
  static const double composerRuntimeSelectorPrimaryWidth =
      DsMessagingDesktopMetrics.composerRuntimeSelectorPrimaryWidth;

  /// Submenu column width for model / effort option lists. Wide enough to
  /// keep long labels readable without truncating them into
  /// indistinguishable prefixes.
  static const double composerRuntimeSelectorSubmenuWidth =
      DsMessagingDesktopMetrics.composerRuntimeSelectorSubmenuWidth;

  /// Gap between the fixed primary runtime card and the detached submenu card.
  static const double composerRuntimeSelectorSubmenuGap =
      DsMessagingDesktopMetrics.composerRuntimeSelectorSubmenuGap;

  /// Max width of the runtime selector hover popover (primary + gap + submenu).
  static const double composerRuntimeSelectorPopoverMaxWidth =
      composerRuntimeSelectorPrimaryWidth +
      composerRuntimeSelectorSubmenuGap +
      composerRuntimeSelectorSubmenuWidth;

  /// Max height of the runtime selector hover popover (primary ± submenu).
  static const double composerRuntimeSelectorPopoverMaxHeight =
      DsMessagingDesktopMetrics.composerRuntimeSelectorPopoverMaxHeight;

  /// Max height of composer-adjacent option menus.
  static const double composerOptionPopoverMaxHeight =
      DsMessagingDesktopMetrics.composerOptionPopoverMaxHeight;

  /// Max height of the bounded, scrollable runtime selector submenu.
  static const double composerRuntimeSelectorSubmenuMaxHeight =
      DsMessagingDesktopMetrics.composerRuntimeSelectorSubmenuMaxHeight;

  /// Dark overlay-glass fill for header capsules and composer: a black mask
  /// over the galaxy, slightly translucent, never a white or grey wash. Light
  /// overlays are opaque palette surfaces and take no wash.
  static const Color conversationOverlayGlassFill =
      DsMessagingDesktopMetrics.conversationOverlayGlassFill;

  /// Shared overlay-glass border on [line].
  static Color conversationOverlayGlassBorder(
    Color line, {
    required bool isDark,
  }) => conversationListCardBorder(line, isDark: isDark);

  /// Shared overlay-glass elevation shadow.
  static List<BoxShadow> conversationOverlayGlassShadows({
    required bool isDark,
    GlassSlots slots = GlassSlots.defaults,
  }) => conversationListCardShadows(isDark: isDark, slots: slots);

  /// Accent edge-light shared by conversation bubbles: a thin, bright rim
  /// line and nothing else — no light field, no fog. Interiors stay dark
  /// glass. Never brand/primary — lemon rims read as olive 泛黄 on the dark
  /// chat canvas.
  static const double bubbleEdgeRimWidth =
      DsMessagingDesktopMetrics.bubbleEdgeRimWidth;

  /// Rim line alpha at the top edge (dark canvas) — thin and bright.
  static const int bubbleEdgeGlowAlphaDark =
      DsMessagingDesktopMetrics.bubbleEdgeGlowAlphaDark;

  /// Rim line alpha at the top edge (light canvas).
  static const int bubbleEdgeGlowAlphaLight =
      DsMessagingDesktopMetrics.bubbleEdgeGlowAlphaLight;

  /// Rim line alpha at the bottom edge (dark canvas).
  static const int bubbleEdgeGlowDimAlphaDark =
      DsMessagingDesktopMetrics.bubbleEdgeGlowDimAlphaDark;

  /// Rim line alpha at the bottom edge (light canvas).
  static const int bubbleEdgeGlowDimAlphaLight =
      DsMessagingDesktopMetrics.bubbleEdgeGlowDimAlphaLight;

  /// Rim-light band: brightest along the top edge, calm at the bottom.
  static Gradient bubbleEdgeGlowBand(
    Color accentGlow, {
    required bool isDark,
  }) => LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      accentGlow.withAlpha(
        isDark ? bubbleEdgeGlowAlphaDark : bubbleEdgeGlowAlphaLight,
      ),
      accentGlow.withAlpha(
        isDark ? bubbleEdgeGlowDimAlphaDark : bubbleEdgeGlowDimAlphaLight,
      ),
    ],
  );

  /// Agent bubble interior: the shared black readability veil, not an accent
  /// tint — the accent lives only on the rim light.
  /// Resting (unlit) neutral hairline on conversation bubbles — the plain
  /// style the hover-lit edge light fades back to.
  static Color bubbleRestingBorder(Color line, {required bool isDark}) =>
      line.withAlpha(
        isDark
            ? DsMessagingDesktopMetrics.bubbleRestingBorderDarkAlphaByte
            : DsMessagingDesktopMetrics.bubbleRestingBorderLightAlphaByte,
      );

  /// Bubble corner radius away from the author anchor.
  static const double bubbleCornerRadius =
      DsMessagingDesktopMetrics.bubbleCornerRadius;

  /// Tighter corner at the author anchor: top-left for agent bubbles (toward
  /// the avatar), bottom-right for the user's own (toward the screen edge).
  static const double bubbleAnchorCornerRadius =
      DsMessagingDesktopMetrics.bubbleAnchorCornerRadius;

  /// Black readability veil on dark floating conversation overlays. Layered
  /// with [conversationOverlayGlassFill] and blur so menus and popovers
  /// remain distinct from live content without becoming opaque; it is not a
  /// standalone opaque panel. Thinner than the original frosted recipe — the
  /// clear-glass direction lets the blur do the separation work.
  static const Color conversationOverlayReadabilityVeilFill =
      DsMessagingDesktopMetrics.conversationOverlayReadabilityVeilFill;

  /// Header capsule border — aliases the shared conversation overlay glass.
  static Color conversationHeaderCapsuleBorder(
    Color line, {
    required bool isDark,
  }) => conversationOverlayGlassBorder(line, isDark: isDark);

  /// Header capsule shadow — aliases the shared conversation overlay glass.
  static List<BoxShadow> conversationHeaderCapsuleShadows({
    required bool isDark,
  }) => conversationOverlayGlassShadows(isDark: isDark);

  /// Border color for the floating conversation-list card on [line].
  static Color conversationListCardBorder(Color line, {required bool isDark}) =>
      line.withAlpha(
        isDark
            ? conversationListCardBorderAlphaDark
            : conversationListCardBorderAlphaLight,
      );

  /// Elevation shadow for the floating conversation-list card.
  static List<BoxShadow> conversationListCardShadows({
    required bool isDark,
    GlassSlots slots = GlassSlots.defaults,
  }) => [
    BoxShadow(
      color: Color.fromARGB(
        isDark
            ? slots.value(
                'conversationListCardShadowAlphaDark',
                conversationListCardShadowAlphaDark,
              )
            : slots.value(
                'conversationListCardShadowAlphaLight',
                conversationListCardShadowAlphaLight,
              ),
        0,
        0,
        0,
      ),
      blurRadius: slots.value(
        'conversationListCardShadowBlur',
        conversationListCardShadowBlur,
      ),
      offset: Offset(
        0,
        slots.value(
          'conversationListCardShadowOffsetY',
          conversationListCardShadowOffsetY,
        ),
      ),
    ),
  ];

  /// Directional rim for control-layer glass. Painted as a broad light ramp in
  /// [chromeForegroundColor], never brand/primary. Lit and far-edge alphas
  /// differ so the silhouette reads as a catch of light, not a drawn outline.
  static const double glassEdgeRimWidth =
      DsMessagingDesktopMetrics.glassEdgeRimWidth;

  /// Lit-side specular alpha on a dark canvas (≈ 0.16).
  static const int glassEdgeRimHiAlphaDark =
      DsMessagingDesktopMetrics.glassEdgeRimHiAlphaDark;

  /// Lit-side specular alpha on a light canvas (≈ 0.38).
  static const int glassEdgeRimHiAlphaLight =
      DsMessagingDesktopMetrics.glassEdgeRimHiAlphaLight;

  /// Shadow-side specular alpha on a dark canvas (≈ 0.03).
  static const int glassEdgeRimLoAlphaDark =
      DsMessagingDesktopMetrics.glassEdgeRimLoAlphaDark;

  /// Shadow-side specular alpha on a light canvas (≈ 0.08).
  static const int glassEdgeRimLoAlphaLight =
      DsMessagingDesktopMetrics.glassEdgeRimLoAlphaLight;

  /// Bright catch of light on the lit side of the silhouette.
  static Color glassEdgeRimHi({
    required bool isDark,
    GlassSlots slots = GlassSlots.defaults,
  }) => chromeForegroundColor.withAlpha(
    isDark
        ? slots.value('glassEdgeRimHiAlphaDark', glassEdgeRimHiAlphaDark)
        : slots.value('glassEdgeRimHiAlphaLight', glassEdgeRimHiAlphaLight),
  );

  /// Soft edge definition on the side facing away from the light.
  static Color glassEdgeRimLo({
    required bool isDark,
    GlassSlots slots = GlassSlots.defaults,
  }) => chromeForegroundColor.withAlpha(
    isDark
        ? slots.value('glassEdgeRimLoAlphaDark', glassEdgeRimLoAlphaDark)
        : slots.value('glassEdgeRimLoAlphaLight', glassEdgeRimLoAlphaLight),
  );

  /// Window inset of the unified content region on every edge. Narrow (4) by
  /// Page inset inside the unified main content region. Every single-pane

  /// Page inset inside the unified main content region. Every single-pane
  /// destination (Settings, Models, Skill Hub, Plugins, Monitoring, Mobile
  /// Relay) uses this same padding so content does not hug the region chrome.
  static const EdgeInsets mainPanePadding =
      DsMessagingDesktopMetrics.mainPanePadding;

  /// Outer corner radius of the unified content region's clip — concentric
  /// with the window: [windowCornerRadius] − [mainCardMargin] = 24 − 4 = 20.
  static const double mainCardCornerRadius =
      DsMessagingDesktopMetrics.mainCardCornerRadius;

  /// Translucent overlay on shell glass — same alpha in both presets; overlay
  /// color flips with mode (light wash in dark, dark wash in light).
  static Color chromeGlassOverlay({required bool isDark, required int alpha}) =>
      Color.fromARGB(
        alpha,
        isDark ? 255 : 0,
        isDark ? 255 : 0,
        isDark ? 255 : 0,
      );

  /// Search capsule and similar chrome control fills on glass.
  static const int chromeControlFillAlpha =
      DsMessagingDesktopMetrics.chromeControlFillAlpha;

  static Color chromeControlFill({required bool isDark}) =>
      chromeGlassOverlay(isDark: isDark, alpha: chromeControlFillAlpha);

  /// Shared light-on-glass foreground for shell chrome — identical in both
  /// presets. Widgets must resolve icon, label, and search chrome through
  /// the helpers below; do not branch on theme or hardcode divergent colors.
  static const Color chromeForegroundColor = Colors.white;

  /// Resting chrome icon alpha on glass (both presets).
  static const int chromeIconMutedAlpha =
      DsMessagingDesktopMetrics.chromeIconMutedAlpha;

  /// Search field border alpha on glass (both presets).
  static const int chromeSearchBorderAlpha =
      DsMessagingDesktopMetrics.chromeSearchBorderAlpha;

  /// Search field placeholder alpha on glass (both presets).
  static const int chromeSearchPlaceholderAlpha =
      DsMessagingDesktopMetrics.chromeSearchPlaceholderAlpha;

  /// Primary foreground on shell chrome (icons, selected tab labels).
  static Color chromeForeground() => chromeForegroundColor;

  /// Resting icon on shell chrome.
  static Color chromeIconMuted() =>
      chromeForegroundColor.withAlpha(chromeIconMutedAlpha);

  /// Search field border on shell chrome.
  static Color chromeSearchBorder() =>
      chromeForegroundColor.withAlpha(chromeSearchBorderAlpha);

  /// Search field icon on shell chrome.
  static Color chromeSearchIcon() => chromeIconMuted();

  /// Search field placeholder text on shell chrome.
  static Color chromeSearchPlaceholder() =>
      chromeForegroundColor.withAlpha(chromeSearchPlaceholderAlpha);

  static const double searchFieldHeight =
      DsMessagingDesktopMetrics.searchFieldHeight;

  /// Vertical rhythm between stacked primary sidebar controls and the next
  /// semantic row. Search → action and action → group label use one gap.
  static const double sidebarPrimaryControlGap =
      DsMessagingDesktopMetrics.sidebarPrimaryControlGap;

  /// Height of the sidebar top row that hosts the native macOS traffic-light
  /// cluster. The row replaces the old sidebar heading text; the lights
  /// overlay it vertically centered with an equal left inset.
  static const double trafficLightRowExtent =
      DsMessagingDesktopMetrics.trafficLightRowExtent;

  /// Height of the sidebar's first row on flat shells (the Dashboard plain
  /// sidebar): vertically centred on the native traffic-light cluster, it
  /// hosts the search capsule and the column's actions.
  static const double sidebarTopRowExtent =
      DsMessagingDesktopMetrics.sidebarTopRowExtent;

  /// Outer geometry of one sidebar list row, shared by the conversation
  /// list and the index rows (Features, Settings) so every sidebar list
  /// reads with the same metrics.
  static const double sidebarRowExtent =
      DsMessagingDesktopMetrics.sidebarRowExtent;

  /// Height of one single-line index row (Features, Settings): shorter
  /// than the two-line conversation row but sharing its horizontal inset,
  /// radius and fills, so icons sit on the avatar column's axis.
  static const double sidebarIndexRowExtent =
      DsMessagingDesktopMetrics.sidebarIndexRowExtent;
  static const double sidebarRowGap = DsMessagingDesktopMetrics.sidebarRowGap;
  static const double sidebarRowHorizontalInset =
      DsMessagingDesktopMetrics.sidebarRowHorizontalInset;
  static const double sidebarRowLeadingExtent =
      DsMessagingDesktopMetrics.sidebarRowLeadingExtent;
  static const double sidebarRowIconExtent =
      DsMessagingDesktopMetrics.sidebarRowIconExtent;
  static const double sidebarRowLabelGap =
      DsMessagingDesktopMetrics.sidebarRowLabelGap;

  /// Alpha (0-255) of the flat sidebar row's hover wash.
  static const int sidebarRowHoverAlpha =
      DsMessagingDesktopMetrics.sidebarRowHoverAlpha;

  /// Width of the pinned avatar column at a hosted sidebar's left edge.
  static const double avatarColumnExtent =
      DsMessagingDesktopMetrics.avatarColumnExtent;

  /// Row height of one avatar in that column.
  static const double avatarColumnTileExtent =
      DsMessagingDesktopMetrics.avatarColumnTileExtent;

  /// Reserved width of the traffic-light anchor at a sidebar card top-left;
  /// the native cluster (three buttons plus equal edge insets) overlays this
  /// zone, so list content must not start left of it.
  static const double trafficLightAnchorExtent =
      DsMessagingDesktopMetrics.trafficLightAnchorExtent;

  static const double windowCornerRadius =
      DsMessagingDesktopMetrics.windowCornerRadius;

  static const double hairline = DsMessagingDesktopMetrics.hairline;
}
