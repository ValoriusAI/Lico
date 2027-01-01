import 'package:material_ui/material_ui.dart';

import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/frontend/layout/layout_palette.dart';
import 'package:licoup/src/frontend/shared/ui/continuous_stroke.dart';
import 'package:licoup/src/frontend/shared/ui/lico_preview_window.dart';
import 'package:licoup/src/contracts/presentation/layout_style.dart';

final class DesktopDesktopPreviewMetadata {
  const DesktopDesktopPreviewMetadata({
    required this.styleIdentity,
    required this.structuralLandmarks,
  });

  final String styleIdentity;
  final List<String> structuralLandmarks;
}

const DesktopDesktopPreviewMetadata desktopDesktopPreviewMetadata =
    DesktopDesktopPreviewMetadata(
      styleIdentity: 'spacious-card-desktop',
      structuralLandmarks: <String>[
        'work-area',
        'floating-dock',
        'chat-sidebar',
      ],
    );

Widget buildDesktopDesktopPreview(BuildContext context, LayoutStyleId? style) =>
    const DesktopDesktopPreview();

/// A deterministic, non-interactive layout-picker thumbnail of the Desktop
/// shell: the work-area card on the left with its title row and the floating
/// dock at its bottom, beside the chat sidebar card with its avatar column,
/// messages and composer.
final class DesktopDesktopPreview extends StatelessWidget {
  const DesktopDesktopPreview({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.layoutPalette;
    // Thumbnail, not material proof: surfaces use the palette's opaque card
    // colors so the structure reads at selector size in both themes.
    final cardLine = colors.line.withAlpha(
      colors.isDark
          ? DsDesktopDesktopPreview.cardLineDarkAlphaByte
          : DsDesktopDesktopPreview.cardLineLightAlphaByte,
    );
    Decoration card() => LicoPreviewWindow.infoCard(colors);
    const bar = LicoPreviewWindow.bar;
    return Semantics(
      container: true,
      image: true,
      label: desktopDesktopPreviewMetadata.styleIdentity,
      child: LicoPreviewWindow(
        key: const ValueKey<String>('desktop-desktop-preview'),
        colors: colors,
        child: Padding(
          padding: DsDesktopDesktopPreview.padding8,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: 13,
                child: DecoratedBox(
                  key: const ValueKey<String>(
                    'desktop-desktop-preview-main-canvas',
                  ),
                  decoration: card(),
                  child: Padding(
                    padding: DsDesktopDesktopPreview.padding7,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            LicoPreviewWindow.trafficLights(dot: 3),
                            const SizedBox(
                              width: DsDesktopDesktopPreview.width6,
                            ),
                            bar(
                              5,
                              colors.primary.withAlpha(
                                DsDesktopDesktopPreview.alphaByte2,
                              ),
                              height: DsDesktopDesktopPreview.barHeight2,
                            ),
                            const SizedBox(
                              width: DsDesktopDesktopPreview.width5,
                            ),
                            bar(22, LicoPreviewWindow.titleBar(colors)),
                          ],
                        ),
                        const SizedBox(height: DsDesktopDesktopPreview.height8),
                        Expanded(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: [
                              for (var index = 0; index < 3; index++)
                                Container(
                                  width: DsDesktopDesktopPreview.width4,
                                  height: index == 1
                                      ? DsDesktopDesktopPreview.height7
                                      : DsDesktopDesktopPreview.height6,
                                  decoration: BoxDecoration(
                                    color: index == 1
                                        ? colors.primary.withAlpha(
                                            DsDesktopDesktopPreview
                                                .colorAlphaByte4,
                                          )
                                        : colors.line.withAlpha(
                                            DsDesktopDesktopPreview
                                                .colorAlphaByte3,
                                          ),
                                    borderRadius: BorderRadius.circular(
                                      DsDesktopDesktopPreview.borderRadius4,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        Center(
                          child: Container(
                            key: const ValueKey<String>(
                              'desktop-desktop-preview-dock',
                            ),
                            height: DsDesktopDesktopPreview.height5,
                            padding: DsDesktopDesktopPreview.padding6,
                            decoration: continuousHairlineDecoration(
                              color: colors.background,
                              borderRadius: BorderRadius.circular(
                                DsDesktopDesktopPreview.borderRadius3,
                              ),
                              stroke: cardLine,
                              strokeWidth: DsDesktopDesktopPreview.strokeWidth2,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                for (var index = 0; index < 6; index++)
                                  Padding(
                                    padding: DsDesktopDesktopPreview.padding5,
                                    child: Container(
                                      width: DsDesktopDesktopPreview.width3,
                                      height: DsDesktopDesktopPreview.height4,
                                      decoration: BoxDecoration(
                                        color: index == 0
                                            ? colors.primary
                                            : LicoPreviewWindow.textBar(colors),
                                        borderRadius: BorderRadius.circular(
                                          DsDesktopDesktopPreview.borderRadius2,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: DsDesktopDesktopPreview.width2),
              Expanded(
                flex: 7,
                child: DecoratedBox(
                  key: const ValueKey<String>(
                    'desktop-desktop-preview-conversation',
                  ),
                  decoration: card(),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: DsDesktopDesktopPreview.padding4,
                        child: Column(
                          children: [
                            for (var index = 0; index < 4; index++)
                              Padding(
                                padding: DsDesktopDesktopPreview.padding3,
                                child: Container(
                                  width: DsDesktopDesktopPreview.width,
                                  height: DsDesktopDesktopPreview.height3,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: index == 0
                                        ? colors.primary.withAlpha(
                                            DsDesktopDesktopPreview
                                                .colorAlphaByte2,
                                          )
                                        : colors.line.withAlpha(
                                            DsDesktopDesktopPreview
                                                .colorAlphaByte,
                                          ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Padding(
                          padding: DsDesktopDesktopPreview.padding2,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              bar(24, LicoPreviewWindow.titleBar(colors)),
                              const Spacer(),
                              for (var index = 0; index < 2; index++)
                                Align(
                                  alignment: index == 0
                                      ? Alignment.centerLeft
                                      : Alignment.centerRight,
                                  child: Padding(
                                    padding: DsDesktopDesktopPreview.padding,
                                    child: bar(
                                      index == 0 ? 22 : 28,
                                      index == 0
                                          ? LicoPreviewWindow.textBar(colors)
                                          : colors.primary.withAlpha(
                                              DsDesktopDesktopPreview.alphaByte,
                                            ),
                                      height: DsDesktopDesktopPreview.barHeight,
                                    ),
                                  ),
                                ),
                              const SizedBox(
                                height: DsDesktopDesktopPreview.height2,
                              ),
                              Container(
                                key: const ValueKey<String>(
                                  'desktop-desktop-preview-composer',
                                ),
                                height: DsDesktopDesktopPreview.height,
                                decoration: continuousHairlineDecoration(
                                  color: colors.background,
                                  stroke: cardLine,
                                  strokeWidth:
                                      DsDesktopDesktopPreview.strokeWidth,
                                  borderRadius: BorderRadius.circular(
                                    DsDesktopDesktopPreview.borderRadius,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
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
