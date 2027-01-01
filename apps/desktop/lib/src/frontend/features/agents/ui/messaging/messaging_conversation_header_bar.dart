import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/frontend/shared/ui/lico_window_drag_region.dart';

import 'package:licoup/src/frontend/features/agents/ui/messaging/messaging_header_directive_controls.dart';
import 'package:licoup/src/frontend/layout/layout_destination_presentation.dart';
import 'package:licoup/src/frontend/shared/platform/client_platform.dart';
import 'package:licoup/src/frontend/shared/ui/continuous_stroke.dart';
import 'package:licoup/src/frontend/shared/ui/lico_window_ground.dart';
import 'package:licoup/src/frontend/appearance/design_styles.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';
import 'package:licoup/src/frontend/shared/messaging/messaging_traffic_light_anchor.dart';

/// Default height of the flat conversation header; presentations may
/// declare `conversationHeaderBarExtent` (Desktop: 52).
const double messagingConversationHeaderBarExtent =
    DsMessagingConversationHeaderBar.messagingConversationHeaderBarExtent;

/// The active presentation's bar extent.
double messagingConversationHeaderExtentOf(BuildContext context) =>
    maybeLayoutAgentsPresentationOf(context)?.conversationHeaderBarExtent ??
    messagingConversationHeaderBarExtent;

/// Avatar diameter inside the flat conversation header: extent − 24
/// (28 in a 52 bar, 36 in a 60 bar).
double messagingConversationHeaderBarAvatarExtentOf(BuildContext context) =>
    messagingConversationHeaderExtentOf(context) - 24;

/// Glyph size for a mark drawn inside the header avatar.
const double messagingConversationHeaderBarAvatarMarkExtent =
    DsMessagingConversationHeaderBar
        .messagingConversationHeaderBarAvatarMarkExtent;

/// Whether the active profile draws the desktop conversation header as a flat
/// bar instead of floating capsules.
bool messagingConversationHeaderUsesBar(BuildContext context) =>
    !isMobileClientPlatform(context) &&
    maybeLayoutAgentsPresentationOf(context)?.conversationHeaderStyle ==
        LayoutConversationHeaderStyle.bar;

/// Flat full-width conversation header: identity on the left, actions on the
/// right and a hairline along the bottom edge. The fill is translucent so the
/// transcript stays faintly visible as it scrolls beneath.
final class MessagingConversationHeaderBar extends StatelessWidget {
  const MessagingConversationHeaderBar({
    super.key,
    required this.avatar,
    required this.title,
    this.subtitle = '',
    this.switcherTriggerKey,
    this.actions = const <Widget>[],
  });

  final Widget avatar;
  final String title;
  final String subtitle;

  /// When set, the identity acts as the switcher trigger; when null the
  /// identity renders without the chevron affordance.
  final Key? switcherTriggerKey;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    final isDark = colors.isDark;
    final identity = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        avatar,
        const SizedBox(width: DsMessagingConversationHeaderBar.identityWidth),
        Flexible(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                key: const Key('messaging-conversation-header-bar-title'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: colors.text,
                  fontSize: isDark
                      ? DsMessagingConversationHeaderBar.identityDarkFontSize
                      : DsMessagingConversationHeaderBar.identityLightFontSize,
                  height: DsMessagingConversationHeaderBar.identityLineHeight2,
                  fontWeight:
                      DsMessagingConversationHeaderBar.identityFontWeight,
                ),
              ),
              if (subtitle.isNotEmpty)
                Text(
                  subtitle,
                  key: const Key('messaging-conversation-header-bar-subtitle'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.textMuted,
                    fontSize: DsMessagingConversationHeaderBar.identityFontSize,
                    height: DsMessagingConversationHeaderBar.identityLineHeight,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
    final blur = context.designStyles.overlayStandardBlur;
    // Spec §9: no live blur over the animated ambient layer — the bar takes
    // a near-opaque fill instead.
    final animates = LicoWindowGroundScope.animatesAmbientOf(context);
    final fill = isDark
        ? DsMessagingConversationHeaderBar.fillDarkColor
        : colors.surfaceSunken.withValues(
            alpha: animates
                ? DsMessagingConversationHeaderBar.fillAnimatesAlpha
                : DsMessagingConversationHeaderBar.fillWithoutAnimatesAlpha,
          );
    final body = CustomPaint(
      foregroundPainter: ContinuousEdgeHairlinePainter(
        color: isDark
            ? DsMessagingConversationHeaderBar.bodyForegroundPainterDarkColor
            : colors.line,
        edge: AxisDirection.down,
      ),
      child: ColoredBox(
        color: fill,
        child: Stack(
          children: [
            const Positioned.fill(
              child: LicoWindowDragRegion(child: SizedBox.expand()),
            ),
            Padding(
              // While the native lights sit inside this detail card (sidebar
              // pinned right), the identity capsule yields the cluster zone.
              padding: EdgeInsets.only(
                left:
                    18 +
                    (MessagingTrafficLightLeadingClearance.maybeOf(
                          context,
                        )?.leadingExtent ??
                        0),
                right: DsMessagingConversationHeaderBar.bodyRight,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: switcherTriggerKey == null
                          ? identity
                          : MessagingHeaderSwitcherTrigger(
                              triggerKey: switcherTriggerKey!,
                              identity: identity,
                            ),
                    ),
                  ),
                  if (actions.isNotEmpty) ...[
                    const SizedBox(
                      width: DsMessagingConversationHeaderBar.bodyWidth2,
                    ),
                    for (var index = 0; index < actions.length; index++) ...[
                      if (index > 0)
                        const SizedBox(
                          width: DsMessagingConversationHeaderBar.bodyWidth,
                        ),
                      actions[index],
                    ],
                  ],
                  const MessagingHeaderCollapseControl(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    return SizedBox(
      key: const Key('messaging-conversation-header-bar'),
      width: double.infinity,
      height: messagingConversationHeaderExtentOf(context),
      child: animates
          ? body
          : ClipRect(
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
                child: body,
              ),
            ),
    );
  }
}
