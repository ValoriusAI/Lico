import 'package:material_ui/material_ui.dart';

import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/frontend/l10n/lico_strings.dart';
import 'package:licoup/src/frontend/shared/ui/lico_pane_card.dart';
import 'package:licoup/src/frontend/shared/ui/lico_radius.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';

final class HistorySessionHeader extends StatelessWidget {
  const HistorySessionHeader({
    super.key,
    required this.title,
    required this.subtitle,
    required this.showHeaderText,
    required this.searchable,
    required this.searchController,
    required this.searchHint,
    required this.searchQuery,
    required this.onSearchChanged,
    required this.onClearSearch,
    required this.leading,
    required this.trailing,
    required this.collapsible,
    required this.collapsed,
    required this.collapseTooltip,
    required this.expandTooltip,
    required this.onToggleCollapsed,
  });

  final String title;
  final String subtitle;
  final bool showHeaderText;
  final bool searchable;
  final TextEditingController searchController;
  final String searchHint;
  final String searchQuery;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onClearSearch;
  final Widget? leading;
  final Widget? trailing;
  final bool collapsible;
  final bool collapsed;
  final String collapseTooltip;
  final String expandTooltip;
  final VoidCallback onToggleCollapsed;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    final strings = LicoStrings.of(context);
    final iconOnlyCollapsedHeader = collapsed && !showHeaderText && !searchable;
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: DsHistorySessionHeader.headerHorizontalInset,
        vertical: iconOnlyCollapsedHeader
            ? 0
            : DsHistorySessionHeader.labelledVerticalInset,
      ),
      child: Row(
        children: [
          if (!collapsed && leading != null) ...[
            leading!,
            const SizedBox(width: DsHistorySessionHeader.afterLeadingGap),
          ],
          Expanded(
            child: searchable
                ? TextField(
                    controller: searchController,
                    onChanged: onSearchChanged,
                    textInputAction: TextInputAction.search,
                    style: TextStyle(
                      color: colors.text,
                      fontSize: DsHistorySessionHeader.searchFontSize,
                    ),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: searchHint,
                      hintStyle: TextStyle(color: colors.textMuted),
                      prefixIcon: Icon(
                        Icons.search,
                        size: DsHistorySessionHeader.searchIconSize,
                        color: colors.textMuted,
                      ),
                      suffixIcon: searchQuery.isEmpty
                          ? null
                          : IconButton(
                              tooltip: strings.clearSearch,
                              onPressed: onClearSearch,
                              icon: const Icon(
                                Icons.close,
                                size:
                                    DsHistorySessionHeader.searchClearIconSize,
                              ),
                            ),
                      filled: true,
                      fillColor: (colors.isDark
                          ? LicoPaneGlass.contentInnerCardFill
                          : colors.surfaceLow),
                      contentPadding: DsHistorySessionHeader.searchInputPadding,
                      border: _border(colors.line),
                      enabledBorder: _border(colors.line),
                      focusedBorder: _border(colors.primary),
                    ),
                  )
                : showHeaderText
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: colors.text,
                          fontWeight: DsHistorySessionHeader.titleFontWeight,
                        ),
                      ),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: colors.textMuted,
                          fontSize:
                              DsHistorySessionHeader.headerSubtitleFontSize,
                        ),
                      ),
                    ],
                  )
                : const SizedBox.shrink(),
          ),
          if (searchable) ...[
            const SizedBox(width: DsHistorySessionHeader.subtitleGap),
            ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: DsHistorySessionHeader.searchSubtitleMaxWidth,
              ),
              child: Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.right,
                style: TextStyle(
                  color: colors.textMuted,
                  fontSize: DsHistorySessionHeader.trailingSubtitleFontSize,
                ),
              ),
            ),
          ],
          if (!collapsed && trailing != null) ...[
            const SizedBox(width: DsHistorySessionHeader.trailingGap),
            trailing!,
          ],
          if (collapsible) ...[
            const SizedBox(width: DsHistorySessionHeader.collapseGap),
            IconButton(
              tooltip: collapsed ? expandTooltip : collapseTooltip,
              onPressed: onToggleCollapsed,
              color: colors.selectionInk,
              hoverColor: colors.hoverOverlay,
              style: IconButton.styleFrom(
                fixedSize: const Size(
                  DsHistorySessionHeader.collapseButtonWidth,
                  DsHistorySessionHeader.collapseButtonHeight,
                ),
                minimumSize: const Size(
                  DsHistorySessionHeader.collapseButtonMinWidth,
                  DsHistorySessionHeader.collapseButtonMinHeight,
                ),
                padding: EdgeInsets.zero,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(LicoRadius.chip),
                ),
              ),
              icon: Icon(
                collapsed
                    ? Icons.keyboard_double_arrow_right_rounded
                    : Icons.keyboard_double_arrow_left_rounded,
                size: DsHistorySessionHeader.collapseIconSize,
              ),
            ),
          ],
        ],
      ),
    );
  }

  OutlineInputBorder _border(Color color) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(LicoRadius.chip),
    borderSide: BorderSide(color: color),
  );
}
