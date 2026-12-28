/// Value models for local `Orditela` runtime supervision over JSON-RPC 2.0
/// (`orditela.*` and `conversation.room.orditela.*`).
library;

enum OrditelaTransportKind {
  shimIpc('shim_ipc'),
  localKernel('local_kernel');

  const OrditelaTransportKind(this.wireName);

  final String wireName;

  static OrditelaTransportKind fromWire(Object? raw) {
    for (final value in values) {
      if (value.wireName == raw) return value;
    }
    throw const FormatException('orditela_transport_invalid');
  }
}

/// Live metadata of an attached persistent `orditela-shim` daemon.
final class OrditelaShimInfo {
  const OrditelaShimInfo({
    required this.pid,
    required this.generation,
    required this.protocolVersion,
    required this.home,
    required this.activeTasks,
    required this.idleTimeoutMs,
  });

  factory OrditelaShimInfo.fromJson(Map<String, dynamic> json) =>
      OrditelaShimInfo(
        pid: _int(json['pid']),
        generation: _int(json['generation']),
        protocolVersion: _int(
          json['protocol_version'] ?? json['protocolVersion'],
        ),
        home: _text(json['home']),
        activeTasks: _int(json['active_tasks'] ?? json['activeTasks']),
        idleTimeoutMs: _int(json['idle_timeout_ms'] ?? json['idleTimeoutMs']),
      );

  final int pid;
  final int generation;
  final int protocolVersion;
  final String home;
  final int activeTasks;
  final int idleTimeoutMs;
}

/// Result of `orditela.status`.
final class OrditelaStatus {
  const OrditelaStatus({
    required this.connected,
    required this.transport,
    required this.home,
    required this.tasksCount,
    required this.shimBinaryAvailable,
    this.shim,
  });

  factory OrditelaStatus.fromJson(Map<String, dynamic> json) {
    if (json['ok'] != true) {
      throw const FormatException('orditela_status_invalid');
    }
    final shimRaw = json['shim'];
    return OrditelaStatus(
      connected: json['connected'] == true,
      transport: OrditelaTransportKind.fromWire(json['transport']),
      home: _requiredText(json['home']),
      tasksCount: _int(json['tasksCount']),
      shimBinaryAvailable: json['shimBinaryAvailable'] == true,
      shim: shimRaw is Map
          ? OrditelaShimInfo.fromJson(shimRaw.map((k, v) => MapEntry('$k', v)))
          : null,
    );
  }

  final bool connected;
  final OrditelaTransportKind transport;
  final String home;
  final int tasksCount;
  final bool shimBinaryAvailable;
  final OrditelaShimInfo? shim;
}

/// Snapshot of one supervised local Orditela task.
final class OrditelaTaskSnapshot {
  const OrditelaTaskSnapshot({
    required this.taskId,
    required this.domain,
    required this.state,
    required this.cancelRequested,
    required this.lastSeq,
    this.pid,
    this.exitCode,
  });

  factory OrditelaTaskSnapshot.fromJson(Map<String, dynamic> json) =>
      OrditelaTaskSnapshot(
        taskId: _requiredText(json['task_id'] ?? json['taskId']),
        domain: _text(json['domain']),
        state: _requiredText(json['state']),
        cancelRequested:
            json['cancel_requested'] == true || json['cancelRequested'] == true,
        lastSeq: _int(json['last_seq'] ?? json['lastSeq']),
        pid: _optionalInt(json['pid']),
        exitCode: _optionalInt(json['exit_code'] ?? json['exitCode']),
      );

  final String taskId;
  final String domain;
  final String state;
  final bool cancelRequested;
  final int lastSeq;
  final int? pid;
  final int? exitCode;
}

/// Result of `orditela.task.dispatch` or `conversation.room.orditela.dispatch`.
final class OrditelaDispatchOutcome {
  const OrditelaDispatchOutcome({
    required this.transport,
    required this.home,
    required this.task,
    required this.nextCursor,
    required this.stdout,
    required this.stderr,
    this.recordedEventId,
  });

  factory OrditelaDispatchOutcome.fromJson(Map<String, dynamic> json) {
    if (json['ok'] != true || json['task'] is! Map) {
      throw const FormatException('orditela_dispatch_invalid');
    }
    final taskMap = (json['task'] as Map).map((k, v) => MapEntry('$k', v));
    return OrditelaDispatchOutcome(
      transport: OrditelaTransportKind.fromWire(json['transport']),
      home: _text(json['home']),
      task: OrditelaTaskSnapshot.fromJson(taskMap),
      nextCursor: _int(json['nextCursor']),
      stdout: json['stdout'] is String ? json['stdout'] as String : '',
      stderr: json['stderr'] is String ? json['stderr'] as String : '',
      recordedEventId: _optionalText(json['recordedEventId']),
    );
  }

  final OrditelaTransportKind transport;
  final String home;
  final OrditelaTaskSnapshot task;
  final int nextCursor;
  final String stdout;
  final String stderr;
  final String? recordedEventId;
}

/// Deterministic bounded policy decision returned by `orditela.policy.evaluate`.
final class OrditelaPolicyOutcome {
  const OrditelaPolicyOutcome({
    required this.kind,
    required this.channel,
    required this.digest,
    required this.stepsOrFuel,
  });

  factory OrditelaPolicyOutcome.fromJson(Map<String, dynamic> json) {
    if (json['ok'] != true) {
      throw const FormatException('orditela_policy_outcome_invalid');
    }
    return OrditelaPolicyOutcome(
      kind: _requiredText(json['kind']),
      channel: _requiredText(json['channel']),
      digest: _requiredText(json['digest']),
      stepsOrFuel: _int(json['stepsOrFuel']),
    );
  }

  final String kind;
  final String channel;
  final String digest;
  final int stepsOrFuel;
}

String _text(Object? value) => value is String ? value.trim() : '';

String? _optionalText(Object? value) {
  final text = _text(value);
  return text.isEmpty ? null : text;
}

String _requiredText(Object? value) {
  final text = _optionalText(value);
  if (text == null) {
    throw const FormatException('orditela_payload_invalid');
  }
  return text;
}

int _int(Object? value) => value is int ? value : 0;

int? _optionalInt(Object? value) => value is int ? value : null;
