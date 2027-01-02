import 'package:licoup/src/frontend/l10n/lico_strings_base.dart';
import 'package:licoup/src/frontend/l10n/lico_strings_labels.dart';

/// Deterministic translation for canonical Chinese progress/summary strings
/// emitted by `Lico-CLI` and persisted room/thread summaries, ensuring pure
/// English UI when [LicoStrings.isChinese] is false and pure Chinese UI when
/// true.
extension LicoStringsRuntimeProgress on LicoStrings {
  static final RegExp _trailingDots = RegExp(r'(?:\.{3}|…)+$');
  static final RegExp _zhImageCount = RegExp(r'(\d+)\s*张图片');
  static final RegExp _enImageCount = RegExp(
    r'(\d+)\s*photos?\b',
    caseSensitive: false,
  );

  static const Map<String, ({String zh, String en})> _exactProgressMap = {
    '正在思考与分析': (zh: '正在思考与分析…', en: 'Thinking and analyzing…'),
    '正在思考与处理': (zh: '正在思考与处理…', en: 'Thinking and processing…'),
    '正在规划执行步骤': (zh: '正在规划执行步骤…', en: 'Planning execution steps…'),
    '正在调用工具': (zh: '正在调用工具…', en: 'Calling tools…'),
    '正在生成回复': (zh: '正在生成回复…', en: 'Generating response…'),
    '正在准备执行环境': (zh: '正在准备执行环境…', en: 'Preparing execution environment…'),
    '工具执行完成，继续分析': (
      zh: '工具执行完成，继续分析…',
      en: 'Tool finished, continuing analysis…',
    ),
    '正在输出回复': (zh: '正在输出回复…', en: 'Streaming response…'),
    '已接收消息，正在启动': (zh: '已接收消息，正在启动…', en: 'Message received, starting…'),
    '已收到消息，正在启动': (zh: '已收到消息，正在启动…', en: 'Message received, starting…'),
    '正在初始化会话与加载上下文': (
      zh: '正在初始化会话与加载上下文…',
      en: 'Initializing session and loading context…',
    ),
    '执行终端命令': (zh: '执行终端命令', en: 'Running terminal command'),
    '读取文件': (zh: '读取文件', en: 'Reading file'),
    '修改文件': (zh: '修改文件', en: 'Editing file'),
    '检索网络资料': (zh: '检索网络资料', en: 'Searching the web'),
    '检索代码': (zh: '检索代码', en: 'Searching code'),
    '派发 Prism 并行专员': (zh: '派发并行专员', en: 'Dispatching parallel specialist'),
    '派发并行专员': (zh: '派发并行专员', en: 'Dispatching parallel specialist'),
    '等待 Prism 专员汇总进展': (zh: '等待专员汇总进展', en: 'Waiting for specialist updates'),
    '等待专员汇总进展': (zh: '等待专员汇总进展', en: 'Waiting for specialist updates'),
    '检查 Prism 任务状态': (zh: '检查并行任务状态', en: 'Checking parallel task status'),
    '检查并行任务状态': (zh: '检查并行任务状态', en: 'Checking parallel task status'),
    '检查后台任务进展': (zh: '检查后台任务进展', en: 'Checking background task progress'),
    '设定后台进展检查': (zh: '设定后台进展检查', en: 'Scheduling background progress check'),
    '收到插话引导': (zh: '收到插话引导', en: 'Steering guidance received'),
  };

  /// Ordered longest-prefix-first so `执行命令` matches before `执行`, and
  /// `调用工具` matches before `调用`.
  static const List<({String prefix, String zh, String en})> _prefixProgress = [
    (
      prefix: '派发 Prism 并行专员',
      zh: '派发并行专员',
      en: 'Dispatching parallel specialist',
    ),
    (
      prefix: '等待 Prism 专员汇总进展',
      zh: '等待专员汇总进展',
      en: 'Waiting for specialist updates',
    ),
    (
      prefix: '检查 Prism 任务状态',
      zh: '检查并行任务状态',
      en: 'Checking parallel task status',
    ),
    (prefix: '协同子智能体', zh: '协同子智能体', en: 'Coordinating specialist'),
    (prefix: '等待进展检查', zh: '等待进展检查', en: 'Waiting for progress check'),
    (prefix: '收到插话引导', zh: '收到插话引导', en: 'Steering guidance received'),
    (prefix: '执行命令', zh: '执行命令', en: 'Running command'),
    (prefix: '调用工具', zh: '调用工具', en: 'Calling tool'),
    (prefix: '读取', zh: '读取', en: 'Reading'),
    (prefix: '修改', zh: '修改', en: 'Editing'),
    (prefix: '编辑', zh: '编辑', en: 'Editing'),
    (prefix: '写入', zh: '写入', en: 'Writing'),
    (prefix: '执行', zh: '执行', en: 'Running'),
    (prefix: '检索', zh: '检索', en: 'Searching'),
    (prefix: '规划', zh: '规划', en: 'Planning'),
    (prefix: '调用', zh: '调用', en: 'Calling'),
  ];

  /// Localizes canonical CLI runtime progress phrases, prefixed tool summaries,
  /// and attachment-count placeholders (`N 张图片`). Freeform model prose that
  /// is not a canonical status string passes through unchanged.
  String localizeRuntimeProgressText(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';

    final key = trimmed.replaceAll(_trailingDots, '').trim();
    final exact = _exactProgressMap[key];
    if (exact != null) {
      return isChinese ? exact.zh : exact.en;
    }

    for (final entry in _prefixProgress) {
      if (!trimmed.startsWith(entry.prefix)) continue;
      final rest = trimmed.substring(entry.prefix.length);
      if (rest.isEmpty) {
        return isChinese ? entry.zh : entry.en;
      }
      final sepMatch = RegExp(r'^(\s*·\s*|\s*[:：]\s*|\s+)(.*)$')
          .firstMatch(rest);
      if (sepMatch == null) continue;
      final rawSep = sepMatch.group(1)!;
      final detail = _localizeInlineTokens(sepMatch.group(2)!.trim());
      final label = isChinese ? entry.zh : entry.en;
      if (detail.isEmpty) return label;
      final sep = rawSep.contains('·')
          ? ' · '
          : (rawSep.contains(':') || rawSep.contains('：'))
          ? (isChinese ? '：' : ': ')
          : ' ';
      return '$label$sep$detail';
    }

    return _localizeInlineTokens(trimmed);
  }

  /// Localizes persisted/projected conversation list subtitles such as
  /// `'Prism 动态房间'` or image placeholders.
  String localizeConversationSubtitle(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed == 'Prism 动态房间' ||
        trimmed.toLowerCase() == 'prism dynamic room') {
      return dynamicRoomSidebarSubtitle;
    }
    return localizeRuntimeProgressText(trimmed);
  }

  String _localizeInlineTokens(String text) {
    if (!isChinese) {
      return text.replaceAllMapped(_zhImageCount, (match) {
        final count = int.tryParse(match.group(1) ?? '') ?? 0;
        return count == 1 ? '1 photo' : '$count photos';
      });
    }
    return text.replaceAllMapped(_enImageCount, (match) {
      final count = int.tryParse(match.group(1) ?? '') ?? 0;
      return '$count 张图片';
    });
  }
}
