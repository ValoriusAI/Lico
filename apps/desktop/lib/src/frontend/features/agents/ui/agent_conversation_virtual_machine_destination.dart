import 'package:material_ui/material_ui.dart';

import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/frontend/l10n/lico_strings.dart';
import 'package:licoup/src/frontend/shared/ui/continuous_stroke.dart';
import 'package:licoup/src/frontend/shared/ui/lico_radius.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';

/// Shows the exact SSH destination selected for a VM-backed conversation.
///
/// The caller projects only the display-safe destination, keeping this shared
/// presentation component independent from target and runtime models.
class ConversationVirtualMachineDestinationChip extends StatelessWidget {
  const ConversationVirtualMachineDestinationChip({
    super.key,
    required this.destination,
  });

  final String destination;

  @override
  Widget build(BuildContext context) {
    if (destination.isEmpty) {
      return const SizedBox.shrink();
    }
    final colors = context.licoColors;
    final label = LicoStrings.of(context)
        .virtualMachineDestination(destination);
    return Tooltip(
      message: label,
      child: Semantics(
        label: label,
        child: Container(
          key: const Key('conversation-virtual-machine-destination'),
          constraints: const BoxConstraints(
            maxWidth: DsConversationVirtualMachineDestinationChip.maxWidth,
          ),
          padding: DsConversationVirtualMachineDestinationChip.padding,
          decoration: continuousHairlineDecoration(
            color: colors.primary.withValues(
              alpha:
                  DsConversationVirtualMachineDestinationChip.backgroundAlpha,
            ),
            borderRadius: BorderRadius.circular(LicoRadius.chip),
            stroke: colors.primary.withValues(
              alpha: DsConversationVirtualMachineDestinationChip.strokeAlpha,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.dns_outlined,
                size: DsConversationVirtualMachineDestinationChip.hostIconSize,
                color: colors.selectionInk,
              ),
              const SizedBox(
                width:
                    DsConversationVirtualMachineDestinationChip.destinationGap,
              ),
              Flexible(
                child: Text(
                  'SSH · $destination',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.selectionInk,
                    fontSize:
                        DsConversationVirtualMachineDestinationChip.fontSize,
                    fontWeight:
                        DsConversationVirtualMachineDestinationChip.fontWeight,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
