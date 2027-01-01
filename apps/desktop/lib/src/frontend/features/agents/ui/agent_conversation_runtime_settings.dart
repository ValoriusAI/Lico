import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/frontend/l10n/lico_strings.dart';
import 'package:licoup/src/frontend/shared/ui/apple_control_metrics.dart';
import 'package:licoup/src/frontend/shared/ui/apple_glass.dart';
import 'package:licoup/src/frontend/shared/ui/apple_popup_select.dart';
import 'package:licoup/src/frontend/shared/ui/lico_motion.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';

class ConversationRuntimeSettingsBar extends StatelessWidget {
  const ConversationRuntimeSettingsBar({
    super.key,
    required this.enabled,
    required this.modelOptions,
    required this.selectedModel,
    required this.reasoningEffortOptions,
    required this.selectedReasoningEffort,
    required this.onModelChanged,
    required this.onReasoningEffortChanged,
    this.defaultModel = '',
    this.defaultReasoningEffort = '',
    this.showWorkingDirectory = false,
    this.workingDirectory = '',
    this.workingDirectorySelectable = false,
    this.onChooseWorkingDirectory,
  });

  final bool enabled;
  final List<String> modelOptions;
  final String selectedModel;
  final List<String> reasoningEffortOptions;
  final String selectedReasoningEffort;
  final ValueChanged<String> onModelChanged;
  final ValueChanged<String> onReasoningEffortChanged;
  final String defaultModel;
  final String defaultReasoningEffort;
  final bool showWorkingDirectory;
  final String workingDirectory;
  final bool workingDirectorySelectable;
  final VoidCallback? onChooseWorkingDirectory;

  @override
  Widget build(BuildContext context) {
    final strings = LicoStrings.of(context);
    final model = modelOptions.contains(selectedModel) ? selectedModel : '';
    final reasoning = reasoningEffortOptions.contains(selectedReasoningEffort)
        ? selectedReasoningEffort
        : '';
    final effortDefault = () {
      final configured = defaultReasoningEffort.trim();
      if (configured.isNotEmpty &&
          reasoningEffortOptions.contains(configured)) {
        return configured;
      }
      return reasoningEffortOptions.isEmpty ? '' : reasoningEffortOptions.first;
    }();
    final effortDefaultLabel = effortDefault.isEmpty
        ? strings.defaultModelUnavailable
        : strings.reasoningEffortOptionLabel(effortDefault, effortDefault);
    return Wrap(
      spacing: DsConversationRuntimeSettingsBar.spacing,
      runSpacing: DsConversationRuntimeSettingsBar.runSpacing,
      children: [
        if (modelOptions.isNotEmpty)
          _RuntimeModelSelect(
            key: const ValueKey('conversation-model-select'),
            value: model,
            options: modelOptions,
            enabled: enabled,
            defaultModel: defaultModel,
            onChanged: onModelChanged,
          ),
        if (reasoningEffortOptions.isNotEmpty)
          _RuntimeSettingSelect(
            key: const ValueKey('conversation-reasoning-select'),
            label: strings.reasoningSetting,
            value: reasoning,
            options: reasoningEffortOptions,
            enabled: enabled,
            defaultLabel: effortDefaultLabel,
            onChanged: onReasoningEffortChanged,
          ),
        if (showWorkingDirectory)
          ConversationWorkingDirectoryControl(
            key: const ValueKey('conversation-working-directory-select'),
            workingDirectory: workingDirectory,
            enabled: workingDirectorySelectable,
            onPressed: onChooseWorkingDirectory,
          ),
      ],
    );
  }
}

class _RuntimeModelSelect extends StatelessWidget {
  const _RuntimeModelSelect({
    super.key,
    required this.value,
    required this.options,
    required this.enabled,
    required this.defaultModel,
    required this.onChanged,
  });

  final String value;
  final List<String> options;
  final bool enabled;
  final String defaultModel;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final strings = LicoStrings.of(context);
    final normalizedDefault = defaultModel.trim();
    final effectiveDefault = options.contains(normalizedDefault)
        ? normalizedDefault
        : '';
    final selectedModel = options.contains(value) ? value : '';
    final String? selectedOptionValue = switch ((
      selectedModel,
      effectiveDefault,
    )) {
      (final selected, _)
          when selected.isNotEmpty && selected != effectiveDefault =>
        selected,
      (_, final model) when model.isNotEmpty => '',
      _ => null,
    };

    return ConstrainedBox(
      constraints: const BoxConstraints(
        minWidth: DsRuntimeModelSelect.minWidth,
        maxWidth: DsRuntimeModelSelect.maxWidth,
      ),
      child: ApplePopupSelect<String>(
        value: selectedOptionValue,
        hint: strings.selectModel,
        isExpanded: true,
        dense: true,
        enabled: enabled,
        options: [
          for (final option in options)
            ApplePopupSelectOption(
              value: option == effectiveDefault ? '' : option,
              label: option == effectiveDefault
                  ? strings.defaultValueDisplay(option)
                  : option,
            ),
        ],
        onChanged: enabled ? onChanged : null,
      ),
    );
  }
}

class _RuntimeSettingSelect extends StatelessWidget {
  const _RuntimeSettingSelect({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.enabled,
    required this.defaultLabel,
    required this.onChanged,
  });

  final String label;
  final String value;
  final List<String> options;
  final bool enabled;
  final String defaultLabel;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(
        minWidth: DsRuntimeSettingSelect.minWidth,
        maxWidth: DsRuntimeSettingSelect.maxWidth,
      ),
      child: ApplePopupSelect<String>(
        value: value,
        isExpanded: true,
        dense: true,
        enabled: enabled,
        options: [
          ApplePopupSelectOption(value: '', label: '$label · $defaultLabel'),
          for (final option in options)
            ApplePopupSelectOption(value: option, label: '$label · $option'),
        ],
        onChanged: enabled ? onChanged : null,
      ),
    );
  }
}

class ConversationWorkingDirectoryControl extends StatelessWidget {
  const ConversationWorkingDirectoryControl({
    super.key,
    required this.workingDirectory,
    required this.enabled,
    required this.onPressed,
  });

  final String workingDirectory;
  final bool enabled;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    final strings = LicoStrings.of(context);
    final normalized = workingDirectory.trim();
    final canChoose = enabled && onPressed != null;
    final basename = p.basename(normalized);
    final directoryLabel = normalized.isEmpty
        ? strings.chooseWorkingDirectory
        : basename.isEmpty
        ? normalized
        : basename;
    final tooltip = normalized.isEmpty
        ? strings.chooseWorkingDirectory
        : canChoose
        ? '${strings.changeWorkingDirectory}\n$normalized'
        : '${strings.workingDirectoryFixedForSession}\n$normalized';
    final textColor = canChoose
        ? colors.text.withAlpha(
            DsConversationWorkingDirectoryControl.enabledTextAlphaByte,
          )
        : colors.textMuted.withAlpha(
            DsConversationWorkingDirectoryControl.disabledTextAlphaByte,
          );

    return ConstrainedBox(
      constraints: const BoxConstraints(
        minWidth: DsConversationWorkingDirectoryControl.minWidth,
        maxWidth: DsConversationWorkingDirectoryControl.maxWidth,
      ),
      child: Tooltip(
        message: tooltip,
        waitDuration: LicoMotion.tooltipWait,
        child: Semantics(
          button: true,
          enabled: canChoose,
          label: '${strings.workingDirectory}: $directoryLabel',
          child: AppleGlassSurface(
            borderRadius: BorderRadius.circular(
              AppleControlMetrics.controlCornerRadius,
            ),
            fillAlpha: colors.isDark ? (canChoose ? 22 : 12) : 10,
            child: InkWell(
              onTap: canChoose ? onPressed : null,
              mouseCursor: canChoose
                  ? SystemMouseCursors.click
                  : SystemMouseCursors.basic,
              child: Padding(
                padding: DsConversationWorkingDirectoryControl.padding,
                child: Row(
                  children: [
                    Icon(
                      canChoose
                          ? Icons.folder_open_outlined
                          : Icons.folder_outlined,
                      size:
                          DsConversationWorkingDirectoryControl.folderIconSize,
                      color: canChoose
                          ? colors.primaryStrong
                          : colors.textMuted.withAlpha(
                              DsConversationWorkingDirectoryControl
                                  .disabledFolderAlphaByte,
                            ),
                    ),
                    const SizedBox(
                      width: DsConversationWorkingDirectoryControl.pathGap,
                    ),
                    Expanded(
                      child: Text(
                        '${strings.workingDirectory} · $directoryLabel',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: textColor,
                          fontSize:
                              DsConversationWorkingDirectoryControl.fontSize,
                          fontWeight:
                              DsConversationWorkingDirectoryControl.fontWeight,
                          letterSpacing: DsConversationWorkingDirectoryControl
                              .letterSpacing,
                          height:
                              DsConversationWorkingDirectoryControl.lineHeight,
                        ),
                      ),
                    ),
                    if (!canChoose) ...[
                      const SizedBox(
                        width: DsConversationWorkingDirectoryControl.lockGap,
                      ),
                      Icon(
                        Icons.lock_outline_rounded,
                        size:
                            DsConversationWorkingDirectoryControl.lockIconSize,
                        color: colors.textMuted.withAlpha(
                          DsConversationWorkingDirectoryControl.lockAlphaByte,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
