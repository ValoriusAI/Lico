import 'dart:convert';
import 'dart:io';

import 'package:analyzer/dart/analysis/analysis_context_collection.dart';
import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';

class GlassSites extends RecursiveAstVisitor<void> {
  GlassSites(this.path, this.unit, this.sites);
  final String path;
  final ResolvedUnitResult unit;
  final Map<String, List<String>> sites;

  static const surfaces = {
    'BackdropFilter',
    'AppleGlassSurface',
    'LicoPaneCard',
    'GlassEdgeLight',
    'LicoGlass',
    'LicoPromptBubble',
    'LicoGlassDialog',
    'MessagingConversationOverlayGlass',
    'MessagingGlassOptionCard',
    'MessagingUserBubbleGlass',
    'MessagingAgentBubble',
    'MessagingHoverPopover',
    'LicoSearchCapsule',
    'LicoGlassRegion',
    'GlassSpecularRimPainter',
    'MessagingConversationHeaderBar',
    'AppleGlassActionButton',
    'AppleGlassNoticeBanner',
    'ApplePopupSelect',
    'LicoApprovalCard',
  };

  void record(AstNode node, Element? target) {
    if (target is! ConstructorElement && target is! MethodElement) return;
    final type = target!.enclosingElement;
    if (type is! InterfaceElement) return;
    final name = type.name!;
    if (name == 'ImageFilter') {
      if (!{'blur', 'compose', 'shader'}.contains(target.name)) return;
    } else if (target is! ConstructorElement || !surfaces.contains(name)) {
      return;
    }
    final member = target.name == 'new' ? '' : '.${target.name}';
    addSite(node, '$name$member');
  }

  void addSite(AstNode node, String binding) {
    final enclosing = node
        .thisOrAncestorOfType<ClassDeclaration>()
        ?.namePart
        .typeName
        .lexeme;
    final method =
        node.thisOrAncestorOfType<MethodDeclaration>()?.name.lexeme ??
        node.thisOrAncestorOfType<FunctionDeclaration>()?.name.lexeme ??
        'constructor';
    final site = '$path:${enclosing == null ? "" : "$enclosing."}$method';
    final id = '$site -> $binding';
    (sites[id] ??= []).add(
      '$path:${unit.lineInfo.getLocation(node.offset).lineNumber}',
    );
  }

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    final e = node.element;
    if (e is GetterElement &&
        e.enclosingElement.name == '_ResolvedParameters' &&
        e.library.firstFragment.source.shortName == 'design_styles.dart') {
      addSite(node, 'DesignStyles.${e.name}');
    }
    super.visitSimpleIdentifier(node);
  }

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    record(node, node.constructorName.element);
    super.visitInstanceCreationExpression(node);
  }

  @override
  void visitConstructorReference(ConstructorReference node) {
    record(node, node.constructorName.element);
    super.visitConstructorReference(node);
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    record(node, node.methodName.element);
    super.visitMethodInvocation(node);
  }
}

Future<Map<String, List<String>>> glassSites(Directory app) async {
  final src = Directory('${app.path}/lib/src/frontend/');
  final files = src
      .listSync(recursive: true, followLinks: false)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart') && !f.path.endsWith('.g.dart'));
  final contexts = AnalysisContextCollection(includedPaths: [app.path]);
  final sites = <String, List<String>>{};
  try {
    for (final file in files) {
      final unit = await contexts
          .contextFor(file.path)
          .currentSession
          .getResolvedUnit(file.path);
      if (unit is! ResolvedUnitResult) {
        throw StateError('Cannot resolve ${file.path}');
      }
      final errors = unit.diagnostics.where((d) => d.severity.name == 'error');
      if (errors.isNotEmpty) throw StateError('${file.path}: ${errors.first}');
      unit.unit.accept(
        GlassSites(file.path.substring(src.path.length), unit, sites),
      );
    }
  } finally {
    await contexts.dispose();
  }
  return sites;
}

Future<void> main() async {
  final app = Directory.fromUri(
    Platform.script.resolve('../../../apps/desktop'),
  );
  final registered = jsonDecode(
    File('${app.path}/design/glass_sites.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final design = jsonDecode(
    File('${app.path}/design/glass.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final roles = (design['roles'] as Map).keys.toSet();
  final found = await glassSites(app);
  for (final site in {...registered.keys, ...found.keys}) {
    final locations = found[site] ?? const [];
    final expected = (registered[site] as List?)?.cast<String>() ?? const [];
    if (expected.isEmpty ||
        expected.length != locations.length ||
        expected.any(
          (s) => s != 'forward' && s != 'renderer' && !roles.contains(s),
        )) {
      stderr.writeln(
        'Unregistered glass use: $site; expected $expected, found $locations',
      );
      exitCode = 1;
    }
  }
  if (exitCode == 0) {
    stdout.writeln(
      '${found.values.expand((v) => v).length} registered glass sites',
    );
  }
}
