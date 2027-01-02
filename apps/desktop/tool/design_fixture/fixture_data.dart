/// Synthetic presentation data for the design-alignment fixture.
///
/// Every value is fabricated for visual comparison against the approved
/// interactive design lab; nothing here is a real user, agent or transcript.
library;

import 'dart:convert';
import 'dart:io';

import 'package:licoup/src/contracts/target_candidate.dart';

import 'fixture_preview_png.dart';
import 'fixture_prism.dart';

var _fixtureSeq = 0;

String _synth(String label) => '$label-${_fixtureSeq++}';

/// Design-bench home under the OS temp dir (no machine-absolute literal).
String get fixtureHome => '${Directory.systemTemp.path}/licoup-design-home';
const String fixtureGroupId = 'lico-group-default';
const int _now = 1792000000000;

/// The demo roster: the resident assistant plus the five installed agents.
const List<({String id, String label})> fixtureAgents = [
  (id: 'antigravity', label: 'Antigravity'),
  (id: 'claude-code', label: 'Claude Code'),
  (id: 'codex', label: 'Codex'),
  (id: 'pi', label: 'Pi'),
  (id: 'kimi-code', label: 'Kimi Code'),
  (id: 'opencode', label: 'OpenCode'),
];

/// `agent-hub catalog` result: the roster installed plus two uninstalled
/// products so Agent Hub renders real tiles in the bench.
Map<String, dynamic> fixtureAgentHubCatalog() => {
  'ok': true,
  'scanGeneration': 1,
  'cards': [
    for (final agent in fixtureAgents)
      {
        'id': agent.id,
        'label': agent.label,
        'adaptation': 'deep',
        'present': true,
        'ownership': 'licoup',
        'lifecycle': 'installed',
        'primaryAction': 'open',
        'installable': true,
        'selectedChannelKind': 'cli',
        'channelKind': 'cli',
        'summary': 'Design-fixture ${agent.label} integration.',
        'homepage': 'https://licoup.example/agents/${agent.id}',
        'installedVersion': '1.4.0',
        'latestVersion': '1.4.0',
        'updateAvailable': false,
        'version': '1.4.0',
        'installKinds': const ['cli'],
        'installChannels': const [
          {
            'id': 'cli',
            'kind': 'cli',
            'versionPolicy': 'latest',
            'officialSource': 'fixture',
          },
        ],
      },
    {
      'id': 'gemini-cli',
      'label': 'Gemini CLI',
      'adaptation': 'partial',
      'present': false,
      'ownership': 'none',
      'lifecycle': 'absent',
      'primaryAction': 'install',
      'installable': true,
      'selectedChannelKind': '',
      'channelKind': 'cli',
      'summary': 'Google Gemini command-line agent.',
      'homepage': 'https://licoup.example/agents/gemini-cli',
      'installedVersion': '',
      'latestVersion': '0.9.1',
      'updateAvailable': false,
      'version': '0.9.1',
      'installKinds': const ['cli'],
      'installChannels': const [
        {
          'id': 'cli',
          'kind': 'cli',
          'versionPolicy': 'latest',
          'officialSource': 'fixture',
        },
      ],
    },
  ],
};

List<TargetCandidate> fixtureTargets() => [
  for (final agent in fixtureAgents)
    TargetCandidate(
      id: agent.id,
      target: agent.id,
      label: agent.label,
      kind: 'cli',
      status: 'detected',
      configured: true,
      confidence: 1,
      binaryPath: '/fixture-bin/${agent.id}',
      adapterStatus: 'implemented',
      adapterCapabilities: const {
        'conversationDriver': 'implemented',
        'conversationProtocol': 'design-fixture',
        'conversationReadiness': 'ready',
      },
      supportedActions: const ['runtime.message.send'],
    ),
];

Map<String, dynamic> _principal({
  required String id,
  required String kind,
  required String displayName,
  String agentId = '',
}) => {
  'id': id,
  'kind': kind,
  'displayName': displayName,
  'agentId': agentId,
  'createdAtUnixMs': _now - 86400000,
};

Map<String, dynamic> _membership(
  String id, {
  required Map<String, dynamic> principal,
  String access = 'member',
}) => {
  'id': id,
  'conversationId': fixtureGroupId,
  'principal': principal,
  'access': access,
  'status': 'active',
  'joinedAtUnixMs': _now - 86400000,
};

/// Membership ids used as event authors: the human owner, then one per agent
/// in [fixtureAgents] order.
const String ownerMembershipId = 'm-owner';
String agentMembershipId(String agentId) => 'm-$agentId';

List<Map<String, dynamic>> fixtureMemberships() => [
  _membership(
    ownerMembershipId,
    principal: _principal(id: 'human:local', kind: 'human', displayName: 'You'),
    access: 'owner',
  ),
  for (final agent in fixtureAgents)
    _membership(
      agentMembershipId(agent.id),
      principal: _principal(
        id: 'agent:${agent.id}',
        kind: 'agent',
        displayName: agent.label,
        agentId: agent.id,
      ),
    ),
];

/// The Assistant bubble that roots the demo's M2 multi-agent Thread.
const String fixtureThreadRootEventId = 'ev-4';

/// Codex's reply inside the Thread, referenced by both the human quote-reply
/// and the top-level `dynamic-room.thread-notice` jump reminder.
const String fixtureCodexThreadReplyEventId = 'ev-7';

/// Claude Code's reply inside the Thread, carrying both text and a dark-mode
/// approval card preview PNG attachment.
const String fixtureThreadPhotoReplyEventId = 'ev-5';

/// Top-level Photo-only message so right-clicking Photo vs Text bubbles and
/// photo thumbnail quote-replies can be demonstrated directly on first paint.
const String fixtureTopLevelPhotoEventId = 'ev-11';

int _fixtureGroupRevision = 3;

/// `conversation.list` result: one pinned local group holding the roster.
List<Map<String, dynamic>> fixtureConversationList() => [
  {
    'id': fixtureGroupId,
    'title': 'Design review crew',
    'archived': false,
    'pinned': true,
    'isGroup': true,
    'revision': _fixtureGroupRevision,
    'updatedAtUnixMs': _now,
    'membershipCount': fixtureAgents.length + 1,
    'eventCount': _fixtureVisibleEvents().length,
    'memberAgentIds': [for (final agent in fixtureAgents) agent.id],
    'hasLocalOwner': true,
  },
];

/// `conversation.get` result for the group.
Map<String, dynamic> fixtureConversationGet() => {
  'id': fixtureGroupId,
  'title': 'Design review crew',
  'archived': false,
  'pinned': true,
  'isGroup': true,
  'strategyRevision': 'rev-1',
  'assistantMembershipId': agentMembershipId('antigravity'),
  'revision': _fixtureGroupRevision,
  'createdAtUnixMs': _now - 86400000,
  'updatedAtUnixMs': _now,
  'memberships': fixtureMemberships(),
  'eventCount': _fixtureVisibleEvents().length,
  'nativeSessionReferences': const <Object>[],
  'taskViews': const <Object>[],
  'queuedMessages': fixtureQueuedMessagesSnapshot(),
};

Map<String, dynamic> _imagePart(
  String eventId,
  int ordinal,
  FixturePreviewVariant variant,
  int timestamp,
) {
  final preview = fixturePreviewPng(variant);
  return {
    'id': '$eventId-p${ordinal + 1}',
    'eventId': eventId,
    'ordinal': ordinal,
    'kind': 'image',
    'content': jsonEncode({
      'mediaType': 'image/png',
      'name': preview.name,
      'data': preview.base64,
      'dataUrl': preview.dataUrl,
      if (preview.filePath.isNotEmpty) 'path': preview.filePath,
    }),
    'createdAtUnixMs': timestamp,
  };
}

Map<String, dynamic> _textEvent(
  int sequence,
  String authorMembershipId,
  String text, {
  String correlationId = '',
  String threadRootEventId = '',
  String replyToEventId = '',
  FixturePreviewVariant? imageVariant,
  int? createdAtUnixMs,
}) {
  final timestamp =
      createdAtUnixMs ?? _now - (fixtureGroupEventsTotal - sequence) * 60000;
  final eventId = 'ev-$sequence';
  final parts = <Map<String, dynamic>>[
    if (text.isNotEmpty)
      {
        'id': '$eventId-p1',
        'eventId': eventId,
        'ordinal': 0,
        'kind': 'text',
        'content': text,
        'createdAtUnixMs': timestamp,
      },
    if (imageVariant != null)
      _imagePart(eventId, text.isNotEmpty ? 1 : 0, imageVariant, timestamp),
  ];
  return {
    'id': eventId,
    'conversationId': fixtureGroupId,
    'sequence': sequence,
    'authorMembershipId': authorMembershipId,
    'kind': 'message',
    if (correlationId.isNotEmpty) 'correlationId': correlationId,
    if (threadRootEventId.isNotEmpty) 'threadRootEventId': threadRootEventId,
    if (replyToEventId.isNotEmpty) 'replyToEventId': replyToEventId,
    'createdAtUnixMs': timestamp,
    'finalized': true,
    'parts': parts,
  };
}

Map<String, dynamic> _threadNoticeEvent(
  int sequence, {
  required String authorMembershipId,
  required String threadRootEventId,
  required String targetEventId,
  required String summary,
  int? createdAtUnixMs,
}) {
  final timestamp =
      createdAtUnixMs ?? _now - (fixtureGroupEventsTotal - sequence) * 60000;
  return {
    'id': 'ev-$sequence',
    'conversationId': fixtureGroupId,
    'sequence': sequence,
    'authorMembershipId': authorMembershipId,
    'kind': 'message',
    'createdAtUnixMs': timestamp,
    'finalized': true,
    'parts': [
      {
        'id': 'ev-$sequence-p1',
        'eventId': 'ev-$sequence',
        'ordinal': 0,
        'kind': 'metadata',
        'content': jsonEncode({
          'kind': 'dynamic-room.thread-notice',
          'threadRootEventId': threadRootEventId,
          'targetEventId': targetEventId,
          'summary': summary,
        }),
        'createdAtUnixMs': timestamp,
      },
    ],
  };
}

const int fixtureGroupEventsTotal = 11;

/// Fresh copy of the seeded M2 Thread demo transcript:
/// 1-2: direct human Q -> direct Assistant answer (top-level, no Thread).
/// 3-4: multi-agent human request -> Assistant kickoff bubble (Thread root).
/// 5-9: specialist replies (1:1 linked to PrismLiveRuns via correlationId,
///      including a dark preview photo attachment on ev-5) + one human
///      quote-reply inside the Thread.
/// 10:  top-level `dynamic-room.thread-notice` jump reminder from Codex.
/// 11:  top-level photo-only message for Photo vs Text context-menu & reply
///      thumbnail verification.
List<Map<String, dynamic>> fixtureInitialGroupEvents() => [
  _textEvent(1, ownerMembershipId, '现在的 Dashboard 左侧导航栏宽度是按最新版规范收窄到 72px 了吗？'),
  _textEvent(
    2,
    agentMembershipId('antigravity'),
    '是的，当前 Dashboard 导航栏已固定为 72px，头像 40px、按钮 44px（圆角 14px），与设计稿完全一致。',
  ),
  _textEvent(
    3,
    ownerMembershipId,
    '好，那把群聊审批卡的暗色玻璃通透度、Agent 头像呼吸环主色提取，以及 Thread 跟进面板的桌面端适配一起核对并推进一下。',
  ),
  _textEvent(
    4,
    agentMembershipId('antigravity'),
    '收到，我开始安排各位专员并行处理，并在这个 Thread 里跟进具体进展与结果：\n'
    '- **Claude Code**：核对暗色玻璃审批卡的纯黑蒙底通透度与对比度\n'
    '- **Kimi Code**：验证从各 Agent Logo 自动提取呼吸环主色的算法分布\n'
    '- **Codex**：落地桌面端布局 token 收口并跑通客户端测试\n'
    '- **OpenCode**：交叉比对深浅色外观预设与 Agent Hub 卡片一致性',
  ),
  _textEvent(
    5,
    agentMembershipId('claude-code'),
    '已完成暗色审批卡与弹窗蒙底核对：移除灰紫雾感，将 `promptBase.ambientSmoke` 收口为清透深黑蒙底，实测滚动亮白消息从下方穿过时不再发生文字串扰。',
    correlationId: FixturePrismRoom.claudeRunId,
    threadRootEventId: fixtureThreadRootEventId,
    imageVariant: FixturePreviewVariant.approvalCardDark,
  ),
  _textEvent(
    6,
    agentMembershipId('kimi-code'),
    'Logo 主色提取算法已在全员图标上完成采样：滤除近白/近灰底色后，Antigravity、Claude Code、Codex、Pi、Kimi Code 与 OpenCode 的呼吸环主色辨识度均达标。',
    correlationId: FixturePrismRoom.kimiRunId,
    threadRootEventId: fixtureThreadRootEventId,
  ),
  _textEvent(
    7,
    agentMembershipId('codex'),
    '已完成桌面端布局 token 修订：导航栏 72px、按钮 44px（圆角 14px），审批卡在 `blur <= 0` 与高对比度下会跳过离屏图层。准备运行 `client:test` 确认无回归。',
    correlationId: FixturePrismRoom.codexRunId,
    threadRootEventId: fixtureThreadRootEventId,
  ),
  _textEvent(
    8,
    ownerMembershipId,
    '方向都对了，Codex 跑测试时顺手把 Thread 跳转提醒的边界用例也带上。',
    threadRootEventId: fixtureThreadRootEventId,
    replyToEventId: fixtureCodexThreadReplyEventId,
  ),
  _textEvent(
    9,
    agentMembershipId('opencode'),
    '已完成 Starlit Gold 与 Taro Waffle 两套外观预设的主题配置比对，Agent Hub 卡片与桌面端工作区材质层次在深浅色下均保持一致。',
    correlationId: FixturePrismRoom.opencodeRunId,
    threadRootEventId: fixtureThreadRootEventId,
  ),
  _threadNoticeEvent(
    10,
    authorMembershipId: agentMembershipId('codex'),
    threadRootEventId: fixtureThreadRootEventId,
    targetEventId: fixtureCodexThreadReplyEventId,
    summary: 'Codex 已完成桌面端布局 token 修订，等待运行 client:test 的审批',
  ),
  _textEvent(
    11,
    ownerMembershipId,
    '',
    imageVariant: FixturePreviewVariant.dashboardRail,
  ),
];

/// Mutable in-memory transcript for the design fixture group.
final List<Map<String, dynamic>> fixtureGroupEvents =
    fixtureInitialGroupEvents();

/// Mutable in-memory pending queued posts for the design fixture group.
final List<Map<String, dynamic>> fixtureQueuedMessages = [];

/// Snapshot copy of pending queued posts in `@cli-thread`'s exact wire shape.
List<Map<String, dynamic>> fixtureQueuedMessagesSnapshot() => [
  for (final item in fixtureQueuedMessages) Map<String, dynamic>.from(item),
];

/// Restores [fixtureGroupEvents] and [fixtureQueuedMessages] to their initial
/// deterministic snapshot.
void resetFixtureGroupEvents() {
  fixtureGroupEvents
    ..clear()
    ..addAll(fixtureInitialGroupEvents());
  fixtureQueuedMessages.clear();
  _fixtureGroupRevision = 3;
}

({String membershipId, String agentId}) _resolveFixtureDispatchTarget(
  Map<String, dynamic>? event,
) {
  final replyTo = (event?['replyToEventId'] ?? '').toString().trim();
  if (replyTo.isNotEmpty) {
    for (final candidate in fixtureGroupEvents) {
      if ((candidate['id'] ?? '').toString() != replyTo) continue;
      final authorId = (candidate['authorMembershipId'] ?? '')
          .toString()
          .trim();
      if (authorId.startsWith('m-') && authorId != ownerMembershipId) {
        return (membershipId: authorId, agentId: authorId.substring(2));
      }
    }
  }
  return (
    membershipId: agentMembershipId('antigravity'),
    agentId: 'antigravity',
  );
}

/// Dispatches a posted event in the design fixture, enqueuing it when
/// `deliveryMode == 'queue'`.
Map<String, dynamic> fixtureDispatchAfterPost(Map<String, dynamic> params) {
  final eventId = (params['eventId'] ?? '').toString().trim();
  final deliveryMode = (params['deliveryMode'] ?? '').toString().trim();
  final directTurns = <Map<String, dynamic>>[];
  if (deliveryMode == 'queue' && eventId.isNotEmpty) {
    Map<String, dynamic>? posted;
    for (final event in fixtureGroupEvents) {
      if ((event['id'] ?? '').toString() == eventId) {
        posted = event;
        break;
      }
    }
    final target = _resolveFixtureDispatchTarget(posted);
    final parts = (posted?['parts'] as List<Object?>?) ?? const [];
    final textBuffer = StringBuffer();
    var hasImages = false;
    for (final part in parts) {
      if (part is! Map) continue;
      final kind = (part['kind'] ?? '').toString();
      if (kind == 'text') {
        textBuffer.write((part['content'] ?? '').toString());
      } else if (kind == 'image') {
        hasImages = true;
      }
    }
    final rawText = textBuffer.toString();
    final preview = rawText.trim().isNotEmpty
        ? rawText.trim().split('\n').first
        : (hasImages ? '[图片]' : '');
    final turnId = 'turn-$eventId';
    directTurns.add({
      'id': turnId,
      'state': 'pending',
      'membershipId': target.membershipId,
      'agentId': target.agentId,
    });
    fixtureQueuedMessages.removeWhere(
      (item) => (item['eventId'] ?? '').toString() == eventId,
    );
    fixtureQueuedMessages.add({
      'queueId': eventId,
      'eventId': eventId,
      'turnIds': [turnId],
      'membershipIds': [target.membershipId],
      'agentIds': [target.agentId],
      'preview': preview,
      'text': rawText,
      'hasImages': hasImages,
      if ((posted?['threadRootEventId'] ?? '').toString().trim().isNotEmpty)
        'threadRootEventId': (posted!['threadRootEventId']).toString().trim(),
      if ((posted?['replyToEventId'] ?? '').toString().trim().isNotEmpty)
        'replyToEventId': (posted!['replyToEventId']).toString().trim(),
      'createdAtUnixMs':
          (posted?['createdAtUnixMs'] as num?)?.toInt() ??
          DateTime.now().millisecondsSinceEpoch,
    });
    _fixtureGroupRevision += 1;
  }
  return {
    'event': {'id': eventId},
    'directTurns': directTurns,
    'turns': const <Object>[],
    'dispatchPending': false,
    'queuedMessages': fixtureQueuedMessagesSnapshot(),
  };
}

/// Cancels and removes one pending queued post from the design fixture.
Map<String, dynamic> fixtureCancelQueuedMessage(Map<String, dynamic> params) {
  final targetId = (params['eventId'] ?? params['queueId'] ?? '')
      .toString()
      .trim();
  final index = fixtureQueuedMessages.indexWhere(
    (item) =>
        (item['eventId'] ?? '').toString() == targetId ||
        (item['queueId'] ?? '').toString() == targetId,
  );
  if (index < 0) {
    return {
      'ok': false,
      'code': 'queue_item_already_dispatched',
      'queuedMessages': fixtureQueuedMessagesSnapshot(),
    };
  }
  final removed = fixtureQueuedMessages.removeAt(index);
  final removedEventId = (removed['eventId'] ?? targetId).toString();
  fixtureGroupEvents.removeWhere(
    (event) => (event['id'] ?? '').toString() == removedEventId,
  );
  _fixtureGroupRevision += 1;
  return {
    'ok': true,
    'cancelled': true,
    'eventId': removedEventId,
    'text': (removed['text'] ?? '').toString(),
    if ((removed['threadRootEventId'] ?? '').toString().trim().isNotEmpty)
      'threadRootEventId': removed['threadRootEventId'],
    if ((removed['replyToEventId'] ?? '').toString().trim().isNotEmpty)
      'replyToEventId': removed['replyToEventId'],
    'queuedMessages': fixtureQueuedMessagesSnapshot(),
  };
}

/// Promotes one pending queued post to an immediate Steer in the design
/// fixture, rejecting attachments or non-steer specialists cleanly.
Map<String, dynamic> fixtureSteerQueuedMessage(Map<String, dynamic> params) {
  final targetId = (params['eventId'] ?? params['queueId'] ?? '')
      .toString()
      .trim();
  final index = fixtureQueuedMessages.indexWhere(
    (item) =>
        (item['eventId'] ?? '').toString() == targetId ||
        (item['queueId'] ?? '').toString() == targetId,
  );
  if (index < 0) {
    return {
      'ok': false,
      'code': 'queue_item_already_dispatched',
      'queuedMessages': fixtureQueuedMessagesSnapshot(),
    };
  }
  final item = fixtureQueuedMessages[index];
  if (item['hasImages'] == true) {
    return {
      'ok': false,
      'code': 'steer_attachments_unsupported',
      'queuedMessages': fixtureQueuedMessagesSnapshot(),
    };
  }
  final agents = (item['agentIds'] as List<Object?>?) ?? const [];
  final targetAgentId = agents.isNotEmpty
      ? agents.first.toString().trim()
      : 'antigravity';
  if (!TargetCandidate.supportsInterruptSteerForAgent(
    fixtureTargets(),
    targetAgentId,
  )) {
    return {
      'ok': false,
      'code': 'steer_unsupported',
      'queuedMessages': fixtureQueuedMessagesSnapshot(),
    };
  }
  fixtureQueuedMessages.removeAt(index);
  _fixtureGroupRevision += 1;
  return {
    'ok': true,
    'disposition': 'steered',
    'queuedMessages': fixtureQueuedMessagesSnapshot(),
  };
}

int _nextFixtureEventSequence() {
  var maxSeq = 0;
  for (final event in _fixtureVisibleEvents()) {
    final seq = (event['sequence'] as num?)?.toInt() ?? 0;
    if (seq > maxSeq) maxSeq = seq;
  }
  return maxSeq + 1;
}

String _resolveFixtureThreadRoot(String explicitRoot, String anchorEventId) {
  final root = explicitRoot.trim();
  if (root.isNotEmpty) return root;
  final anchor = anchorEventId.trim();
  if (anchor.isEmpty) return '';
  for (final event in fixtureGroupEvents) {
    if ((event['id'] ?? '').toString() == anchor) {
      final existingRoot = (event['threadRootEventId'] ?? '').toString().trim();
      return existingRoot.isNotEmpty ? existingRoot : anchor;
    }
  }
  return anchor;
}

/// Appends one finalized text message event to [fixtureGroupEvents] in memory.
Map<String, dynamic> fixtureAppendMessageEvent(Map<String, dynamic> params) {
  final sequence = _nextFixtureEventSequence();
  final author = (params['authorMembershipId'] ?? '').toString().trim();
  final content = (params['content'] ?? '').toString();
  final replyTo = (params['replyToEventId'] ?? '').toString().trim();
  final threadRoot = _resolveFixtureThreadRoot(
    (params['threadRootEventId'] ?? '').toString(),
    replyTo,
  );
  final event = _textEvent(
    sequence,
    author.isNotEmpty ? author : ownerMembershipId,
    content,
    threadRootEventId: threadRoot,
    replyToEventId: replyTo,
    createdAtUnixMs: _now + sequence * 1000,
  );
  fixtureGroupEvents.add(event);
  _fixtureGroupRevision += 1;
  return event;
}

/// Appends one top-level `dynamic-room.thread-notice` reminder event in memory.
Map<String, dynamic> fixtureAppendThreadNoticeEvent(
  Map<String, dynamic> params,
) {
  final sequence = _nextFixtureEventSequence();
  final author = (params['authorMembershipId'] ?? '').toString().trim();
  final targetEventId = (params['targetEventId'] ?? '').toString().trim();
  final threadRoot = _resolveFixtureThreadRoot(
    (params['threadRootEventId'] ?? '').toString(),
    targetEventId,
  );
  final summary = (params['summary'] ?? '').toString().trim();
  final event = _threadNoticeEvent(
    sequence,
    authorMembershipId: author.isNotEmpty ? author : ownerMembershipId,
    threadRootEventId: threadRoot,
    targetEventId: targetEventId,
    summary: summary,
    createdAtUnixMs: _now + sequence * 1000,
  );
  fixtureGroupEvents.add(event);
  _fixtureGroupRevision += 1;
  return event;
}

List<Map<String, dynamic>> _fixtureVisibleEvents() {
  final events = <Map<String, dynamic>>[
    ...fixtureGroupEvents,
    if (fixturePrismEnabled)
      ...FixturePrismRoom.history(fixtureGroupEventsTotal),
  ];
  events.sort(
    (a, b) => ((a['sequence'] as num?)?.toInt() ?? 0).compareTo(
      (b['sequence'] as num?)?.toInt() ?? 0,
    ),
  );
  return events;
}

/// `conversation.events.page` result for the group.
Map<String, dynamic> fixtureEventPage() {
  final events = _fixtureVisibleEvents();
  return {
    'events': events,
    'nextCursor': '',
    'totalCount': events.length,
    'hasEarlier': false,
  };
}

/// `conversation.active` result: one running turn and one turn parked on a
/// human decision, so the roster shows working and needs-approval states.
Map<String, dynamic> fixtureActiveTurns() => {
  'ok': true,
  'turns': [
    {
      'turnHandle': 'turn-pi-decision',
      'conversationId': fixtureGroupId,
      'membershipId': agentMembershipId('pi'),
      'agentId': 'pi',
    },
    {
      'turnHandle': 'turn-kimi-running',
      'conversationId': fixtureGroupId,
      'membershipId': agentMembershipId('kimi-code'),
      'agentId': 'kimi-code',
    },
  ],
};

/// First frames for each attached turn. The streams stay open afterwards so
/// the turns remain live; the waiting-for-human state is the demo's
/// "waiting decision".
List<Map<String, dynamic>> fixtureAttachFrames(String turnHandle) =>
    switch (turnHandle) {
      'turn-pi-decision' => [
        {
          'event': 'agent.turn.processing',
          'cursor': 1,
          'turnHandle': turnHandle,
          'conversationId': fixtureGroupId,
          'membershipId': agentMembershipId('pi'),
          'payload': {
            'evidenceKind': 'reasoning',
            'text': 'Re-checking the title row against the demo.',
          },
        },
        {
          'event': 'agent.approval.needed',
          'cursor': 2,
          'turnHandle': turnHandle,
          'conversationId': fixtureGroupId,
          'membershipId': agentMembershipId('pi'),
          'sessionId': 'fixture-session-pi',
          'turnId': 'turn-pi-decision',
          'payload': {
            'turnState': {
              'state': 'waiting-for-human',
              'inputEnabled': true,
              'cancelEnabled': true,
            },
            'agentId': 'pi',
            'adapterCallbackTokenRef': _synth('fixture-pi-callback-token'),
            'pendingOperationId': 'fixture-pi-approval-1',
            'displaySummary': 'Approve the Desktop title-row change',
            'requestedTools': ['edit'],
          },
        },
      ],
      'turn-kimi-running' => [
        {
          'event': 'agent.turn.processing',
          'cursor': 1,
          'turnHandle': turnHandle,
          'conversationId': fixtureGroupId,
          'membershipId': agentMembershipId('kimi-code'),
          'payload': {
            'turnState': {'state': 'running'},
            'evidenceKind': 'tool',
            'toolName': 'layout-measure',
            'text': 'Measuring dock hit targets.',
          },
        },
      ],
      _ => const [],
    };
