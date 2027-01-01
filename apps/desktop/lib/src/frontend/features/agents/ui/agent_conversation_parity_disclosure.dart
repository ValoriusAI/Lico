import 'package:material_ui/material_ui.dart';
import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/contracts/target_candidate.dart';
import 'package:licoup/src/frontend/shared/ui/lico_pane_card.dart';
import 'package:licoup/src/frontend/l10n/lico_strings.dart';
import 'package:licoup/src/frontend/shared/ui/continuous_stroke.dart';
import 'package:licoup/src/frontend/shared/ui/lico_radius.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';

/// Sanitized copy for deterministic conversation-send unavailability.
/// Never includes paths, digests, hostnames, or machine identity.
class ConversationSendAvailabilityCopy {
  const ConversationSendAvailabilityCopy({
    required this.reasonCode,
    required this.reasonLabel,
    required this.unblockLabel,
    required this.unblockAction,
  });

  final String reasonCode;
  final String reasonLabel;
  final String? unblockLabel;
  final ConversationSendUnblockAction? unblockAction;
}

enum ConversationSendUnblockAction { rescanAgents, authorizeRuntime }

ConversationSendAvailabilityCopy conversationSendAvailabilityCopy({
  required LicoStrings strings,
  required String reasonCode,
}) {
  final normalized = reasonCode.trim().isEmpty
      ? 'runtime_message_send_unavailable'
      : reasonCode.trim();
  final label = strings.conversationParityReason(normalized);
  final action = switch (normalized) {
    'native_agent_executable_not_detected' ||
    'native_agent_runtime_profile_unavailable' ||
    'runtime_message_send_unavailable' =>
      ConversationSendUnblockAction.rescanAgents,
    'antigravity_auth_required' =>
      ConversationSendUnblockAction.authorizeRuntime,
    _ => null,
  };
  final unblockLabel = switch (action) {
    ConversationSendUnblockAction.authorizeRuntime =>
      strings.conversationAuthorizeRuntimeAction,
    null => null,
    _ => strings.refreshAgents,
  };
  return ConversationSendAvailabilityCopy(
    reasonCode: normalized,
    reasonLabel: label,
    unblockLabel: unblockLabel,
    unblockAction: action,
  );
}

class ConversationParityDisclosurePanel extends StatelessWidget {
  const ConversationParityDisclosurePanel({
    super.key,
    required this.target,
    this.compact = false,
  });

  final TargetCandidate target;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    final strings = LicoStrings.of(context);
    final readiness = target.conversationReadiness;
    final color = switch (readiness) {
      'ready' => colors.success,
      'partial' || 'unverified' => colors.warning,
      'failed' || 'blocked' => colors.error,
      _ => colors.textMuted,
    };
    final matrix = target.conversationCapabilityMatrix;
    final codes = target.conversationSummaryCodes;
    final evidenceAge = target.conversationEvidenceAge.isEmpty
        ? 'absent'
        : target.conversationEvidenceAge;
    final structuralCause = codes.isNotEmpty
        ? codes.first
        : target.conversationBlocker.trim();

    return MenuAnchor(
      key: const Key('conversation-parity-disclosure'),
      consumeOutsideTap: true,
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(
          (colors.isDark
              ? LicoPaneGlass.contentInnerCardFill
              : colors.surfaceLow),
        ),
        elevation: const WidgetStatePropertyAll(6),
        shape: WidgetStatePropertyAll(
          ContinuousRoundedBorder(
            borderRadius: BorderRadius.circular(LicoRadius.floating),
            side: BorderSide(color: colors.line),
          ),
        ),
        padding: const WidgetStatePropertyAll(
          DsConversationParityDisclosurePanel.padding2,
        ),
        maximumSize: WidgetStatePropertyAll(
          Size(
            compact
                ? DsConversationParityDisclosurePanel.maximumSizeCompactWidth
                : DsConversationParityDisclosurePanel.maximumSizeRegularWidth,
            DsConversationParityDisclosurePanel.maximumSizeHeight,
          ),
        ),
      ),
      menuChildren: [
        SizedBox(
          width: compact
              ? DsConversationParityDisclosurePanel.menuChildrenCompactWidth
              : DsConversationParityDisclosurePanel.menuChildrenRegularWidth,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _DisclosureLine(
                label: strings.conversationParityEvidenceAge,
                value: strings.conversationParityEvidenceAgeValue(evidenceAge),
                valueKey: const Key('conversation-parity-evidence-age'),
              ),
              if (structuralCause.isNotEmpty)
                _DisclosureLine(
                  label: strings.conversationParityEvidenceNote,
                  value: strings.conversationParityReason(structuralCause),
                  valueKey: const Key('conversation-parity-blocked-cause'),
                ),
              const SizedBox(
                height: DsConversationParityDisclosurePanel.menuChildrenHeight2,
              ),
              Text(
                strings.conversationParityCapabilities,
                style: TextStyle(
                  color: colors.textMuted,
                  fontSize:
                      DsConversationParityDisclosurePanel.menuChildrenFontSize3,
                  fontWeight: DsConversationParityDisclosurePanel
                      .menuChildrenFontWeight2,
                ),
              ),
              const SizedBox(
                height: DsConversationParityDisclosurePanel.menuChildrenHeight,
              ),
              KeyedSubtree(
                key: const Key('conversation-parity-capabilities'),
                child: matrix.isEmpty
                    ? Text(
                        strings.conversationParityCapabilitiesUnavailable,
                        style: TextStyle(
                          color: colors.textMuted,
                          fontSize: DsConversationParityDisclosurePanel
                              .menuChildrenFontSize2,
                        ),
                      )
                    : Wrap(
                        spacing: DsConversationParityDisclosurePanel
                            .menuChildrenSpacing,
                        runSpacing: DsConversationParityDisclosurePanel
                            .menuChildrenRunSpacing,
                        children: matrix.entries
                            .map((entry) {
                              final supported = entry.value == true;
                              return Container(
                                padding: DsConversationParityDisclosurePanel
                                    .menuChildrenPadding,
                                decoration: BoxDecoration(
                                  color:
                                      (supported
                                              ? colors.success
                                              : colors.textMuted)
                                          .withValues(
                                            alpha:
                                                DsConversationParityDisclosurePanel
                                                    .menuChildrenColorAlpha,
                                          ),
                                  borderRadius: BorderRadius.circular(
                                    LicoRadius.well,
                                  ),
                                ),
                                child: Text(
                                  '${entry.key}:${supported ? 'yes' : 'no'}',
                                  style: TextStyle(
                                    color: colors.text,
                                    fontSize:
                                        DsConversationParityDisclosurePanel
                                            .menuChildrenFontSize,
                                    fontWeight:
                                        DsConversationParityDisclosurePanel
                                            .menuChildrenFontWeight,
                                  ),
                                ),
                              );
                            })
                            .toList(growable: false),
                      ),
              ),
            ],
          ),
        ),
      ],
      builder: (context, controller, child) {
        return InkWell(
          onTap: () {
            if (controller.isOpen) {
              controller.close();
            } else {
              controller.open();
            }
          },
          borderRadius: BorderRadius.circular(
            DsConversationParityDisclosurePanel.borderRadius2,
          ),
          child: Container(
            key: const Key('conversation-parity-readiness'),
            padding: DsConversationParityDisclosurePanel.padding,
            decoration: continuousHairlineDecoration(
              color: color.withValues(
                alpha: DsConversationParityDisclosurePanel.colorAlpha,
              ),
              borderRadius: BorderRadius.circular(
                DsConversationParityDisclosurePanel.borderRadius,
              ),
              stroke: color.withValues(
                alpha: DsConversationParityDisclosurePanel.strokeAlpha,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  strings.displayStatusValue(readiness),
                  style: TextStyle(
                    color: color,
                    fontSize: DsConversationParityDisclosurePanel.fontSize,
                    fontWeight: DsConversationParityDisclosurePanel.fontWeight,
                    letterSpacing:
                        DsConversationParityDisclosurePanel.letterSpacing,
                  ),
                ),
                const SizedBox(
                  width: DsConversationParityDisclosurePanel.width,
                ),
                Icon(
                  controller.isOpen
                      ? Icons.expand_less_rounded
                      : Icons.expand_more_rounded,
                  size: DsConversationParityDisclosurePanel.size,
                  color: color,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _DisclosureLine extends StatelessWidget {
  const _DisclosureLine({
    required this.label,
    required this.value,
    this.valueKey,
  });

  final String label;
  final String value;
  final Key? valueKey;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    return Padding(
      padding: DsDisclosureLine.padding,
      child: RichText(
        text: TextSpan(
          style: TextStyle(
            color: colors.textMuted,
            fontSize: DsDisclosureLine.textFontSize,
          ),
          children: [
            TextSpan(
              text: '$label: ',
              style: const TextStyle(
                fontWeight: DsDisclosureLine.textFontWeight2,
              ),
            ),
            TextSpan(
              text: value,
              style: TextStyle(
                color: colors.text,
                fontWeight: DsDisclosureLine.textFontWeight,
              ),
            ),
          ],
        ),
        key: valueKey,
      ),
    );
  }
}
