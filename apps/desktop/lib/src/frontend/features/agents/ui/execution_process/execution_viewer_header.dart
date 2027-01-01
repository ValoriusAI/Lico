import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/frontend/l10n/lico_strings.dart';
import 'package:licoup/src/frontend/shared/ui/lico_pane_card.dart';
import 'package:licoup/src/frontend/shared/ui/lico_radius.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';

class ExecutionViewerHeader extends StatelessWidget {
  const ExecutionViewerHeader({
    super.key,
    required this.agentIcon,
    required this.agentName,
    required this.conversationTitle,
    required this.onClose,
    required this.searchController,
    required this.searchFocus,
    required this.onSearchChanged,
    required this.onNextMatch,
    required this.onPreviousMatch,
    required this.hasSubmittedQuery,
    required this.matchCount,
    required this.matchIndex,
  });

  final Widget agentIcon;
  final String agentName;
  final String conversationTitle;
  final VoidCallback onClose;
  final TextEditingController searchController;
  final FocusNode searchFocus;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onNextMatch;
  final VoidCallback onPreviousMatch;
  final bool hasSubmittedQuery;
  final int matchCount;
  final int matchIndex;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    final strings = LicoStrings.of(context);
    final identity = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: DsExecutionViewerHeader.identityPadding,
          child: SizedBox(
            width: DsExecutionViewerHeader.identityWidth2,
            height: DsExecutionViewerHeader.identityHeight2,
            child: agentIcon,
          ),
        ),
        const SizedBox(width: DsExecutionViewerHeader.identityWidth),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                agentName,
                style: TextStyle(
                  color: colors.text,
                  fontSize: DsExecutionViewerHeader.identityFontSize2,
                  fontWeight: DsExecutionViewerHeader.identityFontWeight,
                ),
              ),
              const SizedBox(height: DsExecutionViewerHeader.identityHeight),
              Text(
                conversationTitle,
                style: TextStyle(
                  color: colors.textMuted,
                  fontSize: DsExecutionViewerHeader.identityFontSize,
                ),
              ),
            ],
          ),
        ),
      ],
    );
    final close = IconButton(
      key: const Key('execution-process-close'),
      tooltip: strings.close,
      onPressed: onClose,
      icon: const Icon(
        Icons.close_rounded,
        size: DsExecutionViewerHeader.closeIconSize,
      ),
    );
    return Padding(
      padding: DsExecutionViewerHeader.padding,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
          if (constraints.maxWidth >= 800 * scale) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: identity),
                const SizedBox(width: DsExecutionViewerHeader.width3),
                Expanded(flex: 2, child: _buildSearch(context)),
                const SizedBox(width: DsExecutionViewerHeader.width2),
                Expanded(
                  child: Align(alignment: Alignment.topRight, child: close),
                ),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: identity),
                  const SizedBox(width: DsExecutionViewerHeader.width),
                  close,
                ],
              ),
              const SizedBox(height: DsExecutionViewerHeader.height),
              _buildSearch(context),
            ],
          );
        },
      ),
    );
  }

  Widget _buildSearch(BuildContext context) {
    final colors = context.licoColors;
    final strings = LicoStrings.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.enter, shift: true):
                onPreviousMatch,
          },
          child: TextField(
            key: const Key('execution-process-search'),
            controller: searchController,
            focusNode: searchFocus,
            onChanged: onSearchChanged,
            onEditingComplete: () {},
            onSubmitted: (_) => onNextMatch(),
            textInputAction: TextInputAction.search,
            style: TextStyle(
              color: colors.text,
              fontSize: DsExecutionViewerHeader.buildSearchFontSize2,
            ),
            decoration: InputDecoration(
              hintText: strings.executionProcessSearch,
              hintMaxLines: 2,
              prefixIcon: Icon(
                Icons.search_rounded,
                color: colors.textMuted,
                size: DsExecutionViewerHeader.buildSearchPrefixIconSize,
              ),
              suffixIcon: searchController.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: strings.clearSearch,
                      onPressed: () {
                        searchController.clear();
                        onSearchChanged('');
                      },
                      icon: const Icon(
                        Icons.close_rounded,
                        size: DsExecutionViewerHeader
                            .buildSearchSuffixIconIconSize,
                      ),
                    ),
              isDense: true,
              filled: true,
              fillColor: (colors.isDark
                  ? LicoPaneGlass.contentInnerCardFill
                  : colors.surfaceLow),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(LicoRadius.chip),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        if (hasSubmittedQuery)
          Row(
            children: [
              Expanded(
                child: Text(
                  matchCount == 0
                      ? strings.executionProcessNoMatches
                      : strings.executionProcessMatches(
                          matchIndex + 1,
                          matchCount,
                        ),
                  key: const Key('execution-process-match-count'),
                  style: TextStyle(
                    color: colors.textMuted,
                    fontSize: DsExecutionViewerHeader.buildSearchFontSize,
                  ),
                ),
              ),
              IconButton(
                key: const Key('execution-process-previous-match'),
                tooltip: strings.executionProcessPreviousMatch,
                onPressed: matchCount == 0 ? null : onPreviousMatch,
                icon: const Icon(
                  Icons.keyboard_arrow_up_rounded,
                  size: DsExecutionViewerHeader.buildSearchIconSize2,
                ),
              ),
              IconButton(
                key: const Key('execution-process-next-match'),
                tooltip: strings.executionProcessNextMatch,
                onPressed: matchCount == 0 ? null : onNextMatch,
                icon: const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: DsExecutionViewerHeader.buildSearchIconSize,
                ),
              ),
            ],
          ),
      ],
    );
  }
}
