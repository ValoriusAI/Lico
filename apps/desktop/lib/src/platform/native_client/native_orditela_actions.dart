import 'package:licoup/src/contracts/orditela/orditela_models.dart';
import 'package:licoup/src/platform/native_client/native_cli_ports.dart';

/// Typed JSON-RPC 2.0 client actions for local `Orditela` supervision.
/// Preserves Shell-First startup and communicates exclusively through `lico serve --stdio` (0 FRB/FFI).
final class NativeOrditelaActions {
  const NativeOrditelaActions({
    required NativeStdioRpcTransport stdioRpcTransport,
  }) : _transport = stdioRpcTransport;

  final NativeStdioRpcTransport _transport;

  Future<OrditelaStatus> status({String? orditelaHome}) async {
    final result = await _transport.executeStructured(
      'orditela.status',
      <String, dynamic>{
        if (orditelaHome != null && orditelaHome.isNotEmpty)
          'orditelaHome': orditelaHome,
      },
    );
    return OrditelaStatus.fromJson(result);
  }

  Future<OrditelaDispatchOutcome> dispatchTask(
    Map<String, dynamic> params,
  ) async {
    final result = await _transport.executeStructured(
      'orditela.task.dispatch',
      params,
    );
    return OrditelaDispatchOutcome.fromJson(result);
  }

  Future<OrditelaDispatchOutcome> dispatchInConversationRoom({
    required String conversationId,
    required Map<String, dynamic> taskParams,
  }) async {
    final envelope = await _transport.executeStructured(
      'client.conversation.execute',
      <String, dynamic>{
        'action': 'conversation.room.orditela.dispatch',
        'conversationId': conversationId,
        ...taskParams,
      },
    );
    final inner = envelope['result'];
    if (envelope['ok'] != true || inner is! Map) {
      throw const FormatException('orditela_room_dispatch_invalid');
    }
    return OrditelaDispatchOutcome.fromJson(
      inner.map((k, v) => MapEntry('$k', v)),
    );
  }

  Future<OrditelaTaskSnapshot> taskStatus(
    String taskId, {
    String? orditelaHome,
  }) async {
    final result = await _transport.executeStructured(
      'orditela.task.status',
      <String, dynamic>{
        'taskId': taskId,
        if (orditelaHome != null && orditelaHome.isNotEmpty)
          'orditelaHome': orditelaHome,
      },
    );
    final task = result['task'];
    if (result['ok'] != true || task is! Map) {
      throw const FormatException('orditela_task_status_invalid');
    }
    return OrditelaTaskSnapshot.fromJson(task.map((k, v) => MapEntry('$k', v)));
  }

  Future<OrditelaPolicyOutcome> evaluatePolicy(
    Map<String, dynamic> params,
  ) async {
    final result = await _transport.executeStructured(
      'orditela.policy.evaluate',
      params,
    );
    return OrditelaPolicyOutcome.fromJson(result);
  }

  /// Streams live `Orditela` `SupervisionEvent` notifications (`topic: "orditela"`)
  /// followed by the terminal structured dispatch outcome.
  Stream<Map<String, dynamic>> streamDispatchTask(Map<String, dynamic> params) {
    final transport = _transport;
    if (transport is NativeOrditelaStreamTransport) {
      return (transport as NativeOrditelaStreamTransport).streamOrditela(
        'orditela.task.dispatch',
        params,
      );
    }
    return Stream.fromFuture(
      _transport.executeStructured('orditela.task.dispatch', params),
    );
  }

  /// Streams live `Orditela` `SupervisionEvent` notifications (`topic: "orditela"`)
  /// while dispatching inside a Canonical Conversation / Prism room.
  Stream<Map<String, dynamic>> streamDispatchInConversationRoom({
    required String conversationId,
    required Map<String, dynamic> taskParams,
  }) {
    final payload = <String, dynamic>{
      'action': 'conversation.room.orditela.dispatch',
      'conversationId': conversationId,
      ...taskParams,
    };
    final transport = _transport;
    if (transport is NativeOrditelaStreamTransport) {
      return (transport as NativeOrditelaStreamTransport).streamOrditela(
        'client.conversation.execute',
        payload,
      );
    }
    return Stream.fromFuture(
      _transport.executeStructured('client.conversation.execute', payload),
    );
  }

  /// Streams live `SupervisionEvent` frames for an active Orditela task until
  /// terminal completion.
  Stream<Map<String, dynamic>> streamWaitTask(
    String taskId, {
    int afterSeq = 0,
    String? orditelaHome,
  }) {
    final payload = <String, dynamic>{
      'taskId': taskId,
      'afterSeq': afterSeq,
      if (orditelaHome != null && orditelaHome.isNotEmpty)
        'orditelaHome': orditelaHome,
    };
    final transport = _transport;
    if (transport is NativeOrditelaStreamTransport) {
      return (transport as NativeOrditelaStreamTransport).streamOrditela(
        'orditela.task.wait',
        payload,
      );
    }
    return Stream.fromFuture(
      _transport.executeStructured('orditela.task.wait', payload),
    );
  }
}
