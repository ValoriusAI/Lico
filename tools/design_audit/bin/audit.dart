import 'dart:convert';
import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/source/line_info.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';

/// Look only at literal values in visual argument positions. No rewriting,
/// evaluation of application code, or assertions about rendered behavior.
class VisualArguments extends RecursiveAstVisitor<void> {
  VisualArguments(this.path, this.source, this.output);
  final String path;
  final String source;
  final List<Map<String, Object>> output;
  static const units = {
    'fontSize': 'sp',
    'letterSpacing': 'offset',
    'wordSpacing': 'offset',
    'blurRadius': 'blur',
    'spreadRadius': 'offset',
    'blurSigma': 'blur',
    'sigmaX': 'blur',
    'sigmaY': 'blur',
    'alpha': 'alpha',
    'opacity': 'alpha',
    'iconSize': 'px',
    'strokeWidth': 'px',
    'spacing': 'px',
    'runSpacing': 'px',
    'radius': 'px',
    'elevation': 'px',
    'thickness': 'px',
    'focusWidth': 'px',
    'minWidth': 'px',
    'maxWidth': 'px',
    'minHeight': 'px',
    'maxHeight': 'px',
  };
  static const spaces = {
    'EdgeInsets.all',
    'EdgeInsets.symmetric',
    'EdgeInsets.only',
    'EdgeInsets.fromLTRB',
    'EdgeInsetsDirectional.only',
    'EdgeInsetsDirectional.fromSTEB',
  };
  String called(ArgumentList n) {
    final parent = n.parent;
    if (parent == null) return '';
    return source
        .substring(parent.offset, n.offset)
        .trim()
        .replaceFirst(RegExp(r'^(const|new)\s+'), '');
  }

  void add(AstNode node, String type, Object value, String role) {
    final cls = node
        .thisOrAncestorOfType<ClassDeclaration>()
        ?.namePart
        .typeName
        .lexeme;
    final method =
        node.thisOrAncestorOfType<MethodDeclaration>()?.name.lexeme ??
        node.thisOrAncestorOfType<FunctionDeclaration>()?.name.lexeme;
    final field = node.thisOrAncestorOfType<VariableDeclaration>()?.name.lexeme;
    final ancestors = <String>[];
    for (AstNode? p = node.parent; p != null; p = p.parent) {
      if (p is NamedArgument &&
          !{
            'child',
            'children',
            'style',
            'decoration',
            'textStyle',
            'builder',
            'body',
            'padding',
          }.contains(p.name.lexeme)) {
        ancestors.add(p.name.lexeme);
      }
    }
    output.add({
      'path': path,
      'branch': node.parent is ConditionalExpression
          ? ((node.parent as ConditionalExpression).thenExpression == node
                ? 'then'
                : 'else')
          : '',
      'test': node.parent is ConditionalExpression
          ? (node.parent as ConditionalExpression).condition.toSource()
          : '',
      'offset': node.offset,
      'end': node.end,
      'type': type,
      'value': value,
      'role': role,
      'site': node.thisOrAncestorOfType<ArgumentList>() == null
          ? ''
          : called(node.thisOrAncestorOfType<ArgumentList>()!),
      'source': node.toSource(),
      'owner': cls ?? '',
      'method': method ?? '',
      'field': field ?? '',
      'args': ancestors,
    });
  }

  static const metricFiles = {
    'lico_radius.dart',
    'apple_control_metrics.dart',
    'lico_content_spacing.dart',
    'messaging_desktop_tokens.dart',
    'dashboard_desktop_tokens.dart',
    'desktop_desktop_tokens.dart',
    'desktop_mobile_tokens.dart',
    'dashboard_mobile_tokens.dart',
  };

  @override
  void visitVariableDeclaration(VariableDeclaration node) {
    final expr = node.initializer;
    final file = path.split('/').last;
    final name = node.name.lexeme;
    final metric = RegExp(
      r'(?:Width|Height|Spacing|Inset|Radius|Thickness|FontSize|Gap|Padding|Blur|StrokeWidth)$',
    ).hasMatch(name);
    if ((metricFiles.contains(file) ||
            (metric && node.parent?.parent is FieldDeclaration)) &&
        expr != null &&
        node.parent is VariableDeclarationList) {
      final decl = node.parent as VariableDeclarationList;
      final n = num.tryParse(expr.toSource());
      if (decl.isConst &&
          n != null &&
          ['int', 'double'].contains(decl.type?.toSource())) {
        final unit = decl.type?.toSource() == 'int'
            ? (name.contains('Alpha') ? 'byte' : 'integer')
            : n < 0
            ? 'offset'
            : 'px';
        add(expr, unit, n, name);
        return;
      }
    }
    if (file == 'lico_motion.dart' && expr != null) {
      if (expr.toSource().startsWith('Curves.')) {
        add(expr, 'curve', expr.toSource().split('.').last, name);
        return;
      }
      if (expr.toSource().startsWith('Cubic(')) {
        add(
          expr,
          'cubic',
          expr
              .toSource()
              .substring(6, expr.toSource().length - 1)
              .split(',')
              .map(num.parse)
              .toList(),
          name,
        );
        return;
      }
    }
    super.visitVariableDeclaration(node);
  }

  @override
  void visitArgumentList(ArgumentList node) {
    final call = called(node);
    final args = node.arguments;
    final target = node.parent!;
    if ((call == 'Color' || call == 'ui.Color') && args.length == 1) {
      final s = args.first.toSource();
      if (RegExp('^0[xX][A-Fa-f0-9]{8}\$').hasMatch(s)) {
        add(target, 'color', '#${s.substring(2).toUpperCase()}', 'color');
        return;
      }
    }
    if (call == 'Duration' && args.length == 1 && args.first is NamedArgument) {
      final arg = args.first as NamedArgument;
      final number = int.tryParse(arg.argumentExpression.toSource());
      final field =
          target.thisOrAncestorOfType<VariableDeclaration>()?.name.lexeme ?? '';
      final name =
          target.thisOrAncestorOfType<NamedArgument>()?.name.lexeme ?? '';
      final method =
          target.thisOrAncestorOfType<MethodDeclaration>()?.name.lexeme ?? '';
      if (number != null &&
          (path.endsWith('lico_motion.dart') ||
              name.toLowerCase().endsWith('duration') ||
              method == 'transitionDuration' ||
              field.toLowerCase().contains('animation') ||
              target.parent?.parent?.toSource().startsWith('context.motion(') ==
                  true)) {
        final factor = const {
          'milliseconds': 1000,
          'microseconds': 1,
          'seconds': 1000000,
        }[arg.name.lexeme];
        if (factor != null) add(target, 'us', number * factor, 'duration');
      }
      return;
    }
    if (spaces.contains(call) && args.isNotEmpty) {
      final sides = <String, num>{};
      for (final (i, a) in args.indexed) {
        final expr = a is NamedArgument ? a.argumentExpression : a;
        final n = num.tryParse(expr.toSource());
        if (n == null || !n.isFinite || n < 0) continue;
        final side = a is NamedArgument
            ? a.name.lexeme
            : call.endsWith('.all')
            ? 'all'
            : ['left', 'top', 'right', 'bottom'][i];
        sides[side] = n;
      }
      if (sides.length == args.length) {
        num edge(String side, String both) =>
            sides[side] ?? sides[both] ?? sides['all'] ?? 0;
        final directional = call.startsWith('EdgeInsetsDirectional');
        add(target, directional ? 'directional' : 'insets', [
          edge(
            directional && call.endsWith('only') ? 'start' : 'left',
            'horizontal',
          ),
          edge('top', 'vertical'),
          edge(
            directional && call.endsWith('only') ? 'end' : 'right',
            'horizontal',
          ),
          edge('bottom', 'vertical'),
        ], 'padding');
        return;
      }
    }
    for (final (i, arg) in args.indexed) {
      final expr = arg is NamedArgument ? arg.argumentExpression : arg;
      final role = arg is NamedArgument ? arg.name.lexeme : '';
      String? type = units[role];
      if (path.endsWith('lico_typography.dart') && call == 'style') {
        if (i == 0) type = 'sp';
        if (role == 'height') type = 'ratio';
      }
      if (call == 'Size' && args.length == 2) type = 'px';
      if (spaces.contains(call)) type = 'px';
      if (call == 'LayoutVisualTokens' &&
          role.isNotEmpty &&
          role != 'motionDuration') {
        type = {'density', 'typographyScale'}.contains(role) ? 'ratio' : 'px';
      }
      if (['width', 'height', 'size', 'dimension'].contains(role)) {
        type =
            role == 'height' &&
                (call == 'TextStyle' ||
                    call == 'style' ||
                    call.endsWith('.copyWith'))
            ? 'ratio'
            : 'px';
      }
      if (call.endsWith('Radius.circular')) type = 'px';
      if (call.endsWith('.withAlpha')) type = 'byte';
      if (call.endsWith('.withOpacity')) type = 'alpha';
      final attribute = role.isNotEmpty
          ? role
          : call == 'Size'
          ? (i == 0 ? 'width' : 'height')
          : spaces.contains(call)
          ? 'padding'
          : call.endsWith('Radius.circular')
          ? 'radius'
          : 'alpha';
      void inspect(AstNode value) {
        if (value is ConditionalExpression) {
          inspect(value.thenExpression);
          inspect(value.elseExpression);
          return;
        }
        if (role == 'fontWeight' &&
            RegExp(r'^FontWeight\.w[1-9]00$').hasMatch(value.toSource())) {
          add(value, 'weight', int.parse(value.toSource().substring(12)), role);
        }
        if (type == null) return;
        final n = num.tryParse(value.toSource());
        if (n == null ||
            !n.isFinite ||
            (n == 0 && type != 'alpha') ||
            (n < 0 && type != 'offset'))
          return;
        add(value, type, n, attribute);
      }

      inspect(expr);
    }
    super.visitArgumentList(node);
  }
}

/// Read only syntactic property accesses. No application or user data is loaded.
class DesignReads extends RecursiveAstVisitor<void> {
  DesignReads(this.path, this.lines, this.out);
  final String path;
  final LineInfo lines;
  final List<Map<String, Object>> out;

  @override
  void visitClassDeclaration(ClassDeclaration node) {
    final base = node.extendsClause?.superclass.name.lexeme;
    if (base != null && !base.startsWith('_')) {
      out.add({'component': node.namePart.typeName.lexeme, 'base': base});
    }
    super.visitClassDeclaration(node);
  }

  void record(AstNode node, String target, String name) {
    if (!target.startsWith('Ds') &&
        !target.endsWith('designStyles') &&
        target != 'styles' &&
        !const {
          'LicoMotion',
          'LicoRadius',
          'LicoContentSpacing',
          'MessagingDesktopMetrics',
          'AppleControlMetrics',
        }.contains(target))
      return;
    final owner =
        node
            .thisOrAncestorOfType<ClassDeclaration>()
            ?.namePart
            .typeName
            .lexeme ??
        node.thisOrAncestorOfType<FunctionDeclaration>()?.name.lexeme ??
        '';
    out.add({
      'symbol': target == 'styles' || target.endsWith('designStyles')
          ? 'designStyles.$name'
          : '$target.$name',
      'component': owner,
      'file': path,
      'line': lines.getLocation(node.offset).lineNumber,
    });
  }

  @override
  void visitPrefixedIdentifier(PrefixedIdentifier node) {
    record(node, node.prefix.name, node.identifier.name);
    super.visitPrefixedIdentifier(node);
  }

  @override
  void visitPropertyAccess(PropertyAccess node) {
    record(node, node.target?.toSource() ?? '', node.propertyName.name);
    super.visitPropertyAccess(node);
  }
}

void main(List<String> args) {
  final root = Directory.fromUri(
    Platform.script.resolve('../../../apps/desktop/lib/src/frontend/'),
  );
  final rows = <Map<String, Object>>[];
  for (final file
      in root
          .listSync(recursive: true, followLinks: false)
          .whereType<File>()
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path))) {
    if (!file.path.endsWith('.dart') || file.path.endsWith('.g.dart')) continue;
    final source = file.readAsStringSync();
    final unit = parseString(
      content: source,
      path: file.path,
      throwIfDiagnostics: false,
    );
    if (unit.errors.isNotEmpty)
      throw FormatException('Cannot parse ${file.path}: ${unit.errors.first}');
    final path =
        'lib/src/frontend/${file.path.substring(root.path.length).replaceAll('\\', '/').replaceFirst(RegExp(r'^/'), '')}';
    if (args.contains('--bindings')) {
      unit.unit.accept(DesignReads(path, unit.lineInfo, rows));
    } else {
      unit.unit.accept(VisualArguments(path, source, rows));
    }
  }
  if (args.contains('--check') && rows.isNotEmpty) exitCode = 1;
  if (args.contains('--json') || args.contains('--bindings')) {
    stdout.writeln(jsonEncode(rows));
  } else {
    for (final row in rows) {
      stdout.writeln(
        '${row["path"]} ${row["owner"]}.${row["method"]} ${row["role"]} = ${row["source"]}',
      );
    }
    stdout.writeln('${rows.length} visual literal candidates.');
  }
}
