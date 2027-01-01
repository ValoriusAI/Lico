import 'package:material_ui/material_ui.dart';

import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/frontend/environment/workspace_home_directory_scope.dart';
import 'package:licoup/src/frontend/features/agents/ui/messaging/messaging_conversation_overlay_glass.dart';
import 'package:licoup/src/frontend/features/agents/ui/messaging/messaging_hover_popover.dart';
import 'package:licoup/src/contracts/target_candidate.dart';
import 'package:licoup/src/frontend/l10n/lico_strings.dart';
import 'package:licoup/src/frontend/shared/ui/apple_popup_select.dart';
import 'package:licoup/src/frontend/shared/ui/messaging_desktop_tokens.dart';
import 'package:licoup/src/frontend/shared/ui/apple_control_metrics.dart';
import 'package:licoup/src/frontend/shared/ui/apple_glass.dart';
import 'package:licoup/src/frontend/shared/ui/lico_motion.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';
import 'package:licoup/src/frontend/features/agents/ui/agent_conversation_composer.dart';

/// Stadium ends for messaging composer context capsules.
const BorderRadius kComposerCapsuleBorderRadius = BorderRadius.all(
  Radius.circular(DsAgentConversationComposerCapsules.capsuleRadius),
);

/// Glass capsule row pinned directly above the messaging composer: workspace
/// directory and/or runtime selection (model + effort), sharing one inset band.
class ComposerCapsuleRow extends StatelessWidget {
  const ComposerCapsuleRow({
    super.key,
    this.workingDirectory,
    this.workingDirectorySelectable = false,
    this.onChooseWorkingDirectory,
    this.modelOptions = const [],
    this.selectedModel = '',
    this.defaultModel = '',
    this.modelSelectionEnabled = true,
    this.onModelChanged,
    this.onModelPickerOpen,
    this.reasoningEffortOptions = const [],
    this.selectedReasoningEffort = '',
    this.defaultReasoningEffort = '',
    this.onReasoningEffortChanged,
    this.permissionModeOptions = const [],
    this.selectedPermissionMode = '',
    this.onPermissionModeChanged,
    this.fast = false,
    this.flywheel,
    this.assistantCapsule,
    this.licoProfileCapsule,
    this.fusionLeadModels = const [],
    this.fusionSidekickModels = const [],
  });

  final String? workingDirectory;
  final bool workingDirectorySelectable;
  final VoidCallback? onChooseWorkingDirectory;
  final List<String> modelOptions;
  final String selectedModel;
  final String defaultModel;
  final bool modelSelectionEnabled;
  final ValueChanged<String>? onModelChanged;
  final VoidCallback? onModelPickerOpen;
  final List<String> reasoningEffortOptions;
  final String selectedReasoningEffort;
  final String defaultReasoningEffort;
  final ValueChanged<String>? onReasoningEffortChanged;
  final List<String> permissionModeOptions;
  final String selectedPermissionMode;
  final ValueChanged<String>? onPermissionModeChanged;
  final bool fast;
  final List<String> fusionLeadModels;
  final List<String> fusionSidekickModels;
  final Widget? flywheel;
  final Widget? assistantCapsule;
  final Widget? licoProfileCapsule;

  bool get _showWorkspace {
    final path = workingDirectory?.trim() ?? '';
    return path.isNotEmpty;
  }

  bool get _showRuntimeSelector =>
      flywheel == null &&
      (onModelPickerOpen != null ||
          modelOptions.isNotEmpty ||
          reasoningEffortOptions.isNotEmpty);

  bool get _showPermissionCapsule =>
      flywheel == null && permissionModeOptions.isNotEmpty;

  bool get _showRow =>
      _showWorkspace ||
      _showRuntimeSelector ||
      _showPermissionCapsule ||
      flywheel != null ||
      assistantCapsule != null ||
      licoProfileCapsule != null;

  @override
  Widget build(BuildContext context) {
    if (!_showRow) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: DsComposerCapsuleRow.padding,
      child: Align(
        alignment: Alignment.centerLeft,
        child: Wrap(
          spacing: DsComposerCapsuleRow.spacing,
          runSpacing: DsComposerCapsuleRow.runSpacing,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (_showWorkspace)
              ComposerWorkspaceCapsule(
                workingDirectory: workingDirectory!.trim(),
                selectable: workingDirectorySelectable,
                onChoose: onChooseWorkingDirectory,
              ),
            ?assistantCapsule,
            ?flywheel,
            ?licoProfileCapsule,
            if (_showRuntimeSelector)
              ComposerRuntimeCapsule(
                modelOptions: modelOptions,
                selectedModel: selectedModel,
                defaultModel: defaultModel,
                enabled: modelSelectionEnabled,
                onModelChanged: onModelChanged,
                onModelPickerOpen: onModelPickerOpen,
                reasoningEffortOptions: reasoningEffortOptions,
                selectedReasoningEffort: selectedReasoningEffort,
                defaultReasoningEffort: defaultReasoningEffort,
                onReasoningEffortChanged: onReasoningEffortChanged,
                fast: fast,
                fusionLeadModels: fusionLeadModels,
                fusionSidekickModels: fusionSidekickModels,
              ),
            if (_showPermissionCapsule)
              ComposerPermissionCapsule(
                permissionModes: permissionModeOptions,
                selectedMode: selectedPermissionMode,
                enabled: modelSelectionEnabled,
                onChanged: onPermissionModeChanged,
              ),
          ],
        ),
      ),
    );
  }
}

/// Workspace directory capsule — shortened path; lock only when the path
/// cannot be rebound (mobile / VM). Local desktop defaults stay clickable.
class ComposerWorkspaceCapsule extends StatelessWidget {
  const ComposerWorkspaceCapsule({
    super.key,
    required this.workingDirectory,
    required this.selectable,
    required this.onChoose,
  });

  final String workingDirectory;
  final bool selectable;
  final VoidCallback? onChoose;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    final strings = LicoStrings.of(context);
    final fullPath = workingDirectory.trim();
    final display = shortenComposerWorkspacePath(
      fullPath,
      homeDirectory: WorkspaceHomeDirectoryScope.maybeOf(context),
    );
    final canChoose = selectable && onChoose != null;
    final splitAt = display.lastIndexOf('/');
    final head = splitAt <= 0 ? '' : display.substring(0, splitAt + 1);
    final base = splitAt <= 0 ? display : display.substring(splitAt + 1);
    return Tooltip(
      message: fullPath,
      waitDuration: LicoMotion.tooltipWait,
      child: Semantics(
        button: true,
        enabled: canChoose,
        label: '${strings.workingDirectory}: $display',
        child: AppleGlassSurface(
          borderRadius: kComposerCapsuleBorderRadius,
          fillAlpha: colors.isDark ? 13 : 10,
          child: InkWell(
            key: const Key('conversation-workspace-button'),
            onTap: canChoose ? onChoose : null,
            borderRadius: kComposerCapsuleBorderRadius,
            mouseCursor: canChoose
                ? SystemMouseCursors.click
                : SystemMouseCursors.basic,
            child: Padding(
              padding: DsComposerWorkspaceCapsule.padding,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    canChoose
                        ? Icons.folder_open_outlined
                        : Icons.folder_outlined,
                    size: DsComposerWorkspaceCapsule.folderIconSize,
                    color: canChoose
                        ? colors.selectionInk
                        : colors.textMuted.withAlpha(
                            DsComposerWorkspaceCapsule.disabledFolderAlphaByte,
                          ),
                  ),
                  const SizedBox(width: DsComposerWorkspaceCapsule.pathGap),
                  Flexible(
                    child: Text.rich(
                      TextSpan(
                        children: [
                          if (head.isNotEmpty)
                            TextSpan(
                              text: head,
                              style: TextStyle(
                                color: colors.textMuted.withAlpha(
                                  DsComposerWorkspaceCapsule.pathHeadAlphaByte,
                                ),
                              ),
                            ),
                          TextSpan(
                            text: base,
                            style: TextStyle(
                              color: canChoose
                                  ? colors.text.withAlpha(
                                      DsComposerWorkspaceCapsule
                                          .enabledPathAlphaByte,
                                    )
                                  : colors.textMuted.withAlpha(
                                      DsComposerWorkspaceCapsule
                                          .disabledPathAlphaByte,
                                    ),
                              fontWeight:
                                  DsComposerWorkspaceCapsule.segmentFontWeight,
                            ),
                          ),
                        ],
                      ),
                      style: const TextStyle(
                        fontSize: DsComposerWorkspaceCapsule.pathFontSize,
                        fontWeight: DsComposerWorkspaceCapsule.pathFontWeight,
                        letterSpacing:
                            DsComposerWorkspaceCapsule.pathLetterSpacing,
                        height: DsComposerWorkspaceCapsule.pathLineHeight,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (!canChoose) ...[
                    const SizedBox(width: DsComposerWorkspaceCapsule.lockGap),
                    Icon(
                      Icons.lock_outline_rounded,
                      size: DsComposerWorkspaceCapsule.lockIconSize,
                      color: colors.textMuted.withAlpha(
                        DsComposerWorkspaceCapsule.lockAlphaByte,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Runtime selector capsule — compact model + effort summary with a cascading
/// hover menu for model and reasoning effort. Hidden when no catalogs exist.
class ComposerRuntimeCapsule extends StatelessWidget {
  const ComposerRuntimeCapsule({
    super.key,
    required this.modelOptions,
    required this.selectedModel,
    required this.defaultModel,
    required this.enabled,
    required this.onModelChanged,
    this.onModelPickerOpen,
    required this.reasoningEffortOptions,
    required this.selectedReasoningEffort,
    required this.onReasoningEffortChanged,
    this.defaultReasoningEffort = '',
    this.fast = false,
    this.fusionLeadModels = const [],
    this.fusionSidekickModels = const [],
  });

  final List<String> modelOptions;
  final String selectedModel;
  final String defaultModel;
  final bool enabled;
  final ValueChanged<String>? onModelChanged;
  final VoidCallback? onModelPickerOpen;
  final List<String> reasoningEffortOptions;
  final String selectedReasoningEffort;
  final String defaultReasoningEffort;
  final ValueChanged<String>? onReasoningEffortChanged;
  final bool fast;
  final List<String> fusionLeadModels;
  final List<String> fusionSidekickModels;

  bool get _menuEnabled =>
      enabled &&
      (onModelPickerOpen != null ||
          (modelOptions.isNotEmpty && onModelChanged != null) ||
          (reasoningEffortOptions.isNotEmpty &&
              onReasoningEffortChanged != null));

  @override
  Widget build(BuildContext context) {
    final strings = LicoStrings.of(context);
    final effectiveDefault = _effectiveDefaultModel(modelOptions, defaultModel);
    final resolvedModel = _activeModelName(
      modelOptions: modelOptions,
      selectedModel: selectedModel,
    );
    // Effort is model-scoped: without a concrete model, omit intensity/Fast.
    final hasResolvedModel =
        resolvedModel.isNotEmpty || effectiveDefault.isNotEmpty;
    final effectiveEffortDefault = hasResolvedModel
        ? _effectiveDefaultEffort(
            reasoningEffortOptions,
            defaultReasoningEffort,
          )
        : '';
    final activeEffort =
        hasResolvedModel &&
            reasoningEffortOptions.contains(selectedReasoningEffort.trim())
        ? selectedReasoningEffort.trim()
        : '';
    final effortForLabel = activeEffort.isNotEmpty
        ? activeEffort
        : effectiveEffortDefault;
    final capsuleLabel = composeRuntimeCapsuleLabel(
      model: _runtimeModelDisplayLabel(
        modelOptions: modelOptions,
        selectedModel: selectedModel,
        defaultModel: effectiveDefault,
        unavailableLabel: strings.selectModel,
      ),
      effort: effortForLabel.isEmpty
          ? ''
          : _runtimeEffortOptionLabel(strings, effortForLabel),
      fast: hasResolvedModel && fast,
      fastLabel: strings.fastModeLabel,
    );
    final tooltip = capsuleLabel.isEmpty
        ? strings.model
        : '${strings.model}: $capsuleLabel';

    if (!_menuEnabled) {
      return _RuntimeCapsuleTrigger(
        label: capsuleLabel.isEmpty ? strings.model : capsuleLabel,
        menuEnabled: false,
        tooltip: tooltip,
      );
    }

    final menuRadius = BorderRadius.circular(
      AppleControlMetrics.menuCornerRadius,
    );
    // Stick flush above the capsule; body supplies two detached glass cards
    // (primary stays fixed; submenu appears to the right with a gap).
    return MessagingHoverPopover(
      popoverKey: const Key('conversation-runtime-selector-panel'),
      targetAnchor: Alignment.topLeft,
      followerAnchor: Alignment.bottomLeft,
      offset: const Offset(0, -4),
      maxWidth: MessagingDesktopMetrics.composerRuntimeSelectorPopoverMaxWidth,
      maxHeight:
          MessagingDesktopMetrics.composerRuntimeSelectorPopoverMaxHeight,
      borderRadius: menuRadius,
      wrapInGlass: false,
      readabilityVeil: false,
      frostedPopover: true,
      cardBuilder: (context, close) {
        return _ComposerRuntimeSelectorPanel(
          borderRadius: menuRadius,
          onOpen: onModelPickerOpen,
          modelOptions: modelOptions,
          selectedModel: selectedModel,
          defaultModel: effectiveDefault,
          onModelChanged: onModelChanged == null
              ? null
              : (value) {
                  onModelChanged!(value);
                  close();
                },
          reasoningEffortOptions: reasoningEffortOptions,
          selectedReasoningEffort: selectedReasoningEffort,
          defaultReasoningEffort: effectiveEffortDefault,
          onReasoningEffortChanged: onReasoningEffortChanged,
          fusionLeadModels: fusionLeadModels,
          fusionSidekickModels: fusionSidekickModels,
        );
      },
      triggerBuilder:
          (context, {required open, required toggle, required close}) {
            return _RuntimeCapsuleTrigger(
              label: capsuleLabel.isEmpty ? strings.model : capsuleLabel,
              menuEnabled: true,
              tooltip: tooltip,
              open: open,
              onTap: toggle,
            );
          },
    );
  }
}

class _RuntimeCapsuleTrigger extends StatelessWidget {
  const _RuntimeCapsuleTrigger({
    required this.label,
    required this.menuEnabled,
    required this.tooltip,
    this.open = false,
    this.onTap,
  });

  final String label;
  final bool menuEnabled;
  final String tooltip;
  final bool open;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    return Tooltip(
      message: tooltip,
      waitDuration: LicoMotion.tooltipWait,
      child: Semantics(
        button: true,
        enabled: menuEnabled,
        label: tooltip,
        child: AppleGlassSurface(
          borderRadius: kComposerCapsuleBorderRadius,
          fillAlpha: colors.isDark ? 13 : 10,
          child: InkWell(
            key: const Key('conversation-model-button'),
            onTap: menuEnabled ? onTap : null,
            borderRadius: kComposerCapsuleBorderRadius,
            mouseCursor: menuEnabled
                ? SystemMouseCursors.click
                : SystemMouseCursors.basic,
            child: Padding(
              padding: DsRuntimeCapsuleTrigger.padding,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.auto_awesome_outlined,
                    size: DsRuntimeCapsuleTrigger.modelIconSize,
                    color: menuEnabled
                        ? colors.selectionInk
                        : colors.textMuted.withAlpha(
                            DsRuntimeCapsuleTrigger.disabledIconAlphaByte,
                          ),
                  ),
                  const SizedBox(width: DsRuntimeCapsuleTrigger.labelGap),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: menuEnabled
                            ? colors.text.withAlpha(
                                DsRuntimeCapsuleTrigger.activeLabelAlphaByte,
                              )
                            : colors.textMuted.withAlpha(
                                DsRuntimeCapsuleTrigger.disabledLabelAlphaByte,
                              ),
                        fontSize: DsRuntimeCapsuleTrigger.fontSize,
                        fontWeight: DsRuntimeCapsuleTrigger.fontWeight,
                        letterSpacing: DsRuntimeCapsuleTrigger.letterSpacing,
                        height: DsRuntimeCapsuleTrigger.lineHeight,
                      ),
                    ),
                  ),
                  if (menuEnabled) ...[
                    const SizedBox(
                      width: DsRuntimeCapsuleTrigger.disclosureGap,
                    ),
                    Icon(
                      open
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                      size: DsRuntimeCapsuleTrigger.disclosureIconSize,
                      color: colors.textMuted.withAlpha(
                        DsRuntimeCapsuleTrigger.disclosureAlphaByte,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerRuntimeSelectorPanel extends StatefulWidget {
  const _ComposerRuntimeSelectorPanel({
    required this.borderRadius,
    required this.onOpen,
    required this.modelOptions,
    required this.selectedModel,
    required this.defaultModel,
    required this.onModelChanged,
    required this.reasoningEffortOptions,
    required this.selectedReasoningEffort,
    required this.defaultReasoningEffort,
    required this.onReasoningEffortChanged,
    this.fusionLeadModels = const [],
    this.fusionSidekickModels = const [],
  });

  final BorderRadius borderRadius;
  final VoidCallback? onOpen;
  final List<String> modelOptions;
  final String selectedModel;
  final String defaultModel;
  final ValueChanged<String>? onModelChanged;
  final List<String> reasoningEffortOptions;
  final String selectedReasoningEffort;
  final String defaultReasoningEffort;
  final ValueChanged<String>? onReasoningEffortChanged;
  final List<String> fusionLeadModels;
  final List<String> fusionSidekickModels;

  @override
  State<_ComposerRuntimeSelectorPanel> createState() =>
      _ComposerRuntimeSelectorPanelState();
}

class _ComposerRuntimeSelectorPanelState
    extends State<_ComposerRuntimeSelectorPanel> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  bool _fusionMode = false;
  String? _fusionLead;
  String? _fusionSidekick;

  bool get _fusionAvailable =>
      widget.fusionLeadModels.isNotEmpty &&
      widget.fusionSidekickModels.isNotEmpty;

  @override
  void initState() {
    super.initState();
    // The overlay mounts for hover and tap. Publish only after this frame,
    // not from cardBuilder, which also runs when the catalog changes.
    if (widget.onOpen != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onOpen?.call();
      });
    }
    final active = widget.selectedModel.trim().isNotEmpty
        ? widget.selectedModel.trim()
        : widget.defaultModel.trim();
    final parsed = TargetCandidate.parseFusionModelId(active);
    if (parsed != null) {
      _fusionMode = true;
      _fusionLead = parsed.lead;
      _fusionSidekick = parsed.sidekick;
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _selectFusion() {
    final lead = _fusionLead;
    final sidekick = _fusionSidekick;
    if (lead == null || sidekick == null || widget.onModelChanged == null) {
      return;
    }
    widget.onModelChanged!(
      TargetCandidate.composeFusionModelId(lead, sidekick),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = LicoStrings.of(context);
    final colors = context.licoColors;
    final effectiveDefault = widget.defaultModel;
    final selectedMenuValue = _selectedMenuValue(
      modelOptions: widget.modelOptions,
      selectedModel: widget.selectedModel,
      defaultModel: effectiveDefault,
    );
    final normalizedQuery = _query.trim().toLowerCase();
    final visibleModels = [
      for (final option in widget.modelOptions)
        if (normalizedQuery.isEmpty ||
            option.toLowerCase().contains(normalizedQuery))
          option,
    ];
    final activeEffort =
        widget.reasoningEffortOptions.contains(
          widget.selectedReasoningEffort.trim(),
        )
        ? widget.selectedReasoningEffort.trim()
        : '';
    final effortForDisplay = activeEffort.isNotEmpty
        ? activeEffort
        : widget.defaultReasoningEffort;
    final effortIndex = effortForDisplay.isEmpty
        ? -1
        : widget.reasoningEffortOptions.indexOf(effortForDisplay);
    final hasResolvedModel =
        _activeModelName(
          modelOptions: widget.modelOptions,
          selectedModel: widget.selectedModel,
        ).isNotEmpty ||
        widget.defaultModel.trim().isNotEmpty;
    final showEffortFooter =
        widget.onReasoningEffortChanged != null &&
        hasResolvedModel &&
        widget.reasoningEffortOptions.length >= 2;

    return MessagingConversationOverlayGlass(
      key: const Key('conversation-runtime-primary-card'),
      borderRadius: widget.borderRadius,
      readabilityVeil: false,
      frostedPopover: true,
      child: SizedBox(
        width: MessagingDesktopMetrics.composerRuntimeSelectorSubmenuWidth,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_fusionAvailable) ...[
              Padding(
                padding: DsComposerRuntimeSelectorPanel.fusionTogglePadding,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: _FusionModeToggle(
                    key: const Key('conversation-runtime-fusion-toggle'),
                    active: _fusionMode,
                    label: strings.isChinese
                        ? 'Fusion 双模型'
                        : 'Fusion dual model',
                    onToggle: () => setState(() => _fusionMode = !_fusionMode),
                  ),
                ),
              ),
            ],
            if (_fusionAvailable && _fusionMode) ...[
              Padding(
                key: const Key('conversation-runtime-fusion-lead-picker'),
                padding: DsComposerRuntimeSelectorPanel.leadPadding,
                child: _FusionSlotRow(
                  label: strings.isChinese ? '主模型' : 'Lead',
                  value: _fusionLead,
                  options: widget.fusionLeadModels,
                  hint: strings.isChinese ? '选择主模型' : 'Select lead',
                  onChanged: (value) {
                    setState(() => _fusionLead = value);
                    _selectFusion();
                  },
                ),
              ),
              Padding(
                key: const Key('conversation-runtime-fusion-sidekick-picker'),
                padding: DsComposerRuntimeSelectorPanel.sidekickPadding,
                child: _FusionSlotRow(
                  label: strings.isChinese ? '副模型' : 'Sidekick',
                  value: _fusionSidekick,
                  options: widget.fusionSidekickModels,
                  hint: strings.isChinese ? '选择副模型' : 'Select sidekick',
                  onChanged: (value) {
                    setState(() => _fusionSidekick = value);
                    _selectFusion();
                  },
                ),
              ),
            ],
            if ((!_fusionAvailable || !_fusionMode) &&
                widget.modelOptions.isNotEmpty) ...[
              Padding(
                padding: DsComposerRuntimeSelectorPanel.searchPadding,
                child: SizedBox(
                  height: DsComposerRuntimeSelectorPanel.searchHeight,
                  child: TextField(
                    key: const Key('conversation-runtime-model-search'),
                    controller: _searchController,
                    onChanged: (value) => setState(() => _query = value),
                    style: TextStyle(
                      color: colors.text,
                      fontSize: DsComposerRuntimeSelectorPanel.searchFontSize,
                    ),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: strings.isChinese ? '搜索模型' : 'Search models',
                      hintStyle: TextStyle(
                        color: colors.textMuted,
                        fontSize:
                            DsComposerRuntimeSelectorPanel.searchHintFontSize,
                      ),
                      prefixIcon: Icon(
                        Icons.search_rounded,
                        size: DsComposerRuntimeSelectorPanel.searchIconSize,
                        color: colors.textMuted,
                      ),
                      prefixIconConstraints: const BoxConstraints(
                        minWidth:
                            DsComposerRuntimeSelectorPanel.searchIconMinWidth,
                        minHeight:
                            DsComposerRuntimeSelectorPanel.searchIconMinHeight,
                      ),
                      contentPadding:
                          DsComposerRuntimeSelectorPanel.searchInputPadding,
                      filled: true,
                      fillColor: colors.isDark
                          ? Colors.white.withValues(
                              alpha: DsComposerRuntimeSelectorPanel
                                  .darkSearchFillAlpha,
                            )
                          : colors.surfaceLow,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(
                          DsComposerRuntimeSelectorPanel.searchBorderRadius,
                        ),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
              ),
              Flexible(
                fit: FlexFit.loose,
                child: SizedBox(
                  height: visibleModels.isEmpty
                      ? DsComposerRuntimeSelectorPanel.emptyListHeight
                      : (visibleModels.length * 34.0 + 6).clamp(40.0, 300.0),
                  child: visibleModels.isEmpty
                      ? Padding(
                          key: const Key('conversation-runtime-model-list'),
                          padding: DsComposerRuntimeSelectorPanel.emptyPadding,
                          child: Text(
                            strings.isChinese ? '无匹配模型' : 'No matching models',
                            style: TextStyle(
                              color: colors.textMuted,
                              fontSize:
                                  DsComposerRuntimeSelectorPanel.emptyFontSize,
                            ),
                          ),
                        )
                      : ListView.builder(
                          key: const Key('conversation-runtime-model-list'),
                          padding: DsComposerRuntimeSelectorPanel.listPadding,
                          itemCount: visibleModels.length,
                          itemBuilder: (context, index) {
                            final option = visibleModels[index];
                            return _RuntimeSelectorOptionRow(
                              label: option == effectiveDefault
                                  ? strings.defaultValueDisplay(option)
                                  : option,
                              selected:
                                  (option == effectiveDefault ? '' : option) ==
                                  selectedMenuValue,
                              wrapLabel: true,
                              onTap: widget.onModelChanged == null
                                  ? null
                                  : () => widget.onModelChanged!(
                                      option == effectiveDefault ? '' : option,
                                    ),
                            );
                          },
                        ),
                ),
              ),
            ],
            if (showEffortFooter) ...[
              Container(
                height: DsComposerRuntimeSelectorPanel.footerDividerHeight,
                margin: DsComposerRuntimeSelectorPanel.footerDividerMargin,
                color: colors.line.withValues(
                  alpha: DsComposerRuntimeSelectorPanel.footerDividerAlpha,
                ),
              ),
              Padding(
                key: const Key('conversation-runtime-effort-footer'),
                padding: DsComposerRuntimeSelectorPanel.footerPadding,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _DiscreteEffortSlider(
                      key: const Key('conversation-runtime-effort-slider'),
                      optionCount: widget.reasoningEffortOptions.length,
                      selectedIndex: effortIndex,
                      onChanged: (index) => widget.onReasoningEffortChanged!(
                        widget.reasoningEffortOptions[index],
                      ),
                    ),
                    const SizedBox(
                      height: DsComposerRuntimeSelectorPanel.effortLegendGap,
                    ),
                    Row(
                      children: [
                        Text(
                          strings.isChinese ? '思考强度' : 'Effort',
                          style: TextStyle(
                            color: colors.textMuted,
                            fontSize: DsComposerRuntimeSelectorPanel
                                .effortLabelFontSize,
                            fontWeight: DsComposerRuntimeSelectorPanel
                                .effortLabelFontWeight,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          effortForDisplay.isEmpty
                              ? (strings.isChinese ? '自动' : 'Auto')
                              : _runtimeEffortOptionLabel(
                                  strings,
                                  effortForDisplay,
                                ),
                          key: const Key(
                            'conversation-runtime-effort-active-label',
                          ),
                          style: TextStyle(
                            color: colors.text,
                            fontSize: DsComposerRuntimeSelectorPanel
                                .activeEffortFontSize,
                            fontWeight: DsComposerRuntimeSelectorPanel
                                .activeEffortFontWeight,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Horizontal pill track with one snap dot per declared reasoning tier. The
/// stops are driven entirely by the selected model's declared options: drag
/// scrubbing and taps both snap to the exact tier index.
class _DiscreteEffortSlider extends StatelessWidget {
  const _DiscreteEffortSlider({
    super.key,
    required this.optionCount,
    required this.selectedIndex,
    required this.onChanged,
  });

  final int optionCount;
  final int selectedIndex;
  final ValueChanged<int> onChanged;

  void _emitForWidth(double dx, double width) {
    if (optionCount <= 1 || width <= 0) {
      return;
    }
    final step = width / (optionCount - 1);
    final index = (dx / step).round().clamp(0, optionCount - 1);
    if (index != selectedIndex) {
      onChanged(index);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (details) =>
              _emitForWidth(details.localPosition.dx, width),
          onHorizontalDragStart: (details) =>
              _emitForWidth(details.localPosition.dx, width),
          onHorizontalDragUpdate: (details) =>
              _emitForWidth(details.localPosition.dx, width),
          child: SizedBox(
            height: DsDiscreteEffortSlider.height,
            child: CustomPaint(
              painter: _DiscreteEffortTrackPainter(
                optionCount: optionCount,
                selectedIndex: selectedIndex,
                trackColor: colors.isDark
                    ? Colors.white.withValues(
                        alpha: DsDiscreteEffortSlider.darkTrackAlpha,
                      )
                    : colors.lineStrong.withValues(
                        alpha: DsDiscreteEffortSlider.lightTrackAlpha,
                      ),
                fillColor: colors.isDark
                    ? Colors.white.withValues(
                        alpha: DsDiscreteEffortSlider.darkFillAlpha,
                      )
                    : colors.primary,
                dotColor: colors.isDark
                    ? Colors.white.withValues(
                        alpha: DsDiscreteEffortSlider.darkDotAlpha,
                      )
                    : colors.lineStrong,
                activeDotColor: colors.isDark
                    ? Colors.white
                    : colors.selectionInk,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _DiscreteEffortTrackPainter extends CustomPainter {
  _DiscreteEffortTrackPainter({
    required this.optionCount,
    required this.selectedIndex,
    required this.trackColor,
    required this.fillColor,
    required this.dotColor,
    required this.activeDotColor,
  });

  final int optionCount;
  final int selectedIndex;
  final Color trackColor;
  final Color fillColor;
  final Color dotColor;
  final Color activeDotColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (optionCount < 2) {
      return;
    }
    final centerY = size.height / 2;
    final paint = Paint()..strokeCap = StrokeCap.round;
    final step = size.width / (optionCount - 1);
    paint
      ..color = trackColor
      ..strokeWidth = 3;
    canvas.drawLine(Offset(0, centerY), Offset(size.width, centerY), paint);
    if (selectedIndex > 0) {
      paint
        ..color = fillColor
        ..strokeWidth = 3;
      canvas.drawLine(
        Offset(0, centerY),
        Offset(step * selectedIndex, centerY),
        paint,
      );
    }
    for (var index = 0; index < optionCount; index++) {
      final x = step * index;
      final active = index == selectedIndex;
      canvas.drawCircle(
        Offset(x, centerY),
        active ? 4 : 2.5,
        Paint()..color = active ? activeDotColor : dotColor,
      );
    }
  }

  @override
  bool shouldRepaint(_DiscreteEffortTrackPainter oldPainter) =>
      oldPainter.optionCount != optionCount ||
      oldPainter.selectedIndex != selectedIndex ||
      oldPainter.trackColor != trackColor ||
      oldPainter.fillColor != fillColor ||
      oldPainter.dotColor != dotColor ||
      oldPainter.activeDotColor != activeDotColor;
}

class _RuntimeSelectorOptionRow extends StatelessWidget {
  const _RuntimeSelectorOptionRow({
    required this.label,
    required this.selected,
    required this.onTap,
    this.wrapLabel = false,
  });

  final String label;
  final bool selected;
  final bool wrapLabel;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    return Material(
      color: selected
          ? (colors.isDark
                ? Colors.white.withAlpha(
                    DsRuntimeSelectorOptionRow.darkSelectedAlphaByte,
                  )
                : colors.selectedSurface)
          : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: DsRuntimeSelectorOptionRow.padding,
          child: Row(
            crossAxisAlignment: wrapLabel
                ? CrossAxisAlignment.start
                : CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Text(
                  label,
                  maxLines: wrapLabel ? 4 : 1,
                  softWrap: wrapLabel,
                  overflow: wrapLabel
                      ? TextOverflow.visible
                      : TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.text,
                    fontSize: DsRuntimeSelectorOptionRow.fontSize,
                    fontWeight: selected
                        ? DsRuntimeSelectorOptionRow.selectedFontWeight
                        : DsRuntimeSelectorOptionRow.unselectedFontWeight,
                  ),
                ),
              ),
              if (selected) ...[
                const SizedBox(
                  width: DsRuntimeSelectorOptionRow.selectedCheckGap,
                ),
                Icon(
                  Icons.check_rounded,
                  size: DsRuntimeSelectorOptionRow.selectedCheckIconSize,
                  color: colors.selectionInk,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Whether a native permission mode grants full or bypassed access; those
/// rows carry the amber accent so the risk reads before the tap.
bool composerPermissionModeIsDangerous(String mode) {
  final normalized = mode.trim().toLowerCase();
  return normalized.contains('danger') ||
      normalized.contains('bypass') ||
      normalized == 'danger-full-access' ||
      normalized == 'high';
}

IconData composerPermissionModeIcon(String mode) {
  final normalized = mode.trim().toLowerCase();
  if (composerPermissionModeIsDangerous(normalized)) {
    return Icons.warning_amber_rounded;
  }
  if (normalized.contains('read')) {
    return Icons.lock_outline_rounded;
  }
  if (normalized.contains('plan')) {
    return Icons.assignment_outlined;
  }
  if (normalized.contains('edit') || normalized.contains('write')) {
    return Icons.edit_outlined;
  }
  return Icons.shield_outlined;
}

/// Permission-mode capsule — its own pill next to the runtime selector,
/// rendered only when the active agent declares executable native modes.
class ComposerPermissionCapsule extends StatelessWidget {
  const ComposerPermissionCapsule({
    super.key,
    required this.permissionModes,
    required this.selectedMode,
    required this.onChanged,
    this.enabled = true,
  });

  final List<String> permissionModes;
  final String selectedMode;
  final ValueChanged<String>? onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    if (permissionModes.isEmpty) {
      return const SizedBox.shrink();
    }
    final strings = LicoStrings.of(context);
    final colors = context.licoColors;
    final effective = permissionModes.contains(selectedMode.trim())
        ? selectedMode.trim()
        : permissionModes.first;
    final label = strings.permissionModeOptionLabel(effective, effective);
    final dangerous = composerPermissionModeIsDangerous(effective);
    final accent = dangerous ? colors.warning : colors.selectionInk;
    final menuRadius = BorderRadius.circular(
      AppleControlMetrics.menuCornerRadius,
    );
    final menuEnabled = enabled && onChanged != null;
    return MessagingHoverPopover(
      popoverKey: const Key('conversation-permission-selector-panel'),
      targetAnchor: Alignment.topLeft,
      followerAnchor: Alignment.bottomLeft,
      offset: const Offset(0, -4),
      maxWidth: DsComposerPermissionCapsule.menuMaxWidth,
      maxHeight: DsComposerPermissionCapsule.menuMaxHeight,
      borderRadius: menuRadius,
      wrapInGlass: false,
      readabilityVeil: false,
      frostedPopover: true,
      cardBuilder: (context, close) {
        return MessagingConversationOverlayGlass(
          borderRadius: menuRadius,
          readabilityVeil: false,
          frostedPopover: true,
          child: SizedBox(
            width: DsComposerPermissionCapsule.menuWidth,
            child: SingleChildScrollView(
              padding: DsComposerPermissionCapsule.menuContentPadding,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final mode in permissionModes)
                    _PermissionModeOptionRow(
                      key: Key('conversation-permission-option-$mode'),
                      mode: mode,
                      selected: mode == effective,
                      onTap: menuEnabled
                          ? () {
                              onChanged!(mode);
                              close();
                            }
                          : null,
                    ),
                ],
              ),
            ),
          ),
        );
      },
      triggerBuilder:
          (context, {required open, required toggle, required close}) {
            return Tooltip(
              message: '${strings.permissionMode}: $label',
              waitDuration: LicoMotion.tooltipWait,
              child: Semantics(
                button: true,
                enabled: menuEnabled,
                label: '${strings.permissionMode}: $label',
                child: AppleGlassSurface(
                  borderRadius: kComposerCapsuleBorderRadius,
                  fillAlpha: colors.isDark ? 13 : 10,
                  child: InkWell(
                    key: const Key('conversation-permission-button'),
                    onTap: menuEnabled ? toggle : null,
                    borderRadius: kComposerCapsuleBorderRadius,
                    mouseCursor: menuEnabled
                        ? SystemMouseCursors.click
                        : SystemMouseCursors.basic,
                    child: Padding(
                      padding: DsComposerPermissionCapsule.triggerPadding,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            composerPermissionModeIcon(effective),
                            size: DsComposerPermissionCapsule.modeIconSize,
                            color: menuEnabled
                                ? accent
                                : colors.textMuted.withAlpha(
                                    DsComposerPermissionCapsule
                                        .disabledIconAlphaByte,
                                  ),
                          ),
                          // Narrow composers collapse the pill to its icon;
                          // the tooltip keeps the full mode name readable.
                          if (!ComposerCompactScope.of(context)) ...[
                            const SizedBox(
                              width: DsComposerPermissionCapsule.labelGap,
                            ),
                            Flexible(
                              child: Text(
                                label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: menuEnabled
                                      ? (dangerous
                                            ? accent
                                            : colors.text.withAlpha(
                                                DsComposerPermissionCapsule
                                                    .normalLabelAlphaByte,
                                              ))
                                      : colors.textMuted.withAlpha(
                                          DsComposerPermissionCapsule
                                              .disabledLabelAlphaByte,
                                        ),
                                  fontSize: DsComposerPermissionCapsule
                                      .triggerLabelFontSize,
                                  fontWeight: DsComposerPermissionCapsule
                                      .triggerLabelFontWeight,
                                  letterSpacing: DsComposerPermissionCapsule
                                      .triggerLabelLetterSpacing,
                                  height: DsComposerPermissionCapsule
                                      .triggerLabelLineHeight,
                                ),
                              ),
                            ),
                          ],
                          if (menuEnabled &&
                              !ComposerCompactScope.of(context)) ...[
                            const SizedBox(
                              width: DsComposerPermissionCapsule.disclosureGap,
                            ),
                            Icon(
                              open
                                  ? Icons.expand_less_rounded
                                  : Icons.expand_more_rounded,
                              size: DsComposerPermissionCapsule
                                  .disclosureIconSize,
                              color: colors.textMuted.withAlpha(
                                DsComposerPermissionCapsule.disclosureAlphaByte,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
    );
  }
}

class _PermissionModeOptionRow extends StatelessWidget {
  const _PermissionModeOptionRow({
    super.key,
    required this.mode,
    required this.selected,
    required this.onTap,
  });

  final String mode;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final strings = LicoStrings.of(context);
    final colors = context.licoColors;
    final dangerous = composerPermissionModeIsDangerous(mode);
    final accent = dangerous ? colors.warning : colors.textMuted;
    return Material(
      color: selected
          ? (colors.isDark
                ? Colors.white.withAlpha(
                    DsPermissionModeOptionRow.darkSelectedAlphaByte,
                  )
                : colors.selectedSurface)
          : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: DsPermissionModeOptionRow.rowPadding,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: DsPermissionModeOptionRow.modeIconPadding,
                child: Icon(
                  composerPermissionModeIcon(mode),
                  size: DsPermissionModeOptionRow.modeIconSize,
                  color: accent,
                ),
              ),
              const SizedBox(width: DsPermissionModeOptionRow.labelGap),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      strings.permissionModeOptionLabel(mode, mode),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: dangerous ? accent : colors.text,
                        fontSize: DsPermissionModeOptionRow.titleFontSize,
                        fontWeight: DsPermissionModeOptionRow.titleFontWeight,
                      ),
                    ),
                    const SizedBox(
                      height: DsPermissionModeOptionRow.descriptionGap,
                    ),
                    Text(
                      strings.permissionModeOptionDescription(mode),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colors.textMuted,
                        fontSize: DsPermissionModeOptionRow.descriptionFontSize,
                        height: DsPermissionModeOptionRow.descriptionLineHeight,
                      ),
                    ),
                  ],
                ),
              ),
              if (selected) ...[
                const SizedBox(
                  width: DsPermissionModeOptionRow.selectedCheckGap,
                ),
                Padding(
                  padding: DsPermissionModeOptionRow.selectedCheckPadding,
                  child: Icon(
                    Icons.check_rounded,
                    size: DsPermissionModeOptionRow.selectedCheckIconSize,
                    color: colors.selectionInk,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Compact Agent / Plan mode capsule for Lico Agent conversations.
class ComposerLicoProfileCapsule extends StatelessWidget {
  const ComposerLicoProfileCapsule({
    super.key,
    required this.selectedProfile,
    required this.onChanged,
  });

  final String selectedProfile;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final strings = LicoStrings.of(context);
    final colors = context.licoColors;
    final isPlan = selectedProfile.trim().toLowerCase() == 'plan';
    return AppleGlassSurface(
      borderRadius: kComposerCapsuleBorderRadius,
      fillAlpha: colors.isDark ? 13 : 10,
      child: Padding(
        padding: DsComposerLicoProfileCapsule.padding,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _LicoProfileChip(
              key: const Key('conversation-lico-profile-agent'),
              label: strings.agentModeLabel,
              selected: !isPlan,
              onTap: () => onChanged('base'),
            ),
            _LicoProfileChip(
              key: const Key('conversation-lico-profile-plan'),
              label: strings.planModeLabel,
              selected: isPlan,
              onTap: () => onChanged('plan'),
            ),
          ],
        ),
      ),
    );
  }
}

class _LicoProfileChip extends StatelessWidget {
  const _LicoProfileChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    return InkWell(
      onTap: onTap,
      borderRadius: kComposerCapsuleBorderRadius,
      child: AnimatedContainer(
        duration: DsLicoProfileChip.transitionDuration,
        padding: DsLicoProfileChip.chipPadding,
        decoration: BoxDecoration(
          borderRadius: kComposerCapsuleBorderRadius,
          color: selected
              ? (colors.isDark
                    ? Colors.white.withAlpha(
                        DsLicoProfileChip.darkSelectedAlphaByte,
                      )
                    : colors.selectedSurface)
              : Colors.transparent,
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? colors.text : colors.textMuted,
            fontSize: DsLicoProfileChip.fontSize,
            fontWeight: selected
                ? DsLicoProfileChip.selectedFontWeight
                : DsLicoProfileChip.unselectedFontWeight,
            letterSpacing: DsLicoProfileChip.letterSpacing,
            height: DsLicoProfileChip.lineHeight,
          ),
        ),
      ),
    );
  }
}

/// Back-compat alias — prefer [ComposerRuntimeCapsule].
typedef ComposerModelCapsule = ComposerRuntimeCapsule;

String _effectiveDefaultModel(List<String> options, String defaultModel) {
  final normalized = defaultModel.trim();
  return options.contains(normalized) ? normalized : '';
}

String _effectiveDefaultEffort(List<String> options, String defaultEffort) {
  final normalized = defaultEffort.trim();
  return options.contains(normalized) ? normalized : '';
}

/// The explicitly selected model, or empty when the conversation runs on the
/// agent's own default selection (Auto).
String _activeModelName({
  required List<String> modelOptions,
  required String selectedModel,
}) {
  final trimmed = selectedModel.trim();
  return TargetCandidate.matchesDiscoveredModel(trimmed, modelOptions)
      ? trimmed
      : '';
}

/// Capsule and menu-row text for the runtime model. An empty selection shows
/// the agent's discovered catalog default (the model the turn actually runs
/// on), not a placeholder like "Native default".
String _runtimeModelDisplayLabel({
  required List<String> modelOptions,
  required String selectedModel,
  required String defaultModel,
  String unavailableLabel = '',
}) {
  final active = _activeModelName(
    modelOptions: modelOptions,
    selectedModel: selectedModel,
  );
  if (active.isNotEmpty) {
    return shortenComposerModelName(active);
  }
  final effectiveDefault = _effectiveDefaultModel(modelOptions, defaultModel);
  if (effectiveDefault.isNotEmpty) {
    return shortenComposerModelName(effectiveDefault);
  }
  return modelOptions.isEmpty ? '' : unavailableLabel;
}

/// Localized display text for one reasoning-effort token, falling back to the
/// title-cased token when the catalog reports a value the product has no
/// translation for.
String _runtimeEffortOptionLabel(LicoStrings strings, String effort) {
  final trimmed = effort.trim();
  return strings.reasoningEffortOptionLabel(
    trimmed,
    formatComposerReasoningEffortLabel(trimmed),
  );
}

String _selectedMenuValue({
  required List<String> modelOptions,
  required String selectedModel,
  required String defaultModel,
}) {
  final trimmed = selectedModel.trim();
  if (trimmed.isNotEmpty &&
      trimmed != defaultModel &&
      modelOptions.contains(trimmed)) {
    return trimmed;
  }
  if (defaultModel.isNotEmpty) {
    return '';
  }
  return trimmed.isNotEmpty && modelOptions.contains(trimmed) ? trimmed : '';
}

/// Compact runtime capsule label: `Model · Effort · Fast`
/// (omit empty trailing parts; [effort] is already display-ready).
String composeRuntimeCapsuleLabel({
  required String model,
  String effort = '',
  bool fast = false,
  String fastLabel = 'Fast',
}) {
  final parts = <String>[];
  final shortModel = shortenComposerModelName(model);
  if (shortModel.isNotEmpty) {
    parts.add(shortModel);
  }
  final effortLabel = effort.trim();
  if (effortLabel.isNotEmpty) {
    parts.add(effortLabel);
  }
  if (fast) {
    final label = fastLabel.trim();
    if (label.isNotEmpty) {
      parts.add(label);
    }
  }
  return parts.join(' · ');
}

/// Acativa capsule text: `Agent · Model · Effort`.
String composeOrchestrationAssignmentCapsuleLabel({
  required String agentLabel,
  String modelName = '',
  String reasoningEffort = '',
  bool fast = false,
  String fastLabel = 'Fast',
  required String Function(String effort) effortLabel,
  String Function(String model)? modelDisplayName,
}) {
  final parts = <String>[];
  final agent = agentLabel.trim();
  if (agent.isNotEmpty) parts.add(agent);
  final model = modelName.trim();
  if (model.isNotEmpty) {
    final displayed = (modelDisplayName ?? shortenComposerModelName)(model);
    if (displayed.trim().isNotEmpty) parts.add(displayed.trim());
  }
  final effort = reasoningEffort.trim();
  if (effort.isNotEmpty) {
    final displayed = effortLabel(effort).trim();
    if (displayed.isNotEmpty) parts.add(displayed);
  }
  if (fast && fastLabel.trim().isNotEmpty) parts.add(fastLabel.trim());
  return parts.join(' · ');
}

/// Title-cases a reasoning-effort token for capsule and menu display.
String formatComposerReasoningEffortLabel(String effort) {
  final trimmed = effort.trim();
  if (trimmed.isEmpty) {
    return trimmed;
  }
  // Token-aware casing for known multi-word efforts.
  const known = {'xhigh': 'XHigh'};
  final mapped = known[trimmed.toLowerCase()];
  if (mapped != null) {
    return mapped;
  }
  if (trimmed.length == 1) {
    return trimmed.toUpperCase();
  }
  return '${trimmed[0].toUpperCase()}${trimmed.substring(1)}';
}

/// Shortens an absolute workspace path for the composer capsule.
String shortenComposerWorkspacePath(String path, {String homeDirectory = ''}) {
  final normalized = path.trim();
  final home = homeDirectory.trim();
  var display = normalized;
  if (home.isNotEmpty) {
    if (normalized == home) {
      display = '~';
    } else if (normalized.startsWith('$home/')) {
      display = '~${normalized.substring(home.length)}';
    }
  }
  final segments = display.split('/')..removeWhere((s) => s.isEmpty);
  if (display.length <= 38 || segments.length <= 2) {
    return display;
  }
  final last = segments.last;
  if (display.startsWith('~/')) {
    return '~/…/$last';
  }
  if (display.startsWith('/')) {
    return '/${segments.first}/…/$last';
  }
  return '${segments.first}/…/$last';
}

/// Collapses a model id to a glanceable short label for the composer capsule.
String shortenComposerModelName(String model) {
  final trimmed = model.trim();
  if (trimmed.isEmpty) {
    return trimmed;
  }
  final slash = trimmed.lastIndexOf('/');
  final base = slash >= 0 ? trimmed.substring(slash + 1) : trimmed;
  if (base.length <= 28) {
    return base;
  }
  return '${base.substring(0, 25)}…';
}

/// Fusion dual-model toggle pill at the top of the runtime selector panel.
class _FusionModeToggle extends StatelessWidget {
  const _FusionModeToggle({
    super.key,
    required this.active,
    required this.label,
    required this.onToggle,
  });

  final bool active;
  final String label;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    final accent = active ? colors.selectionInk : colors.textMuted;
    return InkWell(
      onTap: onToggle,
      borderRadius: BorderRadius.circular(DsFusionModeToggle.inkRadius),
      child: Container(
        padding: DsFusionModeToggle.padding,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(DsFusionModeToggle.surfaceRadius),
          color: active
              ? colors.selectionInk.withValues(
                  alpha: DsFusionModeToggle.activeAlpha,
                )
              : colors.textMuted.withValues(
                  alpha: DsFusionModeToggle.inactiveAlpha,
                ),
          border: Border.all(
            color: accent.withValues(
              alpha: active
                  ? DsFusionModeToggle.borderColorActiveAlpha
                  : DsFusionModeToggle.inactiveBorderAlpha,
            ),
            width: DsFusionModeToggle.outlineWidth,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.hub_outlined,
              size: DsFusionModeToggle.workflowIconSize,
              color: accent,
            ),
            const SizedBox(width: DsFusionModeToggle.labelGap),
            Text(
              label,
              style: TextStyle(
                color: active ? colors.text : colors.textMuted,
                fontSize: DsFusionModeToggle.fontSize,
                fontWeight: DsFusionModeToggle.fontWeight,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One compact fusion slot selector (lead or sidekick).
class _FusionSlotRow extends StatelessWidget {
  const _FusionSlotRow({
    required this.label,
    required this.value,
    required this.options,
    required this.hint,
    required this.onChanged,
  });

  final String label;
  final String? value;
  final List<String> options;
  final String hint;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    return Row(
      children: [
        SizedBox(
          width: DsFusionSlotRow.labelWidth,
          child: Text(
            label,
            style: TextStyle(
              color: colors.textMuted,
              fontSize: DsFusionSlotRow.fontSize,
            ),
          ),
        ),
        const SizedBox(width: DsFusionSlotRow.selectorGap),
        Expanded(
          child: ApplePopupSelect<String>(
            value: value,
            dense: true,
            isExpanded: true,
            hint: hint,
            options: [
              for (final option in options)
                ApplePopupSelectOption(value: option, label: option),
            ],
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}
