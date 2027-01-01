import 'package:licoup/src/contracts/agent_dispatch_lane.dart';
import 'package:licoup/src/contracts/conversation_native_port.dart';

final class ClientConversationServiceFailure implements Exception {
  const ClientConversationServiceFailure(this.code);

  final String code;

  @override
  String toString() => code;
}

final class ClientConversationService {
  const ClientConversationService({
    required ClientConversationNativePort native,
    this.onStartupStatus,
  }) : _native = native;

  final ClientConversationNativePort _native;
  final void Function(Map<String, dynamic>)? onStartupStatus;

  /// One latest receipt per member. Ignore stale settlements and unrelated
  /// participants, including historical rotations in the same room.
  Future<Map<String, AgentContinuityReceipt>> continuityReceipts(
    String conversationId,
    Map<String, int> startedAt,
  ) async {
    final result = await execute({
      'action': 'conversation.continuity.receipt',
      'conversationId': conversationId,
    });
    if (result is! Map || result['conversationId'] != conversationId) {
      return const {};
    }
    final sessions = result['sessions'];
    if (sessions is! List) return const {};
    final receipts = <String, AgentContinuityReceipt>{};
    for (final session in sessions.whereType<Map<String, dynamic>>()) {
      final member = session['membershipId'];
      final settled = session['settledAt'];
      if (member is! String || settled is! int) continue;
      final start = startedAt[member];
      if (start == null || settled < start) continue;
      receipts[member] = AgentContinuityReceipt.fromJson(session);
    }
    return receipts;
  }

  Future<Object?> execute(Map<String, dynamic> request) async {
    final Map<String, dynamic> output;
    try {
      output = await _native.executeClientConversation(
        ClientConversationCommand(request),
      );
    } on NativeConversationException catch (error) {
      throw ClientConversationServiceFailure(error.code);
    }
    if (output['ok'] != true) {
      final error = output['error'];
      final code = error is Map
          ? (error['code'] ?? 'conversation_operation_failed').toString()
          : 'conversation_operation_failed';
      throw ClientConversationServiceFailure(code);
    }
    if (request['action'] == 'conversation.list') onStartupStatus?.call(output);
    return output['result'];
  }
}
