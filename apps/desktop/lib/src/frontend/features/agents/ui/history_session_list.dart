import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/frontend/shared/ui/lico_loading_indicator.dart';
import 'package:material_ui/material_ui.dart';

import 'package:licoup/src/frontend/features/agents/ui/history_session_models.dart';
import 'package:licoup/src/frontend/l10n/lico_strings.dart';
import 'package:licoup/src/frontend/shared/ui/lico_activity_animations.dart';
import 'package:licoup/src/frontend/shared/ui/lico_radius.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';

final class HistorySessionList extends StatelessWidget {
  const HistorySessionList({
    super.key,
    required this.items,
    required this.groupedEntries,
    required this.groupByProject,
    required this.showLoadMore,
    required this.loadingMore,
    required this.loadMoreLabel,
    required this.loadingMoreLabel,
    required this.controller,
    required this.onSelect,
    required this.onDelete,
  });

  final List<HistorySessionPanelItem> items;
  final List<HistorySessionListEntry> groupedEntries;
  final bool groupByProject;
  final bool showLoadMore;
  final bool loadingMore;
  final String loadMoreLabel;
  final String loadingMoreLabel;
  final ScrollController controller;
  final ValueChanged<String> onSelect;
  final ValueChanged<String>? onDelete;

  @override
  Widget build(BuildContext context) {
    return groupByProject ? _buildGrouped() : _buildFlat(context);
  }

  Widget _buildGrouped() {
    final indexByStorageKey = <String, int>{
      for (var index = 0; index < groupedEntries.length; index += 1)
        groupedEntries[index].storageKey: index,
      if (showLoadMore) historySessionLoadMoreStorageKey: groupedEntries.length,
    };
    return ListView.builder(
      controller: controller,
      padding: DsHistorySessionList.groupedListPadding,
      shrinkWrap: true,
      scrollCacheExtent: ScrollCacheExtent.pixels(
        historySessionGroupedRowHeight * 6 +
            historySessionGroupHeaderHeight * 2,
      ),
      findChildIndexCallback: (key) => _indexForKey(key, indexByStorageKey),
      itemBuilder: (context, index) {
        if (index >= groupedEntries.length) {
          return KeyedSubtree(
            key: const ValueKey<String>(historySessionLoadMoreStorageKey),
            child: HistorySessionLoadMoreRow(
              label: loadingMore ? loadingMoreLabel : loadMoreLabel,
              loading: loadingMore,
            ),
          );
        }
        final entry = groupedEntries[index];
        return KeyedSubtree(
          key: ValueKey<String>(entry.storageKey),
          child: entry.isHeader
              ? HistorySessionProjectHeader(label: entry.groupLabel)
              : HistorySessionGroupedRow(
                  item: entry.item!,
                  onSelect: onSelect,
                  onDelete: onDelete,
                ),
        );
      },
      itemCount: groupedEntries.length + (showLoadMore ? 1 : 0),
    );
  }

  Widget _buildFlat(BuildContext context) {
    final colors = context.licoColors;
    final indexByStorageKey = <String, int>{
      for (var index = 0; index < items.length; index += 1)
        historySessionItemStorageKey(items[index].id): index,
      if (showLoadMore) historySessionLoadMoreStorageKey: items.length,
    };
    final itemCount = items.length + (showLoadMore ? 1 : 0);
    return ListView.builder(
      controller: controller,
      padding: EdgeInsets.zero,
      shrinkWrap: true,
      scrollCacheExtent: ScrollCacheExtent.pixels(historySessionRowHeight * 4),
      findChildIndexCallback: (key) => _indexForKey(key, indexByStorageKey),
      itemBuilder: (context, index) {
        if (index >= items.length) {
          return KeyedSubtree(
            key: const ValueKey<String>(historySessionLoadMoreStorageKey),
            child: HistorySessionLoadMoreRow(
              label: loadingMore ? loadingMoreLabel : loadMoreLabel,
              loading: loadingMore,
            ),
          );
        }
        final item = items[index];
        return KeyedSubtree(
          key: ValueKey<String>(historySessionItemStorageKey(item.id)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              HistorySessionRow(
                item: item,
                onSelect: onSelect,
                onDelete: onDelete,
              ),
              if (index + 1 < itemCount)
                Divider(
                  height: DsHistorySessionList.flatDividerHeight,
                  color: colors.line.withAlpha(
                    DsHistorySessionList.flatDividerAlphaByte,
                  ),
                ),
            ],
          ),
        );
      },
      itemCount: itemCount,
    );
  }

  int? _indexForKey(Key key, Map<String, int> indexes) {
    if (key case ValueKey<String>(:final value)) return indexes[value];
    return null;
  }
}

final class HistorySessionLoadMoreRow extends StatelessWidget {
  const HistorySessionLoadMoreRow({
    super.key,
    required this.label,
    required this.loading,
  });

  final String label;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    return SizedBox(
      height: DsHistorySessionLoadMoreRow.rowHeight,
      child: Center(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (loading) ...[
              SizedBox(
                width: DsHistorySessionLoadMoreRow.spinnerWidth,
                height: DsHistorySessionLoadMoreRow.spinnerHeight,
                child: LicoLoadingIndicator(
                  strokeWidth: DsHistorySessionLoadMoreRow.spinnerStrokeWidth,
                  color: colors.selectionInk,
                ),
              ),
              const SizedBox(width: DsHistorySessionLoadMoreRow.labelGap),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: colors.textMuted,
                  fontSize: DsHistorySessionLoadMoreRow.fontSize,
                  fontWeight: DsHistorySessionLoadMoreRow.fontWeight,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

final class HistorySessionProjectHeader extends StatelessWidget {
  const HistorySessionProjectHeader({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    return SizedBox(
      height: historySessionGroupHeaderHeight,
      child: Padding(
        padding: DsHistorySessionProjectHeader.padding,
        child: Row(
          children: [
            Icon(
              Icons.folder_outlined,
              size: DsHistorySessionProjectHeader.folderIconSize,
              color: colors.textMuted,
            ),
            const SizedBox(width: DsHistorySessionProjectHeader.labelGap),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: colors.text,
                  fontSize: DsHistorySessionProjectHeader.fontSize,
                  fontWeight: DsHistorySessionProjectHeader.fontWeight,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

final class HistorySessionGroupedRow extends StatelessWidget {
  const HistorySessionGroupedRow({
    super.key,
    required this.item,
    required this.onSelect,
    required this.onDelete,
  });

  final HistorySessionPanelItem item;
  final ValueChanged<String> onSelect;
  final ValueChanged<String>? onDelete;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    final strings = LicoStrings.of(context);
    final background = item.active ? colors.brandSurface : Colors.transparent;
    return Padding(
      padding: DsHistorySessionGroupedRow.outerPadding,
      child: Material(
        key: Key('history-session-row-${item.id}'),
        color: background,
        borderRadius: BorderRadius.circular(LicoRadius.chip),
        child: InkWell(
          onTap: item.disabled ? null : () => onSelect(item.id),
          borderRadius: BorderRadius.circular(LicoRadius.chip),
          child: SizedBox(
            height: historySessionGroupedRowHeight,
            child: Padding(
              padding: DsHistorySessionGroupedRow.contentPadding,
              child: Row(
                children: [
                  Expanded(child: _HistorySessionTitle(item: item)),
                  if (item.running) ...[
                    const SizedBox(
                      width: DsHistorySessionGroupedRow.refreshGap,
                    ),
                    LicoSpinningRefreshIcon(
                      size: DsHistorySessionGroupedRow.refreshSize,
                      color: colors.textMuted,
                    ),
                  ] else if (item.meta.isNotEmpty) ...[
                    const SizedBox(width: DsHistorySessionGroupedRow.metaGap),
                    Text(
                      item.meta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colors.textMuted.withAlpha(
                          DsHistorySessionGroupedRow.metadataAlphaByte,
                        ),
                        fontSize: DsHistorySessionGroupedRow.metadataFontSize,
                        fontWeight:
                            DsHistorySessionGroupedRow.metadataFontWeight,
                      ),
                    ),
                  ],
                  if (onDelete != null)
                    IconButton(
                      tooltip: item.deleteLabel ?? strings.deleteNativeHistory,
                      onPressed: item.disabled || !item.canDelete
                          ? null
                          : () => onDelete?.call(item.id),
                      color: colors.textMuted,
                      hoverColor: Color.lerp(
                        colors.surface,
                        colors.error,
                        0.12,
                      ),
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints(
                        minWidth: DsHistorySessionGroupedRow.deleteMinWidth,
                        minHeight: DsHistorySessionGroupedRow.deleteMinHeight,
                      ),
                      padding: EdgeInsets.zero,
                      icon: const Icon(
                        Icons.delete_outline,
                        size: DsHistorySessionGroupedRow.deleteIconSize,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

final class HistorySessionRow extends StatelessWidget {
  const HistorySessionRow({
    super.key,
    required this.item,
    required this.onSelect,
    required this.onDelete,
  });

  final HistorySessionPanelItem item;
  final ValueChanged<String> onSelect;
  final ValueChanged<String>? onDelete;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    final strings = LicoStrings.of(context);
    final background = item.active ? colors.brandSurface : colors.surface;
    return Material(
      key: Key('history-session-row-${item.id}'),
      color: background,
      child: InkWell(
        onTap: item.disabled ? null : () => onSelect(item.id),
        child: SizedBox(
          height: historySessionRowHeight,
          child: Row(
            children: [
              SizedBox(
                width: DsHistorySessionRow.activeMarkerWidth,
                height: double.infinity,
                child: ColoredBox(
                  color: item.active ? colors.selectionInk : Colors.transparent,
                ),
              ),
              Expanded(
                child: Padding(
                  padding: DsHistorySessionRow.contentPadding,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _HistorySessionTitle(item: item, bold: true),
                      if (item.preview.isNotEmpty)
                        const SizedBox(height: DsHistorySessionRow.previewGap),
                      if (item.preview.isNotEmpty)
                        Text(
                          item.preview,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: colors.textMuted,
                            fontSize: DsHistorySessionRow.previewFontSize,
                          ),
                        ),
                      if (item.meta.isNotEmpty) const Spacer(),
                      if (item.meta.isNotEmpty)
                        Text(
                          item.meta,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: colors.textMuted.withAlpha(
                              DsHistorySessionRow.metadataAlphaByte,
                            ),
                            fontSize: DsHistorySessionRow.metadataFontSize,
                            fontWeight: DsHistorySessionRow.metadataFontWeight,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (item.running)
                Padding(
                  padding: DsHistorySessionRow.refreshPadding,
                  child: LicoSpinningRefreshIcon(
                    size: DsHistorySessionRow.refreshSize,
                    color: colors.textMuted,
                  ),
                ),
              if (onDelete != null)
                IconButton(
                  tooltip: item.deleteLabel ?? strings.deleteNativeHistory,
                  onPressed: item.disabled || !item.canDelete
                      ? null
                      : () => onDelete?.call(item.id),
                  color: colors.textMuted,
                  hoverColor: Color.lerp(colors.surface, colors.error, 0.12),
                  icon: const Icon(
                    Icons.delete_outline,
                    size: DsHistorySessionRow.deleteIconSize,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

final class _HistorySessionTitle extends StatelessWidget {
  const _HistorySessionTitle({required this.item, this.bold = false});

  final HistorySessionPanelItem item;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      color: context.licoColors.text,
      fontSize: bold ? null : DsHistorySessionTitle.regularFontSize,
      fontWeight: bold || item.active
          ? DsHistorySessionTitle.boldOrActiveFontWeight
          : DsHistorySessionTitle.regularFontWeight,
    );
    return item.running
        ? LicoShimmerText(text: item.title, enabled: true, style: style)
        : Text(
            item.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style,
          );
  }
}
