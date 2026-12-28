/// Value models for Cordinary Layer 1/2 multi-party blind rooms, end-side
/// encrypted snapshots, and t-of-n ML-DSA-87 HITL quorum verification.
library;

/// Local endpoint post-quantum identity for blind rooms (`X25519` + `ML-KEM-768` + `ML-DSA-87`).
final class BlindRoomIdentity {
  const BlindRoomIdentity({
    required this.endpointIdHex,
    required this.x25519PublicHex,
    required this.mlKem768PublicB64,
    required this.mlDsa87PublicB64,
  });

  factory BlindRoomIdentity.fromJson(Map<String, dynamic> json) {
    if (json['ok'] != true) {
      throw const FormatException('blind_room_identity_invalid');
    }
    return BlindRoomIdentity(
      endpointIdHex: _requiredText(json['endpointIdHex']),
      x25519PublicHex: _requiredText(json['x25519PublicHex']),
      mlKem768PublicB64: _requiredText(json['mlKem768PublicB64']),
      mlDsa87PublicB64: _requiredText(json['mlDsa87PublicB64']),
    );
  }

  final String endpointIdHex;
  final String x25519PublicHex;
  final String mlKem768PublicB64;
  final String mlDsa87PublicB64;
}

/// Public member projection of one human or summoned agent in a blind room.
final class BlindRoomMemberSummary {
  const BlindRoomMemberSummary({
    required this.endpointIdHex,
    required this.role,
    required this.memberKind,
    this.keyId,
  });

  factory BlindRoomMemberSummary.fromJson(Map<String, dynamic> json) =>
      BlindRoomMemberSummary(
        endpointIdHex: _requiredText(json['endpointIdHex']),
        role: _text(json['role'], fallback: 'member'),
        memberKind: _text(json['memberKind'], fallback: 'human'),
        keyId: _optionalText(json['keyId']),
      );

  final String endpointIdHex;
  final String role;
  final String memberKind;
  final String? keyId;
}

/// Summary of one locally persisted Cordinary blind room.
final class BlindRoomSummary {
  BlindRoomSummary({
    required this.roomId,
    required this.epoch,
    required this.quorumThreshold,
    required this.memberCount,
    required this.stateRootHex,
    required this.lastSequence,
    required this.eventCount,
    required this.pendingDeltaCount,
    required this.snapshotCount,
    required Iterable<String> headHashes,
    required Iterable<BlindRoomMemberSummary> members,
    this.conversationId,
    this.stationUrl,
  }) : headHashes = List<String>.unmodifiable(headHashes),
       members = List<BlindRoomMemberSummary>.unmodifiable(members);

  factory BlindRoomSummary.fromJson(Map<String, dynamic> json) =>
      BlindRoomSummary(
        roomId: _requiredText(json['roomId']),
        conversationId: _optionalText(json['conversationId']),
        stationUrl: _optionalText(json['stationUrl']),
        epoch: _int(json['epoch']),
        quorumThreshold: _int(json['quorumThreshold'], fallback: 1),
        memberCount: _int(json['memberCount']),
        stateRootHex: _text(json['stateRootHex']),
        lastSequence: _int(json['lastSequence']),
        eventCount: _int(json['eventCount']),
        pendingDeltaCount: _int(json['pendingDeltaCount']),
        snapshotCount: _int(json['snapshotCount']),
        headHashes: _strings(json['headHashes']),
        members: _objects(json['members']).map(BlindRoomMemberSummary.fromJson),
      );

  final String roomId;
  final String? conversationId;
  final String? stationUrl;
  final int epoch;
  final int quorumThreshold;
  final int memberCount;
  final String stateRootHex;
  final int lastSequence;
  final int eventCount;
  final int pendingDeltaCount;
  final int snapshotCount;
  final List<String> headHashes;
  final List<BlindRoomMemberSummary> members;
}

/// Result of `blind_room.status`.
final class BlindRoomStatus {
  BlindRoomStatus({
    required this.endpointIdHex,
    required Iterable<BlindRoomSummary> rooms,
  }) : rooms = List<BlindRoomSummary>.unmodifiable(rooms);

  factory BlindRoomStatus.fromJson(Map<String, dynamic> json) {
    if (json['ok'] != true) {
      throw const FormatException('blind_room_status_invalid');
    }
    final single = json['room'];
    final rooms = single is Map
        ? <BlindRoomSummary>[
            BlindRoomSummary.fromJson(
              single.map((key, value) => MapEntry('$key', value)),
            ),
          ]
        : _objects(json['rooms']).map(BlindRoomSummary.fromJson);
    return BlindRoomStatus(
      endpointIdHex: _requiredText(json['endpointIdHex']),
      rooms: rooms,
    );
  }

  final String endpointIdHex;
  final List<BlindRoomSummary> rooms;
}

/// Result of end-side encrypted snapshot compaction (`blind_room.compact`).
final class BlindRoomSnapshotReceipt {
  const BlindRoomSnapshotReceipt({
    required this.roomId,
    required this.epoch,
    required this.snapshotIdHex,
    required this.prevStateRootHex,
    required this.deltaMerkleRootHex,
    required this.nextStateRootHex,
    required this.snapshotCidHex,
    required this.foldedEventCount,
    required this.syncedToStation,
  });

  factory BlindRoomSnapshotReceipt.fromJson(Map<String, dynamic> json) {
    if (json['ok'] != true) {
      throw const FormatException('blind_room_snapshot_invalid');
    }
    return BlindRoomSnapshotReceipt(
      roomId: _requiredText(json['roomId']),
      epoch: _int(json['epoch']),
      snapshotIdHex: _requiredText(json['snapshotIdHex']),
      prevStateRootHex: _requiredText(json['prevStateRootHex']),
      deltaMerkleRootHex: _requiredText(json['deltaMerkleRootHex']),
      nextStateRootHex: _requiredText(json['nextStateRootHex']),
      snapshotCidHex: _requiredText(json['snapshotCidHex']),
      foldedEventCount: _int(json['foldedEventCount']),
      syncedToStation: json['syncedToStation'] == true,
    );
  }

  final String roomId;
  final int epoch;
  final String snapshotIdHex;
  final String prevStateRootHex;
  final String deltaMerkleRootHex;
  final String nextStateRootHex;
  final String snapshotCidHex;
  final int foldedEventCount;
  final bool syncedToStation;
}

/// Result of `blind_room.quorum.verify`.
final class BlindRoomQuorumVerification {
  BlindRoomQuorumVerification({
    required this.verified,
    required Iterable<String> verifiedSigners,
    required Iterable<String> satisfiedRoles,
  }) : verifiedSigners = List<String>.unmodifiable(verifiedSigners),
       satisfiedRoles = List<String>.unmodifiable(satisfiedRoles);

  factory BlindRoomQuorumVerification.fromJson(Map<String, dynamic> json) {
    if (json['ok'] != true) {
      throw const FormatException('blind_room_quorum_verify_invalid');
    }
    return BlindRoomQuorumVerification(
      verified: json['verified'] == true,
      verifiedSigners: _strings(json['verifiedSigners']),
      satisfiedRoles: _strings(json['satisfiedRoles']),
    );
  }

  final bool verified;
  final List<String> verifiedSigners;
  final List<String> satisfiedRoles;
}

String _text(Object? value, {String fallback = ''}) =>
    value is String && value.trim().isNotEmpty ? value.trim() : fallback;

String? _optionalText(Object? value) {
  final text = value is String ? value.trim() : '';
  return text.isEmpty ? null : text;
}

String _requiredText(Object? value) {
  final text = _optionalText(value);
  if (text == null) {
    throw const FormatException('blind_room_payload_invalid');
  }
  return text;
}

int _int(Object? value, {int fallback = 0}) => value is int ? value : fallback;

Iterable<String> _strings(Object? value) {
  if (value is! List) return const <String>[];
  return value.whereType<String>();
}

Iterable<Map<String, dynamic>> _objects(Object? value) {
  if (value is! List) return const <Map<String, dynamic>>[];
  return value.whereType<Map<Object?, Object?>>().map(
    (item) => item.map((key, entry) => MapEntry('$key', entry)),
  );
}
