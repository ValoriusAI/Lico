import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/frontend/l10n/lico_strings.dart';
import 'package:licoup/src/frontend/shared/ui/lico_typography.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';

import 'conversation_execution_models.dart';
import 'execution_document.dart';
import 'execution_viewer_records.dart';

class ExecutionViewerBody extends StatelessWidget {
  const ExecutionViewerBody({
    super.key,
    required this.snapshot,
    required this.document,
    required this.requestedDocument,
    required this.scrollController,
    required this.matches,
    required this.matchIndex,
    required this.showLatest,
    required this.onDocumentRequested,
    required this.onPreparing,
    required this.onScroll,
    required this.onBackToLatest,
    required this.onCopyText,
    required this.onSelectedTextChanged,
    required this.onCopySelection,
  });

  final ConversationExecutionSnapshot snapshot;
  final ExecutionDocument? document;
  final ExecutionDocument? requestedDocument;
  final ScrollController scrollController;
  final List<ExecutionSearchMatch> matches;
  final int matchIndex;
  final bool showLatest;
  final ValueChanged<ExecutionDocument> onDocumentRequested;
  final VoidCallback onPreparing;
  final bool Function(ScrollNotification) onScroll;
  final VoidCallback onBackToLatest;
  final Future<void> Function(String) onCopyText;
  final ValueChanged<String> onSelectedTextChanged;
  final VoidCallback onCopySelection;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    final strings = LicoStrings.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: DsExecutionViewerBody.padding3,
          child: Wrap(
            spacing: DsExecutionViewerBody.spacing,
            runSpacing: DsExecutionViewerBody.runSpacing,
            children: [
              Text(
                strings.executionProcess,
                style: TextStyle(
                  color: colors.text,
                  fontSize: DsExecutionViewerBody.fontSize4,
                  fontWeight: DsExecutionViewerBody.fontWeight,
                ),
              ),
              Text(
                strings.executionProcessRecords(snapshot.records.length),
                style: TextStyle(
                  color: colors.textMuted,
                  fontSize: DsExecutionViewerBody.fontSize3,
                ),
              ),
              if (snapshot.loading)
                Text(
                  strings.executionProcessLoading,
                  key: const Key('execution-process-loading'),
                  style: TextStyle(
                    color: colors.textMuted,
                    fontSize: DsExecutionViewerBody.fontSize2,
                  ),
                ),
            ],
          ),
        ),
        if (snapshot.error != null)
          Padding(
            padding: DsExecutionViewerBody.padding2,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxHeight: DsExecutionViewerBody.constraintsMaxHeight,
                    ),
                    child: ExecutionViewerSelection(
                      onCopySelection: onCopySelection,
                      onSelectedTextChanged: onSelectedTextChanged,
                      child: SingleChildScrollView(
                        primary: false,
                        child: Text(
                          snapshot.error!,
                          key: const Key('execution-process-error'),
                          style: TextStyle(
                            color: colors.warning,
                            fontSize: DsExecutionViewerBody.fontSize,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                IconButton(
                  key: const Key('execution-process-copy-error'),
                  tooltip: strings.copyFailureReport,
                  onPressed: () => unawaited(onCopyText(snapshot.error!)),
                  icon: const Icon(
                    Icons.copy_outlined,
                    size: DsExecutionViewerBody.iconSize,
                  ),
                ),
              ],
            ),
          ),
        Expanded(
          child: snapshot.records.isEmpty
              ? Center(
                  child: Padding(
                    padding: DsExecutionViewerBody.padding,
                    child: Text(
                      snapshot.loading
                          ? strings.executionProcessLoading
                          : strings.executionProcessEmpty,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: colors.textMuted),
                    ),
                  ),
                )
              : LayoutBuilder(
                  builder: (context, constraints) {
                    final textStyle = TextStyle(
                      inherit: false,
                      color: colors.text,
                      fontFamily: LicoTypography.monoFamily,
                      fontFamilyFallback: LicoTypography.monoFallback,
                      fontSize: DsExecutionViewerBody.textStyleFontSize,
                      height: DsExecutionViewerBody.textStyleLineHeight,
                    );
                    final headerStyle = TextStyle(
                      inherit: false,
                      color: colors.textMuted,
                      fontFamily: LicoTypography.bundledSansFamily,
                      fontFamilyFallback: LicoTypography.sansFallback,
                      fontSize: DsExecutionViewerBody.headerStyleFontSize,
                      height: DsExecutionViewerBody.headerStyleLineHeight,
                      fontWeight: DsExecutionViewerBody.headerStyleFontWeight,
                    );
                    final width = math.max(1.0, constraints.maxWidth - 36);
                    final scaler = MediaQuery.textScalerOf(context);
                    final direction = Directionality.of(context);
                    final locale = Localizations.localeOf(context);
                    var requested = requestedDocument;
                    final expected = requested ?? document;
                    if (expected == null ||
                        expected.records != snapshot.records ||
                        expected.width != width ||
                        expected.textStyle != textStyle ||
                        expected.headerStyle != headerStyle ||
                        expected.textScaler != scaler ||
                        expected.direction != direction ||
                        expected.locale != locale) {
                      requested = ExecutionDocument(
                        records: snapshot.records,
                        width: width,
                        textStyle: textStyle,
                        headerStyle: headerStyle,
                        textScaler: scaler,
                        direction: direction,
                        locale: locale,
                        headerLabels: [
                          for (
                            var index = 0;
                            index < snapshot.records.length;
                            index++
                          )
                            [
                              if (snapshot.records[index].kind.isNotEmpty)
                                snapshot.records[index].kind
                              else
                                strings.executionProcessRecord(index + 1),
                              if (snapshot.records[index].timestamp.isNotEmpty)
                                snapshot.records[index].timestamp,
                            ].join(' · '),
                        ],
                      );
                      onDocumentRequested(requested);
                    }
                    final current = document;
                    if (current == null ||
                        (requested != null &&
                            !current.sameLayoutAs(requested))) {
                      onPreparing();
                      return Center(
                        child: Text(
                          strings.executionProcessPreparing,
                          key: const Key('execution-process-preparing'),
                          style: TextStyle(color: colors.textMuted),
                        ),
                      );
                    }
                    return ExecutionViewerRecords(
                      document: current,
                      scrollController: scrollController,
                      matches: matches,
                      matchIndex: matchIndex,
                      preparing: requested != null,
                      showLatest: showLatest,
                      onScroll: onScroll,
                      onBackToLatest: onBackToLatest,
                      onCopyText: onCopyText,
                      onSelectedTextChanged: onSelectedTextChanged,
                      onCopySelection: onCopySelection,
                    );
                  },
                ),
        ),
      ],
    );
  }
}
