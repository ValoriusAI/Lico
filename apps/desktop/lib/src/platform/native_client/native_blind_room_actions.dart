import 'package:licoup/src/contracts/devices/blind_room_models.dart';
import 'package:licoup/src/platform/native_client/native_cli_ports.dart';

/// Typed JSON-RPC 2.0 client actions for Cordinary Layer 1/2 multi-party blind rooms.
/// Communicates exclusively over `lico serve --stdio` (0 FRB/FFI).
final class NativeBlindRoomActions {
  const NativeBlindRoomActions({
    required NativeStdioRpcTransport stdioRpcTransport,
  }) : _transport = stdioRpcTransport;

  final NativeStdioRpcTransport _transport;

  Future<BlindRoomIdentity> identity() async {
    final result = await _transport.executeStructured(
      'blind_room.identity',
      const <String, dynamic>{},
    );
    return BlindRoomIdentity.fromJson(result);
  }

  Future<BlindRoomStatus> status({String? roomId}) async {
    final result = await _transport.executeStructured(
      'blind_room.status',
      <String, dynamic>{
        if (roomId != null && roomId.isNotEmpty) 'roomId': roomId,
      },
    );
    return BlindRoomStatus.fromJson(result);
  }

  Future<Map<String, dynamic>> createRoom(Map<String, dynamic> params) =>
      _transport.executeStructured('blind_room.create', params);

  Future<Map<String, dynamic>> joinRoom(Map<String, dynamic> params) =>
      _transport.executeStructured('blind_room.join', params);

  Future<Map<String, dynamic>> appendEvent(Map<String, dynamic> params) =>
      _transport.executeStructured('blind_room.append', params);

  Future<Map<String, dynamic>> syncRoom(Map<String, dynamic> params) =>
      _transport.executeStructured('blind_room.sync', params);

  Future<BlindRoomSnapshotReceipt> compactSnapshot(
    Map<String, dynamic> params,
  ) async {
    final result = await _transport.executeStructured(
      'blind_room.compact',
      params,
    );
    return BlindRoomSnapshotReceipt.fromJson(result);
  }

  Future<BlindRoomQuorumVerification> verifyQuorum(
    Map<String, dynamic> params,
  ) async {
    final result = await _transport.executeStructured(
      'blind_room.quorum.verify',
      params,
    );
    return BlindRoomQuorumVerification.fromJson(result);
  }

  /// Promotes an existing local `conversationId` 1-to-1 in place to a bound
  /// `BadTower.js` `Cordinary` blind room (`A1`).
  Future<Map<String, dynamic>> promoteConversationRoom({
    required String conversationId,
    required String stationUrl,
    String? bearerToken,
    bool offline = false,
  }) => _transport
      .executeStructured('client.conversation.execute', <String, dynamic>{
        'action': 'conversation.room.promote_blind',
        'conversationId': conversationId,
        'stationUrl': stationUrl,
        if (bearerToken != null && bearerToken.isNotEmpty)
          'bearerToken': bearerToken,
        if (offline) 'offline': true,
      });

  /// Inspects a conversation's in-place blind-room binding with zero network calls.
  Future<Map<String, dynamic>> conversationRoomBinding(String conversationId) =>
      _transport.executeStructured(
        'client.conversation.execute',
        <String, dynamic>{
          'action': 'conversation.room.blind_binding',
          'conversationId': conversationId,
        },
      );

  /// Bidirectionally syncs a promoted conversation with its bound blind room.
  Future<Map<String, dynamic>> syncConversationRoom({
    required String conversationId,
    int? limit,
  }) => _transport
      .executeStructured('client.conversation.execute', <String, dynamic>{
        'action': 'conversation.room.sync_blind',
        'conversationId': conversationId,
        'limit': ?limit,
      });

  /// Exports a self-contained `licoroom1.<base64url>` peer invite token (`A2`).
  Future<Map<String, dynamic>> invitePeer({
    required String conversationId,
    String? principal,
    String? stationInvitation,
  }) => _transport
      .executeStructured('client.conversation.execute', <String, dynamic>{
        'action': 'conversation.room.invite_peer',
        'conversationId': conversationId,
        if (principal != null && principal.isNotEmpty) 'principal': principal,
        if (stationInvitation != null && stationInvitation.isNotEmpty)
          'stationInvitation': stationInvitation,
      });

  /// Joins a `Prism` room directly via a peer invite token (`A2`, zero Bot-Bridge).
  Future<Map<String, dynamic>> joinPeer({
    required String inviteToken,
    required String principal,
    String? displayName,
    bool offline = false,
  }) => _transport
      .executeStructured('client.conversation.execute', <String, dynamic>{
        'action': 'conversation.room.join_peer',
        'invite': inviteToken,
        'principal': principal,
        if (displayName != null && displayName.isNotEmpty)
          'displayName': displayName,
        'offline': offline,
      });
}
