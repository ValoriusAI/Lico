import 'dart:async';
import 'dart:convert';

import 'fixture_data.dart';

/// Dev-only Prism room (`--dart-define=FIXTURE_PRISM=true`): one specialist
/// waits for the user's permission and another has a request settled by the
/// Assistant a moment later, so both can be reviewed as they happen.
const fixturePrismEnabled = bool.fromEnvironment('FIXTURE_PRISM');

final fixturePrismRoom = FixturePrismRoom();

final class FixturePrismRoom {
  static const claudeRunId = 'fixture-run-claude';
  static const kimiRunId = 'fixture-run-kimi';
  static const codexRunId = 'fixture-run-codex';
  static const opencodeRunId = 'fixture-run-opencode';

  static const _asking = codexRunId;
  static const _delegated = opencodeRunId;

  final int _started = DateTime.now().millisecondsSinceEpoch;
  int _sequence = 1;
  Completer<void> _changed = Completer();
  final List<Map<String, dynamic>> _decisions = [];
  final List<Map<String, dynamic>> _progressEvents = [];
  final Set<String> _cancelled = {};
  bool _waiting = true;
  bool _scheduled = false;

  /// The specialist tasks as the room's history shows them, rooted in the
  /// demo's M2 Thread so they stay grouped with their specialist replies.
  static List<Map<String, dynamic>> history(int after) => [
    for (final (index, run, agent, name) in [
      (1, claudeRunId, 'claude-code', 'Claude Code'),
      (2, kimiRunId, 'kimi-code', 'Kimi Code'),
      (3, _asking, 'codex', 'Codex'),
      (4, _delegated, 'opencode', 'OpenCode'),
    ])
      {
        'id': 'ev-prism-$index',
        'conversationId': fixtureGroupId,
        'sequence': after + index,
        'authorMembershipId': agentMembershipId('antigravity'),
        'kind': 'availability',
        'correlationId': run,
        'threadRootEventId': fixtureThreadRootEventId,
        'createdAtUnixMs': DateTime.now().millisecondsSinceEpoch,
        'finalized': true,
        'parts': [
          {
            'id': 'ev-prism-$index-p1',
            'eventId': 'ev-prism-$index',
            'ordinal': 0,
            'kind': 'metadata',
            'content': jsonEncode({
              'kind': 'dynamic-room.summon',
              'summonId': run,
              'runId': run,
              'agentId': agent,
              'membershipId': agentMembershipId(agent),
              'displayName': name,
              'posture': 'workcard',
            }),
            'createdAtUnixMs': DateTime.now().millisecondsSinceEpoch,
          },
        ],
      },
  ];

  Map<String, dynamic> _run(
    String id,
    String agent, {
    required String displayName,
    required String model,
    required String reasoningEffort,
    required String delegatedPrompt,
    required String baseState,
    required String lastProgressKind,
    required String lastProgressSummary,
    required List<String> commentaryLog,
    required bool includePendingApprovals,
  }) {
    final waiting =
        includePendingApprovals &&
        id == _asking &&
        _waiting &&
        !_cancelled.contains(id);
    final state = _cancelled.contains(id)
        ? 'cancelled'
        : waiting
        ? 'waiting-approval'
        : baseState;
    return {
      'runId': id,
      'seatId': agentMembershipId(agent),
      'agentId': agent,
      'displayName': displayName,
      'delegatedPrompt': delegatedPrompt,
      'sourceEventIds': const [fixtureThreadRootEventId],
      'threadRootEventId': fixtureThreadRootEventId,
      'state': state,
      'posture': 'workcard',
      'mode': 'async',
      'model': model,
      'reasoningEffort': reasoningEffort,
      'createdAtUnixMs': _started,
      'updatedAtUnixMs': DateTime.now().millisecondsSinceEpoch,
      'progressEventsCount': _sequence + commentaryLog.length,
      'lastProgressKind': waiting ? 'approval_pending' : lastProgressKind,
      'lastProgressSummary': waiting
          ? 'Run the desktop tests'
          : lastProgressSummary,
      'latestCommentary': commentaryLog.last,
      'commentaryLog': commentaryLog,
      if (waiting)
        'pendingApprovals': [
          {
            'event': 'agent.approval.needed',
            'sessionId': 'fixture-session-codex',
            'turnId': 'fixture-turn-codex',
            'payload': {
              'agentId': agent,
              'adapterCallbackTokenRef': 'fixture-codex-callback',
              'approvalId': 'fixture-codex-approval',
              'displaySummary': '运行 npm run client:test 确认改动没有影响其他页面',
              'requestedTools': ['run_command'],
            },
          },
        ],
      if (id == _delegated) 'approvalDecisions': _decisions,
    };
  }

  Map<String, dynamic> list({bool includePendingApprovals = true}) {
    final runs = [
      _run(
        claudeRunId,
        'claude-code',
        displayName: 'Claude Code',
        model: 'claude-sonnet-4-6',
        reasoningEffort: 'high',
        delegatedPrompt: '核对暗色玻璃审批卡的纯黑蒙底通透度与滚动亮白文字对比度',
        baseState: 'completed',
        lastProgressKind: 'command_execution',
        lastProgressSummary: '执行 flutter test test/prompt_surface_test.dart',
        commentaryLog: const [
          '读取 primitives.json',
          '读取 lico_prompt_bubble.dart',
          '修改 primitives.json',
          '执行 flutter test test/prompt_surface_test.dart',
        ],
        includePendingApprovals: includePendingApprovals,
      ),
      _run(
        kimiRunId,
        'kimi-code',
        displayName: 'Kimi Code',
        model: 'kimi-k2.5',
        reasoningEffort: 'medium',
        delegatedPrompt: '验证各 Agent Logo 自动提取呼吸环主色算法与辨识度',
        baseState: 'running',
        lastProgressKind: 'file_change',
        lastProgressSummary: '修改 header_stage_bar.dart',
        commentaryLog: const [
          '规划：验证全员 Agent Logo 主色提取分布',
          '读取 agent_avatar_color.dart',
          '执行 dart test test/agent_avatar_color_test.dart',
          '修改 header_stage_bar.dart',
        ],
        includePendingApprovals: includePendingApprovals,
      ),
      _run(
        codexRunId,
        'codex',
        displayName: 'Codex',
        model: 'gpt-5.4',
        reasoningEffort: 'high',
        delegatedPrompt: '落地桌面端布局 token 收口并跑通客户端测试',
        baseState: 'running',
        lastProgressKind: 'command_execution',
        lastProgressSummary: '执行 npm run client:test',
        commentaryLog: const [
          '规划：校验讨论串两层扁平归属与布局收口',
          '读取 prism_live_run.dart',
          '修改 lico_glass_dialog.dart',
          '修改 schema.rs',
          '执行 npm run client:test',
        ],
        includePendingApprovals: includePendingApprovals,
      ),
      _run(
        opencodeRunId,
        'opencode',
        displayName: 'OpenCode',
        model: 'gemini-3-pro',
        reasoningEffort: 'medium',
        delegatedPrompt: '交叉比对深浅色外观预设与 Agent Hub 卡片一致性',
        baseState: 'running',
        lastProgressKind: 'command_execution',
        lastProgressSummary: '执行 npm run design:check',
        commentaryLog: const [
          '读取 starlit-gold.json',
          '读取 taro-waffle.json',
          '规划：比对深浅外观预设与 Agent Hub 材质层级',
          '执行 npm run design:check',
        ],
        includePendingApprovals: includePendingApprovals,
      ),
    ];
    final activeCount = runs.where((run) {
      final state = '${run['state']}';
      return state != 'completed' && state != 'cancelled';
    }).length;
    return {
      'ok': true,
      'conversationId': fixtureGroupId,
      'latestEventSeq': 0,
      'latestProgressSeq': _sequence,
      'activeCount': activeCount,
      'runs': runs,
    };
  }

  Future<Map<String, dynamic>> wait(Map<String, dynamic> params) async {
    if (!_scheduled) {
      _scheduled = true;
      Timer(const Duration(seconds: 6), _settleByAssistant);
    }
    final since = (params['sinceProgressSeq'] as num?)?.toInt() ?? 0;
    if (since >= _sequence) {
      await Future.any([
        _changed.future,
        Future<void>.delayed(
          Duration(
            milliseconds: (params['timeoutMs'] as num?)?.toInt() ?? 2500,
          ),
        ),
      ]);
    }
    return {
      ...list(),
      'wakeReason': since < _sequence ? 'progress' : 'timeout',
      'stalledRunIds': const <String>[],
      'progressEvents': [
        for (final event in _progressEvents)
          if (((event['progressSeq'] as num?)?.toInt() ?? 0) > since) event,
      ],
    };
  }

  void _settleByAssistant() {
    final now = DateTime.now().millisecondsSinceEpoch;
    final decision = {
      'approvalId': 'fixture-opencode-approval',
      'outcome': 'allowed',
      'by': 'assistant',
      'risk': 'low',
      'summary': '读取 assets/appearance-presets 里的两份主题配置',
      'requestedTools': ['read'],
      'reason': '要核对两份主题的颜色是否一致，必须先看到原文件。',
      'feasibility': '只读两份 JSON，几秒内完成；结果不对可以随时让它重看，不会留下改动。',
      'requestedAtUnixMs': now - 2100,
      'decidedAtUnixMs': now,
    };
    _decisions.add(decision);
    _recordProgress(
      runId: _delegated,
      agentId: 'opencode',
      model: 'gemini-3-pro',
      kind: 'tool: read',
      state: 'running',
      summary: '读取 taro-waffle.json',
      timestampUnixMs: now,
      decision: decision,
    );
  }

  Map<String, dynamic> steer() {
    _waiting = false;
    _recordProgress(
      runId: _asking,
      agentId: 'codex',
      model: 'gpt-5.4',
      kind: 'command_execution',
      state: 'running',
      summary: '执行 npm run client:test',
      timestampUnixMs: DateTime.now().millisecondsSinceEpoch,
    );
    return const {'ok': true};
  }

  Map<String, dynamic> cancel(Map<String, dynamic> params) {
    _cancelled.add('${params['runId']}');
    _advance();
    return {'ok': true, 'runId': params['runId'], 'cancelled': true};
  }

  void _recordProgress({
    required String runId,
    required String agentId,
    required String model,
    required String kind,
    required String state,
    required String summary,
    required int timestampUnixMs,
    Map<String, dynamic>? decision,
  }) {
    _sequence += 1;
    _progressEvents.add({
      'progressSeq': _sequence,
      'conversationId': fixtureGroupId,
      'runId': runId,
      'agentId': agentId,
      'model': model,
      'kind': kind,
      'state': state,
      'summary': summary,
      'timestampUnixMs': timestampUnixMs,
      'decision': ?decision,
    });
    _changed.complete();
    _changed = Completer();
  }

  void _advance() {
    _sequence += 1;
    _changed.complete();
    _changed = Completer();
  }
}
