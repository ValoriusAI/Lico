import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/frontend/shared/ui/continuous_stroke.dart';
import 'package:licoup/src/frontend/shared/ui/lico_loading_indicator.dart';

import 'package:licoup/src/frontend/l10n/lico_strings.dart';
import 'package:licoup/src/frontend/shared/ui/messaging_desktop_tokens.dart';
import 'package:licoup/src/frontend/shared/ui/lico_icon_button.dart';
import 'package:licoup/src/frontend/shared/ui/lico_radius.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';

class CanonicalGroupFailureCapsule extends StatefulWidget {
  const CanonicalGroupFailureCapsule({
    super.key,
    required this.code,
    required this.failureRef,
    required this.recovery,
    required this.copyBlob,
    required this.onCopy,
    this.onDismiss,
    this.autoDismissDuration = defaultAutoDismissDuration,
  });

  static const Duration defaultAutoDismissDuration = Duration(seconds: 10);
  static const Duration _hoverResumeDelay = Duration(seconds: 4);

  final String code;
  final String failureRef;
  final String recovery;
  final String copyBlob;
  final Future<void> Function(String) onCopy;
  final VoidCallback? onDismiss;
  final Duration? autoDismissDuration;

  @override
  State<CanonicalGroupFailureCapsule> createState() =>
      _CanonicalGroupFailureCapsuleState();
}

class _CanonicalGroupFailureCapsuleState
    extends State<CanonicalGroupFailureCapsule> {
  Timer? _autoDismissTimer;
  bool _hovered = false;

  @override
  void initState() {
    super.initState();
    _scheduleAutoDismiss(widget.autoDismissDuration);
  }

  @override
  void didUpdateWidget(covariant CanonicalGroupFailureCapsule oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.code != oldWidget.code ||
        widget.failureRef != oldWidget.failureRef ||
        widget.autoDismissDuration != oldWidget.autoDismissDuration ||
        (widget.onDismiss == null) != (oldWidget.onDismiss == null)) {
      _scheduleAutoDismiss(widget.autoDismissDuration);
    }
  }

  @override
  void dispose() {
    _autoDismissTimer?.cancel();
    super.dispose();
  }

  void _scheduleAutoDismiss(Duration? duration) {
    _autoDismissTimer?.cancel();
    _autoDismissTimer = null;
    if (_hovered || widget.onDismiss == null || duration == null) return;
    if (duration <= Duration.zero) return;
    _autoDismissTimer = Timer(duration, () {
      if (!mounted || _hovered) return;
      widget.onDismiss?.call();
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    final strings = LicoStrings.of(context);
    final reference = widget.failureRef.isEmpty
        ? widget.code
        : widget.failureRef;
    final guidance = strings.groupConversationFailureRecovery(widget.recovery);
    const radius =
        MessagingDesktopMetrics.conversationHeaderCapsuleCornerRadius;
    return MouseRegion(
      onEnter: (_) {
        _hovered = true;
        _autoDismissTimer?.cancel();
        _autoDismissTimer = null;
      },
      onExit: (_) {
        _hovered = false;
        _scheduleAutoDismiss(CanonicalGroupFailureCapsule._hoverResumeDelay);
      },
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: DsCanonicalGroupFailureCapsule.maxWidth,
        ),
        child: DecoratedBox(
          key: const Key('canonical-group-failure'),
          decoration: continuousHairlineDecoration(
            color: colors.surfaceRaised,
            borderRadius: BorderRadius.circular(radius),
            stroke: colors.error.withValues(
              alpha: DsCanonicalGroupFailureCapsule.strokeAlpha,
            ),
            strokeWidth: DsCanonicalGroupFailureCapsule.strokeWidth,
            shadows: [
              BoxShadow(
                color: Colors.black.withValues(
                  alpha: colors.isDark
                      ? DsCanonicalGroupFailureCapsule.shadowsDarkAlpha
                      : DsCanonicalGroupFailureCapsule.shadowsLightAlpha,
                ),
                blurRadius: DsCanonicalGroupFailureCapsule.shadowsBlurRadius,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Padding(
            padding: DsCanonicalGroupFailureCapsule.padding,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.error_outline_rounded,
                  size: DsCanonicalGroupFailureCapsule.errorIconSize,
                  color: colors.error,
                ),
                const SizedBox(
                  width: DsCanonicalGroupFailureCapsule.messageGap,
                ),
                Flexible(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        strings.groupConversationFailureSummary(
                          widget.code,
                          reference,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: colors.error,
                          fontSize:
                              DsCanonicalGroupFailureCapsule.referenceFontSize,
                          fontWeight: DsCanonicalGroupFailureCapsule
                              .referenceFontWeight,
                        ),
                      ),
                      if (guidance.isNotEmpty) ...[
                        const SizedBox(
                          height: DsCanonicalGroupFailureCapsule.guidanceGap,
                        ),
                        Text(
                          guidance,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: colors.textMuted,
                            fontSize:
                                DsCanonicalGroupFailureCapsule.guidanceFontSize,
                            height: DsCanonicalGroupFailureCapsule
                                .guidanceLineHeight,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: DsCanonicalGroupFailureCapsule.copyGap),
                LicoIconButton(
                  key: const Key('canonical-group-failure-copy'),
                  icon: Icon(Icons.copy_outlined, color: colors.error),
                  tooltip: strings.copyFailureReport,
                  size: LicoIconButtonSize.small,
                  shape: LicoIconButtonShape.concentric,
                  radius: LicoRadius.nested(radius, 6),
                  onPressed: () => unawaited(widget.onCopy(widget.copyBlob)),
                ),
                if (widget.onDismiss != null) ...[
                  const SizedBox(
                    width: DsCanonicalGroupFailureCapsule.dismissGap,
                  ),
                  LicoIconButton(
                    key: const Key('canonical-group-failure-dismiss'),
                    icon: Icon(Icons.close_rounded, color: colors.textMuted),
                    tooltip: strings.dismissFailureReport,
                    size: LicoIconButtonSize.small,
                    shape: LicoIconButtonShape.concentric,
                    radius: LicoRadius.nested(radius, 6),
                    onPressed: widget.onDismiss,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class CanonicalGroupLoadingOrEmpty extends StatelessWidget {
  const CanonicalGroupLoadingOrEmpty({super.key, required this.loading});

  final bool loading;

  @override
  Widget build(BuildContext context) {
    final strings = LicoStrings.of(context);
    final colors = context.licoColors;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (loading)
            const LicoLoadingIndicator()
          else
            Icon(
              Icons.groups_2_outlined,
              size: DsCanonicalGroupLoadingOrEmpty.groupIconSize,
              color: colors.textMuted,
            ),
          const SizedBox(height: DsCanonicalGroupLoadingOrEmpty.labelGap),
          Text(
            loading
                ? strings.loadingNativeHistories
                : strings.groupConversation,
            style: TextStyle(color: colors.textMuted),
          ),
        ],
      ),
    );
  }
}
