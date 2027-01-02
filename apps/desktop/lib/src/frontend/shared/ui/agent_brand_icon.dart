import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'package:licoup/src/frontend/appearance/design_values.g.dart';

import 'package:licoup/src/contracts/agent_product_identity.dart';
import 'package:licoup/src/contracts/target_candidate.dart';
import 'package:licoup/src/frontend/shared/ui/agent_brand_palette.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';

class AgentBrandIcon extends StatelessWidget {
  const AgentBrandIcon({
    super.key,
    required this.target,
    this.size = DsAgentBrandIcon.tileSize,
    this.iconSize = DsAgentBrandIcon.iconSize,
    this.selected = false,
    this.detected = true,
  });

  final TargetCandidate target;
  final double size;
  final double iconSize;
  final bool selected;
  final bool detected;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    final brightness = Theme.of(context).brightness;
    final key =
        resolveAgentBrandKey(target.target) ?? resolveAgentBrandKey(target.id);
    final asset = key == null
        ? null
        : resolveAgentBrandAsset(key, brightness: brightness);
    return SizedBox(
      width: size,
      height: size,
      child: Center(
        child: asset == null
            ? Icon(
                target.manual
                    ? Icons.edit_location_alt_outlined
                    : Icons.extension_outlined,
                size: iconSize,
                color: selected
                    ? colors.primary
                    : detected
                    ? colors.text
                    : colors.textMuted,
              )
            : asset.endsWith('.svg')
            ? SvgPicture.asset(
                asset,
                width: iconSize,
                height: iconSize,
                fit: BoxFit.contain,
                semanticsLabel:
                    agentProductDisplayName(target.target) ?? target.label,
                // Monochrome currentColor marks recolor with the theme; other
                // marks preserve their brand colors.
                theme: usesCurrentColorAgentBrandAsset(key!)
                    ? SvgTheme(currentColor: colors.text)
                    : null,
              )
            : Image.asset(
                asset,
                width: iconSize,
                height: iconSize,
                fit: BoxFit.contain,
                filterQuality: FilterQuality.high,
              ),
      ),
    );
  }
}
