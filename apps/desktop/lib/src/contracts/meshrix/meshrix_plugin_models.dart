/// Value models for the `Lico` <-> `Meshrix` account-bound plugin (`A4`)
/// verifying plan-tree heads against `Meshrix`'s single authoritative
/// `Pactium` ledger.
library;

final class MeshrixPluginStatus {
  const MeshrixPluginStatus({
    required this.bound,
    required this.credentialStored,
    required this.trustedSignerCount,
    this.origin,
    this.accountLabel,
    this.attachedPlans = const <MeshrixRoomPlanLink>[],
  });

  factory MeshrixPluginStatus.fromJson(Map<String, dynamic> json) {
    final rawPlans = json['attachedPlans'];
    return MeshrixPluginStatus(
      bound: json['bound'] == true,
      credentialStored: json['credentialStored'] == true,
      trustedSignerCount: _int(json['trustedSignerCount']),
      origin: _optionalText(json['origin']),
      accountLabel: _optionalText(json['accountLabel']),
      attachedPlans: rawPlans is List
          ? rawPlans
                .whereType<Map<dynamic, dynamic>>()
                .map(
                  (e) => MeshrixRoomPlanLink.fromJson(
                    Map<String, dynamic>.from(e),
                  ),
                )
                .toList(growable: false)
          : const <MeshrixRoomPlanLink>[],
    );
  }

  final bool bound;
  final bool credentialStored;
  final int trustedSignerCount;
  final String? origin;
  final String? accountLabel;
  final List<MeshrixRoomPlanLink> attachedPlans;
}

final class MeshrixPlanSummary {
  const MeshrixPlanSummary({required this.planId, required this.title});

  factory MeshrixPlanSummary.fromJson(Map<String, dynamic> json) =>
      MeshrixPlanSummary(
        planId: _text(json['planId'] ?? json['id']),
        title: _text(json['title'] ?? json['name']),
      );

  final String planId;
  final String title;
}

final class MeshrixPactiumVerification {
  const MeshrixPactiumVerification({
    required this.singleAuthoritativeLedger,
    required this.headSeq,
    required this.verified,
    required this.receiptVerified,
    required this.envelopeVerified,
    required this.merkleVerified,
    required this.trustedSignerCount,
    this.headRoot,
  });

  factory MeshrixPactiumVerification.fromJson(Map<String, dynamic> json) =>
      MeshrixPactiumVerification(
        singleAuthoritativeLedger: _text(
          json['singleAuthoritativeLedger'] ?? 'meshrix',
        ),
        headSeq: _int(json['headSeq']),
        verified: json['verified'] == true,
        receiptVerified: json['receiptVerified'] == true,
        envelopeVerified: json['envelopeVerified'] == true,
        merkleVerified: json['merkleVerified'] == true,
        trustedSignerCount: _int(json['trustedSignerCount']),
        headRoot: _optionalText(json['headRoot']),
      );

  final String singleAuthoritativeLedger;
  final int headSeq;
  final bool verified;
  final bool receiptVerified;
  final bool envelopeVerified;
  final bool merkleVerified;
  final int trustedSignerCount;
  final String? headRoot;
}

final class MeshrixRoomPlanLink {
  const MeshrixRoomPlanLink({
    required this.conversationId,
    required this.planId,
    required this.meshrixOrigin,
    required this.lastVerifiedSeq,
    this.planTitle,
    this.lastVerifiedHeadRoot,
  });

  factory MeshrixRoomPlanLink.fromJson(Map<String, dynamic> json) =>
      MeshrixRoomPlanLink(
        conversationId: _text(json['conversationId']),
        planId: _text(json['planId']),
        meshrixOrigin: _text(json['meshrixOrigin']),
        lastVerifiedSeq: _int(json['lastVerifiedSeq']),
        planTitle: _optionalText(json['planTitle']),
        lastVerifiedHeadRoot: _optionalText(json['lastVerifiedHeadRoot']),
      );

  final String conversationId;
  final String planId;
  final String meshrixOrigin;
  final int lastVerifiedSeq;
  final String? planTitle;
  final String? lastVerifiedHeadRoot;
}

final class MeshrixPlanDetail {
  const MeshrixPlanDetail({
    required this.planId,
    required this.origin,
    required this.tasks,
    required this.verification,
    this.title,
  });

  factory MeshrixPlanDetail.fromJson(Map<String, dynamic> json) {
    final rawTasks = json['tasks'];
    final verificationRaw = json['pactiumVerification'];
    return MeshrixPlanDetail(
      planId: _text(json['planId']),
      origin: _text(json['origin']),
      title: _optionalText(json['title']),
      tasks: rawTasks is List
          ? rawTasks
                .whereType<Map<dynamic, dynamic>>()
                .map(Map<String, dynamic>.from)
                .toList(growable: false)
          : const <Map<String, dynamic>>[],
      verification: verificationRaw is Map
          ? MeshrixPactiumVerification.fromJson(
              Map<String, dynamic>.from(verificationRaw),
            )
          : const MeshrixPactiumVerification(
              singleAuthoritativeLedger: 'meshrix',
              headSeq: 0,
              verified: false,
              receiptVerified: false,
              envelopeVerified: false,
              merkleVerified: false,
              trustedSignerCount: 0,
            ),
    );
  }

  final String planId;
  final String origin;
  final String? title;
  final List<Map<String, dynamic>> tasks;
  final MeshrixPactiumVerification verification;
}

String _text(Object? value) => value is String ? value.trim() : '';

String? _optionalText(Object? value) {
  final text = _text(value);
  return text.isEmpty ? null : text;
}

int _int(Object? value) => value is int ? value : 0;
