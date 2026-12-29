enum StationProbeOutcomeKind {
  ready,
  customCaRequired,
  customCaInvalid,
  unreachable,
  notStation,
}

/// Discovered connection and admission requirements of a Cordinary/BadTower
/// station URL.
final class StationProbeResult {
  const StationProbeResult({
    required this.kind,
    required this.stationUrl,
    this.requiresInvitation = true,
    this.requiresCustomCa = false,
    this.customCaVerified = false,
    this.prefilledInvitation = '',
  });

  final StationProbeOutcomeKind kind;
  final String stationUrl;
  final bool requiresInvitation;
  final bool requiresCustomCa;
  final bool customCaVerified;

  /// Optional invitation token extracted from a share URL or advertised by an
  /// open-admission station endpoint.
  final String prefilledInvitation;

  bool get succeeded =>
      kind == StationProbeOutcomeKind.ready ||
      kind == StationProbeOutcomeKind.customCaRequired;
}

abstract interface class StationProbeGateway {
  Future<StationProbeResult> probe({required String stationUrl, String? caPem});
}
