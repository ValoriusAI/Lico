import 'dart:convert';
import 'dart:developer';

import 'package:material_ui/material_ui.dart';

import 'design_styles.dart';

/// Optional paint decisions that cannot be inferred from a theme, such as
/// whether a particular surface can actually read its backdrop.
abstract interface class DesignTraceTarget {
  Map<String, Object>? debugDesignDecision(String id);
}

/// Collect data on demand. Never retain elements, request user content, or
/// subscribe the caller to the themes it inspects.
Map<String, Object> inspectDesign(Element root, String id) {
  final themes = <DesignStyles>{};
  final decisions = <Map<String, Object>>[];
  void visit(Element element) {
    final widget = element.widget;
    if (widget is Theme) {
      final styles = widget.data.extension<DesignStyles>();
      if (styles != null) themes.add(styles);
    }
    if (element is StatefulElement) {
      final state = element.state;
      if (state is DesignTraceTarget) {
        final result = (state as DesignTraceTarget).debugDesignDecision(id);
        if (result != null) decisions.add(result);
      }
    }
    element.visitChildren(visit);
  }

  visit(root);
  final layers = <Map<String, Object>>[];
  for (final theme in themes) {
    if (theme.contains(id)) layers.add(theme.trace(id));
  }
  return {'themes': layers, 'surfaces': decisions};
}

bool _installed = false;

/// Called only from an assert in the theme builder. Available to DevTools and
/// VM service clients in a debug session, never in release or profile.
bool installDesignInspector() {
  if (_installed) return true;
  registerExtension('ext.lico.design.trace', (method, params) async {
    final id = params['id'];
    final root = WidgetsBinding.instance.rootElement;
    if (id == null || id.isEmpty || root == null) {
      return ServiceExtensionResponse.error(
        ServiceExtensionResponse.invalidParams,
        'Expected id and a mounted app',
      );
    }
    return ServiceExtensionResponse.result(jsonEncode(inspectDesign(root, id)));
  });
  _installed = true;
  return true;
}
