import 'package:material_ui/material_ui.dart';
import 'package:licoup/src/frontend/appearance/design_values.g.dart';

final class MessageMarkdownStyle {
  const MessageMarkdownStyle({
    this.bodyFontSize = DsMessageMarkdownStyle.bodyFontSize,
    this.bodyLineHeight = DsMessageMarkdownStyle.bodyLineHeight,
    this.blockSpacing = DsMessageMarkdownStyle.blockSpacing,
    this.heading1FontSize = 18,
    this.heading2FontSize = 16,
    this.heading3FontSize = 15,
    this.headingLineHeight = DsMessageMarkdownStyle.headingLineHeight,
    this.headingWeight = DsMessageMarkdownStyle.headingWeight,
    this.codeFontSize = DsMessageMarkdownStyle.codeFontSize,
    this.codeLineHeight = DsMessageMarkdownStyle.codeLineHeight,
    this.codeRadius = DsMessageMarkdownStyle.codeRadius,
    this.codePadding = DsMessageMarkdownStyle.codePadding,
    this.showCodeLanguage = false,
    this.quoteRadius = DsMessageMarkdownStyle.quoteRadius,
    this.quotePaddingX = DsMessageMarkdownStyle.quotePaddingX,
    this.quotePaddingY = DsMessageMarkdownStyle.quotePaddingY,
    this.listMarkerWidth = DsMessageMarkdownStyle.listMarkerWidth,
    this.orderedListMarkerWidth = DsMessageMarkdownStyle.orderedListMarkerWidth,
    this.listItemSpacing = DsMessageMarkdownStyle.listItemSpacing,
    this.unorderedMarker = '-',
  });

  final double bodyFontSize;
  final double bodyLineHeight;
  final double blockSpacing;
  final double heading1FontSize;
  final double heading2FontSize;
  final double heading3FontSize;
  final double headingLineHeight;
  final FontWeight headingWeight;
  final double codeFontSize;
  final double codeLineHeight;
  final double codeRadius;
  final double codePadding;
  final bool showCodeLanguage;
  final double quoteRadius;
  final double quotePaddingX;
  final double quotePaddingY;
  final double listMarkerWidth;
  final double orderedListMarkerWidth;
  final double listItemSpacing;
  final String unorderedMarker;
}
