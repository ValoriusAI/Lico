import 'package:material_ui/material_ui.dart';

import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/frontend/features/agents/data/plan_document_loader.dart';
import 'package:licoup/src/frontend/shared/ui/lico_pane_card.dart';
import 'package:licoup/src/frontend/l10n/lico_strings.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';

/// Read-only view of the bound Lico Agent plan file under portable client data.
class LicoPlanDocumentPanel extends StatefulWidget {
  const LicoPlanDocumentPanel({
    super.key,
    required this.planPath,
    this.refreshToken = 0,
    this.loader = unavailablePlanDocumentLoader,
  });

  final String planPath;
  final int refreshToken;
  final PlanDocumentLoader loader;

  @override
  State<LicoPlanDocumentPanel> createState() => _LicoPlanDocumentPanelState();
}

class _LicoPlanDocumentPanelState extends State<LicoPlanDocumentPanel> {
  String _content = '';
  String? _error;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void didUpdateWidget(covariant LicoPlanDocumentPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.planPath != widget.planPath ||
        oldWidget.refreshToken != widget.refreshToken) {
      _reload();
    }
  }

  Future<void> _reload() async {
    final path = widget.planPath.trim();
    if (path.isEmpty) {
      setState(() {
        _content = '';
        _error = null;
      });
      return;
    }
    try {
      final text = await widget.loader(path);
      if (!mounted) return;
      setState(() {
        _content = text;
        _error = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _content = '';
        _error = 'plan_read_failed';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    final strings = LicoStrings.of(context);
    return Material(
      color:
          (colors.isDark
                  ? LicoPaneGlass.contentInnerCardFill
                  : colors.surfaceLow)
              .withAlpha(
                colors.isDark
                    ? DsLicoPlanDocumentPanel.darkFillAlphaByte
                    : DsLicoPlanDocumentPanel.lightFillAlphaByte,
              ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: DsLicoPlanDocumentPanel.headerPadding,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    strings.planDocumentTitle,
                    style: TextStyle(
                      fontWeight: DsLicoPlanDocumentPanel.fontWeight,
                      color: colors.text,
                    ),
                  ),
                ),
                IconButton(
                  key: const Key('lico-plan-doc-refresh'),
                  tooltip: strings.refresh,
                  onPressed: _reload,
                  icon: const Icon(
                    Icons.refresh,
                    size: DsLicoPlanDocumentPanel.refreshIconSize,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: DsLicoPlanDocumentPanel.documentPadding,
              child: SelectableText(
                _error != null
                    ? strings.planDocumentUnavailable
                    : (_content.trim().isEmpty
                          ? strings.planDocumentEmpty
                          : _content),
                style: TextStyle(
                  color: _error != null ? colors.textMuted : colors.text,
                  fontSize: DsLicoPlanDocumentPanel.fontSize,
                  height: DsLicoPlanDocumentPanel.lineHeight,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
