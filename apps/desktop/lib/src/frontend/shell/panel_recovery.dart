import 'package:material_ui/material_ui.dart';

import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/contracts/presentation/semantic_destination.dart';
import 'package:licoup/src/frontend/l10n/lico_strings.dart';

/// Destinations can remain mounted offstage or alongside another destination.
/// Keep their recovery controls inside the corresponding content bounds.
final class PanelRecovery extends InheritedWidget {
  const PanelRecovery({
    super.key,
    required this.section,
    required this.footer,
    this.advisory,
    required this.conversationPlaceholder,
    required this.scanFailed,
    required this.bootstrapping,
    required this.retryConversations,
    required super.child,
  });

  final ClientSection section;
  final String? advisory;
  final ({String message, List<Widget> actions})? footer;
  final String? conversationPlaceholder;
  final bool scanFailed;
  final bool bootstrapping;
  final VoidCallback? retryConversations;

  String? emptyPlaceholder(BuildContext context, {bool groupsOnly = false}) =>
      conversationPlaceholder ??
      (scanFailed && !groupsOnly ? LicoStrings.of(context).unavailable : null);

  static PanelRecovery? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PanelRecovery>();

  @override
  bool updateShouldNotify(PanelRecovery oldWidget) =>
      section != oldWidget.section ||
      advisory != oldWidget.advisory ||
      footer != oldWidget.footer ||
      scanFailed != oldWidget.scanFailed ||
      bootstrapping != oldWidget.bootstrapping ||
      retryConversations != oldWidget.retryConversations ||
      conversationPlaceholder != oldWidget.conversationPlaceholder;
}

final class DestinationBody extends StatelessWidget {
  const DestinationBody({
    super.key,
    required this.section,
    this.centerRecovery = false,
    required this.child,
  });

  final ClientSection section;
  final bool centerRecovery;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final recovery = PanelRecovery.maybeOf(context);
    if (recovery == null) return child;
    final footer = recovery.section == section ? recovery.footer : null;
    if (centerRecovery && footer != null) {
      return Center(
        child: SingleChildScrollView(
          padding: DsDestinationBody.centeredRecoveryPadding,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline_rounded,
                size: DsDestinationBody.centeredErrorIconSize,
              ),
              const SizedBox(height: DsDestinationBody.centeredStatusGap),
              Semantics(
                liveRegion: true,
                child: Text(footer.message, textAlign: TextAlign.center),
              ),
              const SizedBox(height: DsDestinationBody.centeredActionGap),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: DsDestinationBody.centeredActionSpacing,
                children: footer.actions,
              ),
            ],
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: child),
        if (recovery.section == section)
          if (recovery.advisory case final String message)
            _StartupAdvisory(message: message),
        if (footer != null)
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height / 3,
            ),
            child: Material(
              color: Theme.of(context).colorScheme.errorContainer,
              child: SafeArea(
                top: false,
                child: SingleChildScrollView(
                  padding: DsDestinationBody.inlineFooterPadding,
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: DsDestinationBody.inlineFooterSpacing,
                    children: [
                      Semantics(liveRegion: true, child: Text(footer.message)),
                      ...footer.actions,
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _StartupAdvisory extends StatefulWidget {
  const _StartupAdvisory({required this.message});
  final String message;
  @override
  State<_StartupAdvisory> createState() => _StartupAdvisoryState();
}

class _StartupAdvisoryState extends State<_StartupAdvisory> {
  String? _dismissed;

  @override
  Widget build(BuildContext context) {
    if (_dismissed == widget.message) return const SizedBox.shrink();
    return Material(
      key: const Key('startup-advisory'),
      color: Theme.of(context).colorScheme.secondaryContainer,
      child: Row(
        children: [
          const SizedBox(width: DsStartupAdvisory.messageGap),
          Expanded(
            child: Semantics(liveRegion: true, child: Text(widget.message)),
          ),
          IconButton(
            tooltip: LicoStrings.of(context).dismiss,
            onPressed: () => setState(() => _dismissed = widget.message),
            icon: const Icon(
              Icons.close,
              size: DsStartupAdvisory.dismissIconSize,
            ),
          ),
        ],
      ),
    );
  }
}
