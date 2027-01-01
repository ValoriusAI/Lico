import 'package:flutter/widgets.dart';

import 'package:licoup/src/frontend/appearance/design_values.g.dart';

/// Project-wide content rhythm. Adjacent peer content must use [item] or a
/// larger token; compact spacing is reserved for content inside one component.
abstract final class LicoContentSpacing {
  static const double inline = DsLicoContentSpacing.inline;
  static const double compact = DsLicoContentSpacing.compact;
  static const double item = DsLicoContentSpacing.item;
  static const double section = DsLicoContentSpacing.section;

  static const EdgeInsets page = EdgeInsets.all(item);
  static const EdgeInsets peerItem = EdgeInsets.only(bottom: item);

  /// Horizontal inset shared by a feature-pane title bar and its content
  /// container, so the title left edge lines up with the container left edge.
  static const double paneInset = section;

  /// Equal gap above the title and between the title and the content
  /// container.
  static const double paneTitleGap = DsLicoContentSpacing.paneTitleGap;

  /// Inner padding of the feature-pane content container. Top matches
  /// [paneTitleGap]; the other sides keep [paneInset] so cards stay aligned
  /// with the title bar.
  static const EdgeInsets paneContentPadding = EdgeInsets.fromLTRB(
    paneInset,
    paneTitleGap,
    paneInset,
    paneInset,
  );

  /// Title-bar padding: same horizontal inset as the container, matching
  /// [paneTitleGap] above the title, and no extra gap below — the container's
  /// top padding is the title-to-content gap.
  static const EdgeInsets paneTitlePadding = EdgeInsets.fromLTRB(
    paneInset,
    paneTitleGap,
    paneInset,
    0,
  );
}
