import 'package:material_ui/material_ui.dart';

import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/frontend/l10n/lico_strings.dart';
import 'package:licoup/src/contracts/target_candidate.dart';
import 'package:licoup/src/frontend/features/agents/ui/agent_conversation_display_names.dart';
import 'package:licoup/src/frontend/shared/ui/agent_brand_icon.dart';
import 'package:licoup/src/frontend/shared/ui/continuous_stroke.dart';
import 'package:licoup/src/frontend/shared/ui/lico_radius.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';

class TargetCard extends StatelessWidget {
  const TargetCard({
    super.key,
    required this.target,
    required this.onInspect,
    required this.onPlan,
  });

  final TargetCandidate target;
  final ValueChanged<String> onInspect;
  final ValueChanged<String> onPlan;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    final strings = LicoStrings.of(context);
    return Card(
      elevation: 0,
      color: colors.surface,
      shape: ContinuousRoundedBorder(
        borderRadius: BorderRadius.circular(LicoRadius.card),
        side: BorderSide(color: colors.line),
      ),
      child: Padding(
        padding: DsTargetCard.padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                AgentBrandIcon(
                  target: target,
                  selected: target.status != 'not-detected',
                  detected: target.status != 'not-detected',
                  size: DsTargetCard.brandTileSize,
                  iconSize: DsTargetCard.brandIconSize,
                ),
                const SizedBox(width: DsTargetCard.titleGap),
                Expanded(child: _TargetTitle(target: target)),
              ],
            ),
            const SizedBox(height: DsTargetCard.kindAndActionsGap),
            Wrap(
              spacing: DsTargetCard.kindAndActionsSpacing,
              runSpacing: DsTargetCard.kindAndActionsRunSpacing,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: DsTargetCard.kindMaxWidth,
                  ),
                  child: Text(
                    strings.targetKindLabel(target.kind),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: colors.textMuted,
                      fontSize: DsTargetCard.kindFontSize,
                    ),
                  ),
                ),
                Wrap(
                  spacing: DsTargetCard.actionsSpacing,
                  runSpacing: DsTargetCard.actionsRunSpacing,
                  children: [
                    TextButton(
                      onPressed: () => onInspect(target.target),
                      child: Text(strings.inspect),
                    ),
                    FilledButton(
                      onPressed: () => onPlan(target.target),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(
                          DsTargetCard.planButtonMinWidth,
                          DsTargetCard.planButtonMinHeight,
                        ),
                      ),
                      child: Text(
                        strings.plan,
                        style: const TextStyle(
                          fontSize: DsTargetCard.actionFontSize,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TargetTitle extends StatelessWidget {
  const _TargetTitle({required this.target});

  final TargetCandidate target;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    final strings = LicoStrings.of(context);
    final configured = target.configured;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          agentConversationTargetDisplayName(target),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: DsTargetTitle.nameFontSize,
          ),
        ),
        Row(
          children: [
            Container(
              width: DsTargetTitle.dotWidth,
              height: DsTargetTitle.dotHeight,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: configured ? colors.success : colors.textMuted,
              ),
            ),
            const SizedBox(width: DsTargetTitle.labelGap),
            Text(
              configured ? strings.configured : strings.notConfigured,
              style: TextStyle(
                color: configured ? colors.success : colors.textMuted,
                fontSize: DsTargetTitle.configuredFontSize,
                fontWeight: DsTargetTitle.configuredFontWeight,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
