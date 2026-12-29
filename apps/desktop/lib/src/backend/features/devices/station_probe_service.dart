import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:licoup/src/contracts/devices/station_probe_models.dart';

/// Parses and normalizes a user-entered station URL, extracting any embedded
/// `btm1.` invitation token carried in query parameters or the URL fragment.
({String stationUrl, String invitation})? normalizeStationInput(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  final uri = Uri.tryParse(trimmed);
  if (uri == null || uri.scheme != 'https' || uri.host.trim().isEmpty) {
    return null;
  }

  var extractedInvitation = '';
  for (final key in const ['invitation', 'invite', 'token', 'code']) {
    final candidate = (uri.queryParameters[key] ?? '').trim();
    if (candidate.startsWith('btm1.')) {
      extractedInvitation = candidate;
      break;
    }
  }
  if (extractedInvitation.isEmpty) {
    final fragment = uri.fragment.trim();
    if (fragment.startsWith('btm1.')) {
      extractedInvitation = fragment;
    } else if (fragment.contains('=')) {
      final fragParams = Uri.splitQueryString(fragment);
      for (final key in const ['invitation', 'invite', 'token', 'code']) {
        final candidate = (fragParams[key] ?? '').trim();
        if (candidate.startsWith('btm1.')) {
          extractedInvitation = candidate;
          break;
        }
      }
    }
  }

  var cleanPath = uri.path;
  while (cleanPath.length > 1 && cleanPath.endsWith('/')) {
    cleanPath = cleanPath.substring(0, cleanPath.length - 1);
  }
  if (cleanPath == '/') cleanPath = '';

  final cleanUri = Uri(
    scheme: 'https',
    host: uri.host,
    port: uri.hasPort ? uri.port : null,
    path: cleanPath,
  );
  return (stationUrl: cleanUri.toString(), invitation: extractedInvitation);
}

/// Probes a live BadTower / Cordinary station over HTTPS to discover:
/// 1. Whether the OS WebPKI trust store already trusts the station's TLS
///    certificate, or whether a private/self-signed root CA PEM is required;
/// 2. Whether the station requires an invitation token (`401`/`403` on
///    `/v1/native/version`) or allows open admission.
final class HttpStationProbeService implements StationProbeGateway {
  const HttpStationProbeService({
    this.timeout = const Duration(seconds: 6),
    HttpClient Function(SecurityContext? context)? httpClientFactory,
  }) : _httpClientFactory = httpClientFactory;

  static const int _maxCaBytes = 64 * 1024;
  static const int _maxProbeBodyBytes = 16 * 1024;

  final Duration timeout;
  final HttpClient Function(SecurityContext? context)? _httpClientFactory;

  @override
  Future<StationProbeResult> probe({
    required String stationUrl,
    String? caPem,
  }) async {
    final normalized = normalizeStationInput(stationUrl);
    if (normalized == null) {
      return StationProbeResult(
        kind: StationProbeOutcomeKind.notStation,
        stationUrl: stationUrl.trim(),
      );
    }
    final baseUrl = normalized.stationUrl;
    final trimmedCa = caPem?.trim() ?? '';
    SecurityContext? securityContext;
    if (trimmedCa.isNotEmpty) {
      if (trimmedCa.length > _maxCaBytes ||
          !trimmedCa.contains('-----BEGIN CERTIFICATE-----')) {
        return StationProbeResult(
          kind: StationProbeOutcomeKind.customCaInvalid,
          stationUrl: baseUrl,
          requiresCustomCa: true,
          prefilledInvitation: normalized.invitation,
        );
      }
      try {
        securityContext = SecurityContext(withTrustedRoots: false)
          ..setTrustedCertificatesBytes(utf8.encode(trimmedCa));
      } on TlsException {
        return StationProbeResult(
          kind: StationProbeOutcomeKind.customCaInvalid,
          stationUrl: baseUrl,
          requiresCustomCa: true,
          prefilledInvitation: normalized.invitation,
        );
      }
    }

    final client = _httpClientFactory != null
        ? _httpClientFactory(securityContext)
        : HttpClient(context: securityContext);
    client.connectionTimeout = timeout;
    client.idleTimeout = const Duration(seconds: 4);

    try {
      final health = await _get(client, '$baseUrl/healthz');
      final version = await _get(client, '$baseUrl/v1/native/version');

      final healthOk = health.statusCode == 200;
      final requiresAuth =
          version.statusCode == 401 || version.statusCode == 403;
      final openVersionOk = version.statusCode == 200;

      if (!healthOk && !requiresAuth && !openVersionOk) {
        return StationProbeResult(
          kind: StationProbeOutcomeKind.notStation,
          stationUrl: baseUrl,
          requiresCustomCa: trimmedCa.isNotEmpty,
          customCaVerified: trimmedCa.isNotEmpty,
          prefilledInvitation: normalized.invitation,
        );
      }

      var prefilled = normalized.invitation;
      var requiresInvitation = requiresAuth;
      if (openVersionOk && version.body.trimLeft().startsWith('{')) {
        try {
          final decoded = jsonDecode(version.body);
          if (decoded is Map) {
            final publicInvite =
                (decoded['publicInvitation'] ?? decoded['invitation'] ?? '')
                    .toString()
                    .trim();
            if (publicInvite.startsWith('btm1.') && prefilled.isEmpty) {
              prefilled = publicInvite;
            }
            if (decoded['requiresInvitation'] is bool) {
              requiresInvitation = decoded['requiresInvitation'] as bool;
            }
          }
        } on FormatException {
          // Non-JSON version body is valid (`1.0`).
        }
      }

      return StationProbeResult(
        kind: StationProbeOutcomeKind.ready,
        stationUrl: baseUrl,
        requiresInvitation: requiresInvitation,
        requiresCustomCa: trimmedCa.isNotEmpty,
        customCaVerified: trimmedCa.isNotEmpty,
        prefilledInvitation: prefilled,
      );
    } on HandshakeException {
      return StationProbeResult(
        kind: trimmedCa.isEmpty
            ? StationProbeOutcomeKind.customCaRequired
            : StationProbeOutcomeKind.customCaInvalid,
        stationUrl: baseUrl,
        requiresCustomCa: true,
        prefilledInvitation: normalized.invitation,
      );
    } on TlsException {
      return StationProbeResult(
        kind: trimmedCa.isEmpty
            ? StationProbeOutcomeKind.customCaRequired
            : StationProbeOutcomeKind.customCaInvalid,
        stationUrl: baseUrl,
        requiresCustomCa: true,
        prefilledInvitation: normalized.invitation,
      );
    } on SocketException {
      return StationProbeResult(
        kind: StationProbeOutcomeKind.unreachable,
        stationUrl: baseUrl,
        requiresCustomCa: trimmedCa.isNotEmpty,
        prefilledInvitation: normalized.invitation,
      );
    } on TimeoutException {
      return StationProbeResult(
        kind: StationProbeOutcomeKind.unreachable,
        stationUrl: baseUrl,
        requiresCustomCa: trimmedCa.isNotEmpty,
        prefilledInvitation: normalized.invitation,
      );
    } on HttpException {
      return StationProbeResult(
        kind: StationProbeOutcomeKind.unreachable,
        stationUrl: baseUrl,
        requiresCustomCa: trimmedCa.isNotEmpty,
        prefilledInvitation: normalized.invitation,
      );
    } on Object {
      return StationProbeResult(
        kind: StationProbeOutcomeKind.unreachable,
        stationUrl: baseUrl,
        requiresCustomCa: trimmedCa.isNotEmpty,
        prefilledInvitation: normalized.invitation,
      );
    } finally {
      client.close(force: true);
    }
  }

  Future<({int statusCode, String body})> _get(
    HttpClient client,
    String rawUri,
  ) async {
    final request = await client.getUrl(Uri.parse(rawUri)).timeout(timeout);
    request.followRedirects = true;
    request.maxRedirects = 3;
    final response = await request.close().timeout(timeout);
    final chunks = <int>[];
    await for (final chunk in response.timeout(timeout)) {
      final remaining = _maxProbeBodyBytes - chunks.length;
      if (remaining <= 0) break;
      if (chunk.length <= remaining) {
        chunks.addAll(chunk);
      } else {
        chunks.addAll(chunk.sublist(0, remaining));
        break;
      }
    }
    return (
      statusCode: response.statusCode,
      body: utf8.decode(chunks, allowMalformed: true),
    );
  }
}
