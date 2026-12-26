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
}
