import 'package:flutter/widgets.dart';

import 'package:licoup/src/frontend/appearance/design_values.g.dart';

import 'lico_selection_highlight.dart';
import 'theme_colors.dart';

/// The list typeface scale a layout × theme set renders. Every set without
/// a declaration keeps [baseline] — today's exact literals, moved into the
/// ramp. [graded] grades by information value for the dark Dashboard sets.
enum LicoListTypography { baseline, graded }

/// Declares which [LicoListTypography] scale rows under this scope render.
final class LicoListTypographyScope extends InheritedWidget {
  const LicoListTypographyScope({
    super.key,
    required this.typography,
    required super.child,
  });

  final LicoListTypography typography;

  static LicoListTypography of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<LicoListTypographyScope>()
          ?.typography ??
      LicoListTypography.baseline;

  @override
  bool updateShouldNotify(LicoListTypographyScope oldWidget) =>
      oldWidget.typography != typography;
}

/// The resolved list-row type roles for the ambient [LicoListTypography].
///
/// Every role is a finished `TextStyle` — size and weight come from a role,
/// never from an inline literal (`lico_typography.dart`'s rule). Colour is
/// part of the role for graded roles; semantic colours (status, unread
/// badge) stay owned by their own channels.
final class LicoListTypeRamp {
  const LicoListTypeRamp._({
    required this.title,
    required this.titleUnread,
    required this.preview,
    required this.previewUnread,
    required this.descriptor,
    required this.placeholder,
    required this.meta,
    required this.metaUnread,
    required this.tag,
    required this.quietTags,
    required this.memberCountAsText,
    required this.status,
    required this.indexLabel,
    required this.indexLabelSelected,
    required this.indexIconColor,
    required this.denseIndexLabel,
    required this.denseIndexLabelSelected,
    required this.childTitle,
    required this.childTitleSelected,
    required this.childMeta,
    required this.childMetaSelected,
    required this.navLabel,
    required this.navLabelSelected,
    required this.chipLabel,
    required this.chipLabelSelected,
  });

  /// Row title.
  final TextStyle title;

  /// Row title on an unread row.
  final TextStyle titleUnread;

  /// Real conversation preview line.
  final TextStyle preview;

  /// Preview on an unread row.
  final TextStyle previewUnread;

  /// Static subtitle: "群聊", a profile row's backing-agent product name.
  final TextStyle descriptor;

  /// The no-conversation placeholder ("还没有对话").
  final TextStyle placeholder;

  /// Timestamps, counts, tabular metadata.
  final TextStyle meta;

  /// Metadata on an unread row.
  final TextStyle metaUnread;

  /// Text style for row tags ("AI" and similar).
  final TextStyle tag;

  /// Whether tags render as quiet hairline text instead of filled chips.
  final bool quietTags;

  /// Whether the member count renders as plain meta text instead of a chip.
  final bool memberCountAsText;

  /// Status labels (working/approval/finished) — size and weight only;
  /// colour stays semantic.
  final TextStyle status;

  /// Sidebar index-row label, unselected.
  final TextStyle indexLabel;

  /// Sidebar index-row label, selected.
  final TextStyle indexLabelSelected;

  /// Unselected index-row icon colour (selected keeps `selectionInk`).
  final Color indexIconColor;

  /// Dense index-item label (settings panel), unselected.
  final TextStyle denseIndexLabel;

  /// Dense index-item label (settings panel), selected.
  final TextStyle denseIndexLabelSelected;

  /// Archived/continuity child-row title (group sidebar), unselected.
  final TextStyle childTitle;

  /// Archived/continuity child-row title, selected.
  final TextStyle childTitleSelected;

  /// Child-row meta (member count), unselected.
  final TextStyle childMeta;

  /// Child-row meta, selected.
  final TextStyle childMetaSelected;

  /// Bottom-nav label, unselected.
  final TextStyle navLabel;

  /// Bottom-nav label, selected.
  final TextStyle navLabelSelected;

  /// Filter-chip label, unselected.
  final TextStyle chipLabel;

  /// Filter-chip label, selected.
  final TextStyle chipLabelSelected;

  /// Resolves the ramp for the ambient typography scope. A row passes
  /// [selected] so its metadata stays readable on the selected fill.
  static LicoListTypeRamp of(BuildContext context, {bool selected = false}) =>
      LicoListTypographyScope.of(context) == LicoListTypography.graded
      ? LicoListTypeRamp.graded(context.licoColors)
      : LicoListTypeRamp.baseline(context.licoColors, selected: selected);

  /// The ungraded ramp: light presets and the dark Desktop profile.
  factory LicoListTypeRamp.baseline(
    LicoThemeColors colors, {
    bool selected = false,
  }) => LicoListTypeRamp._baseline(
    colors,
    muted: LicoSelectionLight.supportingInk(colors, selected: selected),
    selectedLabel: colors.isDark ? colors.selectionInk : colors.text,
  );

  factory LicoListTypeRamp._baseline(
    LicoThemeColors colors, {
    required Color muted,
    required Color selectedLabel,
  }) => LicoListTypeRamp._(
    title: TextStyle(
      color: colors.text,
      fontSize: DsLicoListTypeRamp.baselineTitleFontSize,
      fontWeight: DsLicoListTypeRamp.baselineTitleFontWeight,
    ),
    titleUnread: TextStyle(
      color: colors.text,
      fontSize: DsLicoListTypeRamp.baselineTitleUnreadFontSize,
      fontWeight: DsLicoListTypeRamp.baselineTitleUnreadFontWeight,
    ),
    preview: TextStyle(
      color: muted,
      fontSize: DsLicoListTypeRamp.baselinePreviewFontSize,
    ),
    previewUnread: TextStyle(
      color: muted,
      fontSize: DsLicoListTypeRamp.baselinePreviewUnreadFontSize,
    ),
    descriptor: TextStyle(
      color: muted,
      fontSize: DsLicoListTypeRamp.baselineDescriptorFontSize,
    ),
    placeholder: TextStyle(
      color: muted,
      fontSize: DsLicoListTypeRamp.baselinePlaceholderFontSize,
    ),
    meta: TextStyle(
      color: muted,
      fontSize: DsLicoListTypeRamp.baselineMetaFontSize,
      fontWeight: DsLicoListTypeRamp.baselineMetaFontWeight,
    ),
    metaUnread: TextStyle(
      color: muted,
      fontSize: DsLicoListTypeRamp.baselineMetaUnreadFontSize,
      fontWeight: DsLicoListTypeRamp.baselineMetaUnreadFontWeight,
    ),
    tag: TextStyle(
      fontSize: DsLicoListTypeRamp.baselineTagFontSize,
      fontWeight: DsLicoListTypeRamp.baselineTagFontWeight,
    ),
    quietTags: false,
    memberCountAsText: false,
    status: TextStyle(
      color: colors.textMuted,
      fontSize: DsLicoListTypeRamp.baselineStatusFontSize,
    ),
    // CJK system fonts barely separate w500 from w600, so only regular weight
    // leaves the selected row as the one bold label.
    indexLabel: TextStyle(
      color: colors.text,
      fontSize: DsLicoListTypeRamp.baselineIndexLabelFontSize,
      fontWeight: colors.isDark
          ? DsLicoListTypeRamp.baselineIndexLabelDarkFontWeight
          : DsLicoListTypeRamp.baselineIndexLabelLightFontWeight,
    ),
    indexLabelSelected: TextStyle(
      color: selectedLabel,
      fontSize: DsLicoListTypeRamp.baselineIndexLabelSelectedFontSize,
      fontWeight: DsLicoListTypeRamp.baselineIndexLabelSelectedFontWeight,
    ),
    indexIconColor: colors.text,
    denseIndexLabel: TextStyle(
      color: colors.text,
      fontSize: DsLicoListTypeRamp.baselineDenseIndexLabelFontSize,
      fontWeight: colors.isDark
          ? DsLicoListTypeRamp.baselineDenseIndexLabelDarkFontWeight
          : DsLicoListTypeRamp.baselineDenseIndexLabelLightFontWeight,
    ),
    denseIndexLabelSelected: TextStyle(
      color: selectedLabel,
      fontSize: DsLicoListTypeRamp.baselineDenseIndexLabelSelectedFontSize,
      fontWeight: DsLicoListTypeRamp.baselineDenseIndexLabelSelectedFontWeight,
    ),
    childTitle: TextStyle(
      color: colors.text,
      fontSize: DsLicoListTypeRamp.baselineChildTitleFontSize,
      fontWeight: DsLicoListTypeRamp.baselineChildTitleFontWeight,
    ),
    childTitleSelected: TextStyle(
      color: colors.selectionInk,
      fontSize: DsLicoListTypeRamp.baselineChildTitleSelectedFontSize,
      fontWeight: DsLicoListTypeRamp.baselineChildTitleSelectedFontWeight,
    ),
    childMeta: TextStyle(
      color: colors.textMuted,
      fontSize: DsLicoListTypeRamp.baselineChildMetaFontSize,
    ),
    childMetaSelected: TextStyle(
      color: colors.isDark
          ? colors.selectionInk.withAlpha(
              DsLicoListTypeRamp.baselineChildMetaSelectedColorAlphaByte,
            )
          : colors.textSecondary,
      fontSize: DsLicoListTypeRamp.baselineChildMetaSelectedFontSize,
    ),
    navLabel: const TextStyle(
      fontSize: DsLicoListTypeRamp.baselineNavLabelFontSize,
      fontWeight: DsLicoListTypeRamp.baselineNavLabelFontWeight,
      height: DsLicoListTypeRamp.baselineNavLabelLineHeight,
    ),
    navLabelSelected: const TextStyle(
      fontSize: DsLicoListTypeRamp.baselineNavLabelSelectedFontSize,
      fontWeight: DsLicoListTypeRamp.baselineNavLabelSelectedFontWeight,
      height: DsLicoListTypeRamp.baselineNavLabelSelectedLineHeight,
    ),
    chipLabel: TextStyle(
      color: colors.textSecondary,
      fontSize: DsLicoListTypeRamp.baselineChipLabelFontSize,
      fontWeight: DsLicoListTypeRamp.baselineChipLabelFontWeight,
      height: DsLicoListTypeRamp.baselineChipLabelLineHeight,
    ),
    chipLabelSelected: TextStyle(
      color: colors.text,
      fontSize: DsLicoListTypeRamp.baselineChipLabelSelectedFontSize,
      fontWeight: DsLicoListTypeRamp.baselineChipLabelSelectedFontWeight,
      height: DsLicoListTypeRamp.baselineChipLabelSelectedLineHeight,
    ),
  );

  /// Direction A — grade by information value (dark Dashboard sets).
  factory LicoListTypeRamp.graded(LicoThemeColors colors) => LicoListTypeRamp._(
    title: TextStyle(
      color: colors.text,
      fontSize: DsLicoListTypeRamp.gradedTitleFontSize,
      fontWeight: DsLicoListTypeRamp.gradedTitleFontWeight,
      letterSpacing: DsLicoListTypeRamp.gradedTitleLetterSpacing,
    ),
    titleUnread: TextStyle(
      color: colors.text,
      fontSize: DsLicoListTypeRamp.gradedTitleUnreadFontSize,
      fontWeight: DsLicoListTypeRamp.gradedTitleUnreadFontWeight,
      letterSpacing: DsLicoListTypeRamp.gradedTitleUnreadLetterSpacing,
    ),
    preview: TextStyle(
      color: colors.textSecondary,
      fontSize: DsLicoListTypeRamp.gradedPreviewFontSize,
      fontWeight: DsLicoListTypeRamp.gradedPreviewFontWeight,
      height: DsLicoListTypeRamp.gradedPreviewLineHeight,
    ),
    previewUnread: TextStyle(
      color: colors.text,
      fontSize: DsLicoListTypeRamp.gradedPreviewUnreadFontSize,
      fontWeight: DsLicoListTypeRamp.gradedPreviewUnreadFontWeight,
      height: DsLicoListTypeRamp.gradedPreviewUnreadLineHeight,
    ),
    descriptor: TextStyle(
      color: colors.textMuted,
      fontSize: DsLicoListTypeRamp.gradedDescriptorFontSize,
      fontWeight: DsLicoListTypeRamp.gradedDescriptorFontWeight,
    ),
    placeholder: TextStyle(
      color: colors.textMuted.withValues(
        alpha: DsLicoListTypeRamp.gradedPlaceholderColorAlpha,
      ),
      fontSize: DsLicoListTypeRamp.gradedPlaceholderFontSize,
      fontWeight: DsLicoListTypeRamp.gradedPlaceholderFontWeight,
    ),
    meta: TextStyle(
      color: colors.textMuted,
      fontSize: DsLicoListTypeRamp.gradedMetaFontSize,
      fontWeight: DsLicoListTypeRamp.gradedMetaFontWeight,
      fontFeatures: const [FontFeature.tabularFigures()],
    ),
    metaUnread: TextStyle(
      color: colors.selectionInk,
      fontSize: DsLicoListTypeRamp.gradedMetaUnreadFontSize,
      fontWeight: DsLicoListTypeRamp.gradedMetaUnreadFontWeight,
      fontFeatures: const [FontFeature.tabularFigures()],
    ),
    tag: TextStyle(
      color: colors.textMuted,
      fontSize: DsLicoListTypeRamp.gradedTagFontSize,
      fontWeight: DsLicoListTypeRamp.gradedTagFontWeight,
      letterSpacing: DsLicoListTypeRamp.gradedTagLetterSpacing,
    ),
    quietTags: true,
    memberCountAsText: true,
    status: TextStyle(
      color: colors.textMuted,
      fontSize: DsLicoListTypeRamp.gradedStatusFontSize,
      fontWeight: DsLicoListTypeRamp.gradedStatusFontWeight,
    ),
    indexLabel: TextStyle(
      color: colors.textSecondary,
      fontSize: DsLicoListTypeRamp.gradedIndexLabelFontSize,
      fontWeight: DsLicoListTypeRamp.gradedIndexLabelFontWeight,
    ),
    indexLabelSelected: TextStyle(
      color: colors.selectionInk,
      fontSize: DsLicoListTypeRamp.gradedIndexLabelSelectedFontSize,
      fontWeight: DsLicoListTypeRamp.gradedIndexLabelSelectedFontWeight,
    ),
    indexIconColor: colors.textSecondary,
    denseIndexLabel: TextStyle(
      color: colors.textSecondary,
      fontSize: DsLicoListTypeRamp.gradedDenseIndexLabelFontSize,
      fontWeight: DsLicoListTypeRamp.gradedDenseIndexLabelFontWeight,
    ),
    denseIndexLabelSelected: TextStyle(
      color: colors.selectionInk,
      fontSize: DsLicoListTypeRamp.gradedDenseIndexLabelSelectedFontSize,
      fontWeight: DsLicoListTypeRamp.gradedDenseIndexLabelSelectedFontWeight,
    ),
    childTitle: TextStyle(
      color: colors.textSecondary,
      fontSize: DsLicoListTypeRamp.gradedChildTitleFontSize,
      fontWeight: DsLicoListTypeRamp.gradedChildTitleFontWeight,
    ),
    childTitleSelected: TextStyle(
      color: colors.selectionInk,
      fontSize: DsLicoListTypeRamp.gradedChildTitleSelectedFontSize,
      fontWeight: DsLicoListTypeRamp.gradedChildTitleSelectedFontWeight,
    ),
    childMeta: TextStyle(
      color: colors.textMuted,
      fontSize: DsLicoListTypeRamp.gradedChildMetaFontSize,
    ),
    childMetaSelected: TextStyle(
      color: colors.selectionInk.withAlpha(
        DsLicoListTypeRamp.gradedChildMetaSelectedColorAlphaByte,
      ),
      fontSize: DsLicoListTypeRamp.gradedChildMetaSelectedFontSize,
    ),
    navLabel: TextStyle(
      fontSize: DsLicoListTypeRamp.gradedNavLabelFontSize,
      fontWeight: DsLicoListTypeRamp.gradedNavLabelFontWeight,
      letterSpacing: DsLicoListTypeRamp.gradedNavLabelLetterSpacing,
      height: DsLicoListTypeRamp.gradedNavLabelLineHeight,
    ),
    navLabelSelected: TextStyle(
      fontSize: DsLicoListTypeRamp.gradedNavLabelSelectedFontSize,
      fontWeight: DsLicoListTypeRamp.gradedNavLabelSelectedFontWeight,
      letterSpacing: DsLicoListTypeRamp.gradedNavLabelSelectedLetterSpacing,
      height: DsLicoListTypeRamp.gradedNavLabelSelectedLineHeight,
    ),
    chipLabel: TextStyle(
      color: colors.textSecondary,
      fontSize: DsLicoListTypeRamp.gradedChipLabelFontSize,
      fontWeight: DsLicoListTypeRamp.gradedChipLabelFontWeight,
      height: DsLicoListTypeRamp.gradedChipLabelLineHeight,
    ),
    chipLabelSelected: TextStyle(
      color: colors.text,
      fontSize: DsLicoListTypeRamp.gradedChipLabelSelectedFontSize,
      fontWeight: DsLicoListTypeRamp.gradedChipLabelSelectedFontWeight,
      height: DsLicoListTypeRamp.gradedChipLabelSelectedLineHeight,
    ),
  );
}
