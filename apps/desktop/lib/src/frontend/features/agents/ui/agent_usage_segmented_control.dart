import 'package:material_ui/material_ui.dart';

import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/frontend/shared/ui/continuous_stroke.dart';
import 'package:licoup/src/frontend/shared/ui/lico_radius.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';

/// The single segmented-control recipe for the Token usage surface: one
/// connected capsule of segments with hairline dividers, a quiet hover
/// lift, and the brand accent reserved for the active segment. The window
/// picker and the grouping switch share this so the page speaks one
/// control language.
final class AgentUsageSegmentedTrack extends StatelessWidget {
  const AgentUsageSegmentedTrack({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    return Container(
      decoration: continuousHairlineDecoration(
        color: colors.isDark
            ? Colors.white.withAlpha(DsAgentUsageSegmentedTrack.colorAlphaByte2)
            : colors.surfaceLow,
        borderRadius: BorderRadius.circular(
          DsAgentUsageSegmentedTrack.borderRadius,
        ),
        stroke: colors.isDark
            ? colors.line.withAlpha(DsAgentUsageSegmentedTrack.strokeAlphaByte)
            : colors.line,
        strokeWidth: DsAgentUsageSegmentedTrack.strokeWidth,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var index = 0; index < children.length; index++) ...[
            Flexible(child: children[index]),
            if (index < children.length - 1)
              Container(
                width: DsAgentUsageSegmentedTrack.width,
                height: DsAgentUsageSegmentedTrack.height,
                color: colors.line.withAlpha(
                  DsAgentUsageSegmentedTrack.colorAlphaByte,
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// One segment inside an [AgentUsageSegmentedTrack].
final class AgentUsageSegment extends StatefulWidget {
  const AgentUsageSegment({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  State<AgentUsageSegment> createState() => _AgentUsageSegmentState();
}

final class _AgentUsageSegmentState extends State<AgentUsageSegment> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    final enabled = widget.onTap != null;
    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: DsAgentUsageSegment.duration,
          constraints: const BoxConstraints(
            minHeight: DsAgentUsageSegment.constraintsMinHeight,
          ),
          padding: DsAgentUsageSegment.padding,
          decoration: BoxDecoration(
            color: widget.selected
                ? (colors.isDark
                      ? Colors.white.withValues(
                          alpha: DsAgentUsageSegment.colorAlpha,
                        )
                      : colors.selectedSurface)
                : _hovered && enabled
                ? (colors.isDark
                      ? Colors.white.withAlpha(
                          DsAgentUsageSegment.colorAlphaByte,
                        )
                      : colors.hoverOverlay)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(LicoRadius.chip),
            border: widget.selected
                ? Border.all(
                    color: colors.isDark
                        ? Colors.white.withValues(
                            alpha: DsAgentUsageSegment.borderColorAlpha,
                          )
                        : colors.brandBorder,
                    width: DsAgentUsageSegment.borderAllWidth,
                  )
                : null,
          ),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Text(
              widget.label,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: widget.selected ? colors.text : colors.textMuted,
                fontSize: DsAgentUsageSegment.fontSize,
                fontWeight: widget.selected
                    ? DsAgentUsageSegment.selectedFontWeight
                    : DsAgentUsageSegment.unselectedFontWeight,
                height: DsAgentUsageSegment.lineHeight,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
