import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

import 'package:licoup/src/contracts/collaboration_run_models.dart';
import 'package:licoup/src/frontend/l10n/lico_strings.dart';
import 'package:licoup/src/frontend/l10n/lico_strings_prism_approvals.dart';

void main() {
  final cjk = RegExp(r'[\u4e00-\u9fff]');
  final en = LicoStrings.forLocale(const Locale('en'));
  final zh = LicoStrings.forLocale(const Locale('zh'));

  group('English UI purity (zero CJK leaks)', () {
    test('English LicoStrings getters and formatters contain zero CJK', () {
      final samples = <String>[
        en.appTitle,
        en.openSettings,
        en.agents,
        en.widgets,
        en.add,
        en.addAgent,
        en.agentConfiguration,
        en.defaultPolicy,
        en.monitoringCharts,
        en.openMonitoring,
        en.tokenUsage,
        en.tokenConsumption,
        en.totalTokens,
        en.refreshUsage,
        en.agentBadge,
        en.assistantBadge,
        en.subagentBadge,
        en.mainAgentBadge,
        en.memberTagAssistant,
        en.memberTagAgent,
        en.assistantActiveTooltip,
        en.assistantPausedTooltip,
        en.configureAssistantTooltip,
        en.assistantProfileTitle,
        en.assistantPausedStatus,
        en.assistantNeedsConfigurationStatus,
        en.assistantWorkingAloneStatus,
        en.assistantCoordinatingStatus(1),
        en.assistantCoordinatingStatus(3),
        en.prismStrategyTooltip,
        en.dynamicRoomSidebarSubtitle,
        en.dynamicRoomAssistantReadySubtitle,
        en.dynamicRoomActiveStage(2),
        en.dynamicRoomRecentCast(3),
        en.dynamicRoomSummonedSpeech('Codex'),
        en.dynamicRoomSummonedWorkcard('Codex'),
        en.dynamicRoomSpecialist,
        en.dynamicRoomWorkcard,
        en.prismOverview,
        en.prismUsage(4, '1.2k', '300', '500'),
        en.composerSteer,
        en.composerSteerTooltip,
        en.composerQueue,
        en.composerQueueTooltip,
        en.composerQueuedCount(2),
        en.composerQueueSteerNow,
        en.composerQueueEdit,
        en.composerQueueCancel,
        en.prismFollowUpRun,
        en.hideAgentWorkcards,
        en.showAgentWorkcards,
        en.threadReplyCount(2),
        en.threadNoticeRepliedPrefix,
        en.threadNoticeView,
        en.threadReplyPhotosCount(3),
        en.fastModeLabel,
        en.agentModeLabel,
        en.planModeLabel,
        en.agentHubLatest,
        en.nightlyChannel,
        en.arcDesktop,
        en.llmGatewayStarted,
        en.llmGatewayStartFailed,
        en.llmGatewayStopped,
        en.llmGatewayStopFailed,
        en.llmGatewayNotReadyWaitingForAuthorization,
        en.llmGatewayKeysLoadedStartToApply,
        en.llmGatewayKeysLoadedWaitingForService,
        en.llmGatewayLaunchAtLoginHint,
        en.startupAutostartHint,
        en.startupGatewayHint,
        en.selectGroupConversationAgents,
        en.groupConversationNeedsAgent,
        en.appearanceForAgents,
        en.appearanceForAgentsHint,
        en.selectionFactsEmpty,
        en.selectionPolicyEvaluatorLabel,
        en.collaborationCaptionProposal(2),
        en.collaborationAssistantApproved,
        en.collaborationStackHead,
        en.collaborationPhaseAgents(2),
        en.collaborationProposalBanner(2, 'Need verification'),
        en.collaborationAskRevise,
        en.collaborationReviseHint,
        en.collaborationRevisionAuthor(CollaborationRevisionAuthor.assistant),
        en.collaborationEscalatedTitle,
        en.collaborationAssistantNote('Check diff'),
        en.collaborationAssistantApprovedReason('Low risk'),
        en.collaborationGateReviewAssistant,
        en.prismDecisionLowRisk,
        en.prismDecisionCount(2),
        en.prismDecisionShow,
        en.prismDecisionHide,
        en.prismDecisionStop,
        en.prismDecisionStopNote,
        en.prismDecisionSettledNote,
        for (final effort in const [
          '',
          'minimal',
          'low',
          'medium',
          'high',
          'xhigh',
          'extra_high',
          'max',
          'ultra',
          'none',
          'off',
          'enabled',
          'disabled',
        ]) ...[
          en.reasoningEffortOptionLabel(effort, effort),
          en.dynamicRoomReasoningEffortLabel(effort),
        ],
        for (final mode in const [
          'default',
          'plan',
          'acceptEdits',
          'bypassPermissions',
          'read-only',
          'workspace-write',
          'danger-full-access',
          'normal',
          'smart',
          'dangerous',
          'autonomous',
          'low',
          'medium',
          'high',
        ])
          en.permissionModeOptionLabel(mode, mode),
      ];

      for (final value in samples) {
        expect(
          cjk.hasMatch(value),
          isFalse,
          reason: 'English string leaked CJK characters: "$value"',
        );
      }
    });

    test('canonical CLI runtime progress phrases, prefixes, subtitles, and image counts render in pure English', () {
      const canonicalCases = <String, String>{
        '正在思考与分析...': 'Thinking and analyzing…',
        '正在思考与处理...': 'Thinking and processing…',
        '正在规划执行步骤...': 'Planning execution steps…',
        '正在调用工具...': 'Calling tools…',
        '正在生成回复...': 'Generating response…',
        '正在准备执行环境...': 'Preparing execution environment…',
        '工具执行完成，继续分析...': 'Tool finished, continuing analysis…',
        '正在输出回复...': 'Streaming response…',
        '已接收消息，正在启动...': 'Message received, starting…',
        '已收到消息，正在启动…': 'Message received, starting…',
        '正在初始化会话与加载上下文...': 'Initializing session and loading context…',
        '执行终端命令': 'Running terminal command',
        '读取文件': 'Reading file',
        '修改文件': 'Editing file',
        '检索网络资料': 'Searching the web',
        '检索代码': 'Searching code',
        '派发 Prism 并行专员': 'Dispatching parallel specialist',
        '等待 Prism 专员汇总进展': 'Waiting for specialist updates',
        '检查 Prism 任务状态': 'Checking parallel task status',
        '检查后台任务进展': 'Checking background task progress',
        '设定后台进展检查': 'Scheduling background progress check',
        '收到插话引导': 'Steering guidance received',
        '读取 · lib/main.dart': 'Reading · lib/main.dart',
        '读取 lib/main.dart': 'Reading lib/main.dart',
        '修改 · pane.dart': 'Editing · pane.dart',
        '编辑 pane.dart': 'Editing pane.dart',
        '写入 config.json': 'Writing config.json',
        '执行 · cargo test': 'Running · cargo test',
        '执行命令 · flutter test': 'Running command · flutter test',
        '检索 · localizeRuntimeProgressText':
            'Searching · localizeRuntimeProgressText',
        '规划 · Phase 2': 'Planning · Phase 2',
        '调用工具 · read_file': 'Calling tool · read_file',
        '调用 search_web': 'Calling search_web',
        '协同子智能体 · Codex': 'Coordinating specialist · Codex',
        '等待进展检查 · run-1': 'Waiting for progress check · run-1',
        '收到插话引导 · Focus on tests':
            'Steering guidance received · Focus on tests',
        '1 张图片': '1 photo',
        '[3 张图片]': '[3 photos]',
      };

      for (final entry in canonicalCases.entries) {
        final actual = en.localizeRuntimeProgressText(entry.key);
        expect(actual, entry.value, reason: 'Input: ${entry.key}');
        expect(
          cjk.hasMatch(actual),
          isFalse,
          reason: 'English progress output leaked CJK: "$actual"',
        );
      }

      expect(
        en.localizeConversationSubtitle('Prism 动态房间'),
        'Dynamic collaboration room',
      );
      expect(
        cjk.hasMatch(en.localizeConversationSubtitle('Prism 动态房间')),
        isFalse,
      );
      expect(en.localizeConversationSubtitle('[2 张图片]'), '[2 photos]');
    });
  });

  group('Chinese UI purity (idiomatic vocabulary, no English UI leaks)', () {
    test('role badges, effort chips, and room labels are pure Chinese', () {
      expect(zh.assistantBadge, '助手');
      expect(zh.subagentBadge, '专员');
      expect(zh.agentBadge, '智能体');
      expect(zh.mainAgentBadge, '主智能体');
      expect(zh.memberTagAssistant, '助手');
      expect(zh.memberTagAgent, '智能体');
      expect(zh.fastModeLabel, '极速');
      expect(zh.agentModeLabel, '智能体');
      expect(zh.planModeLabel, '规划');
      expect(zh.agentHubLatest, '最新');
      expect(zh.totalTokens, '总计');

      expect(zh.reasoningEffortOptionLabel('', ''), '自动');
      expect(zh.reasoningEffortOptionLabel('minimal', 'minimal'), '极简');
      expect(zh.reasoningEffortOptionLabel('low', 'low'), '低');
      expect(zh.reasoningEffortOptionLabel('medium', 'medium'), '中');
      expect(zh.reasoningEffortOptionLabel('high', 'high'), '高');
      expect(zh.reasoningEffortOptionLabel('xhigh', 'xhigh'), '极高');
      expect(zh.reasoningEffortOptionLabel('max', 'max'), '最高');

      expect(en.reasoningEffortOptionLabel('', ''), 'Auto');
      expect(en.reasoningEffortOptionLabel('minimal', 'minimal'), 'Minimal');
      expect(en.reasoningEffortOptionLabel('low', 'low'), 'Low');
      expect(en.reasoningEffortOptionLabel('medium', 'medium'), 'Medium');
      expect(en.reasoningEffortOptionLabel('high', 'high'), 'High');
      expect(en.reasoningEffortOptionLabel('xhigh', 'xhigh'), 'Extra High');
      expect(en.reasoningEffortOptionLabel('max', 'max'), 'Max');

      expect(zh.dynamicRoomReasoningEffortLabel('minimal'), '极简');
      expect(zh.dynamicRoomReasoningEffortLabel('low'), '低');
      expect(zh.dynamicRoomReasoningEffortLabel('medium'), '中');
      expect(zh.dynamicRoomReasoningEffortLabel('high'), '高');
      expect(zh.dynamicRoomReasoningEffortLabel('xhigh'), '极高');

      expect(zh.assistantCoordinatingStatus(2), '你的助手正在协调 2 位专员');
      expect(zh.dynamicRoomSidebarSubtitle, '动态协作空间');
      expect(zh.prismStrategyTooltip, '棱镜编排策略');
      expect(
        zh.prismUsage(4, '1.2k', '300', '500'),
        '已加载 4 · 上下文入 1.2k / 出 300 · 缓存读取 500',
      );
      expect(zh.permissionModeOptionLabel('low', 'low'), '低自主');
      expect(zh.permissionModeOptionLabel('medium', 'medium'), '中自主');
      expect(zh.permissionModeOptionLabel('high', 'high'), '高自主');
      expect(zh.localizeRuntimeProgressText('派发 Prism 并行专员'), '派发并行专员');
      expect(
        zh.localizeRuntimeProgressText('检查 Prism 任务状态 · r1'),
        '检查并行任务状态 · r1',
      );
      expect(zh.localizeConversationSubtitle('Prism 动态房间'), '动态协作空间');
    });

    test('audited Chinese getters contain no leaked English UI jargon', () {
      final forbidden = RegExp(
        r'\b(ASSISTANT|SUBAGENT|Subagents?|Agent|Lead|Token|Tokens|Gateway|Prompt|Fast|Low|Medium|High|XHigh|Auto|Nightly|Plan)\b',
      );
      final zhSamples = <String>[
        zh.openMonitoring,
        zh.tokenUsage,
        zh.tokenConsumption,
        zh.totalTokens,
        zh.tokenUsageWindow,
        zh.dailyTokenUsage('2026-07-01'),
        zh.agentBadge,
        zh.assistantBadge,
        zh.subagentBadge,
        zh.mainAgentBadge,
        zh.memberTagAgent,
        zh.assistantActiveTooltip,
        zh.assistantPausedTooltip,
        zh.configureAssistantTooltip,
        zh.assistantProfileTitle,
        zh.assistantCoordinatingStatus(3),
        zh.prismStrategyTooltip,
        zh.dynamicRoomSidebarSubtitle,
        zh.prismUsage(2, '100', '50', '20'),
        zh.agentProfileContextWindow,
        zh.agentProfileContextWindowHint,
        zh.runtimeUpdateTitle,
        zh.selectGroupConversationAgents,
        zh.groupConversationNeedsAgent,
        zh.fastModeLabel,
        zh.agentModeLabel,
        zh.planModeLabel,
        zh.llmGatewayStarted,
        zh.llmGatewayStartFailed,
        zh.llmGatewayStopped,
        zh.llmGatewayStopFailed,
        zh.llmGatewayNotReadyWaitingForAuthorization,
        zh.llmGatewayKeysLoadedStartToApply,
        zh.llmGatewayKeysLoadedWaitingForService,
        zh.llmGatewayLaunchAtLoginHint,
        zh.llmGatewayLaunchAtLoginUnsupported,
        zh.startupAutostartHint,
        zh.startupGatewayHint,
        zh.appearanceForAgents,
        zh.appearanceForAgentsHint,
        zh.selectionFactsEmpty,
        zh.selectionPolicyEvaluatorLabel,
        zh.nightlyChannel,
        zh.collaborationCaptionProposal(2),
        zh.collaborationAssistantApproved,
        zh.collaborationStackHead,
        zh.collaborationPhaseAgents(2),
        zh.collaborationProposalBanner(2, ''),
        zh.collaborationAskRevise,
        zh.collaborationReviseHint,
        zh.collaborationRevisionAuthor(CollaborationRevisionAuthor.assistant),
        zh.collaborationEscalatedTitle,
        zh.collaborationAssistantNote('已检查'),
        zh.collaborationAssistantApprovedReason('低风险'),
        zh.collaborationGateReviewAssistant,
      ];

      for (final value in zhSamples) {
        expect(
          forbidden.hasMatch(value),
          isFalse,
          reason: 'Chinese string leaked English UI term: "$value"',
        );
      }
    });
  });
}
