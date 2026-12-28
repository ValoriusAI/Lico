import 'dart:convert';

import 'package:licoup/src/contracts/target_candidate.dart';
import 'package:licoup/src/contracts/target_management.dart';
import 'package:licoup/src/platform/storage/client_json_document_store.dart';

/// Persists the last successful local agent discovery snapshot so the Agents
/// sidebar can paint immediately on the next launch without waiting for scan.
abstract class ScannedTargetsCacheStore implements TargetSnapshotRepository {
  const ScannedTargetsCacheStore();

  @override
  Future<List<TargetCandidate>> load(Object portableData);

  @override
  Future<void> save(Object portableData, List<TargetCandidate> targets);
}

class PlatformScannedTargetsCacheStore implements ScannedTargetsCacheStore {
  const PlatformScannedTargetsCacheStore({
    ClientJsonDocumentStore jsonStore = const ClientJsonDocumentStore(),
  }) : _jsonStore = jsonStore;

  static const _fileName = 'scanned-targets-cache.json';

  final ClientJsonDocumentStore _jsonStore;

  @override
  Future<List<TargetCandidate>> load(Object portableData) async {
    final decoded = await _jsonStore.read(portableData, _fileName);
    if (decoded is! Map) {
      return const [];
    }
    // v2: runtime.message.send no longer requires parity evidence, so cached
    // capability snapshots from older semantics must be refreshed once.
    if (decoded['schemaVersion'] != 2) {
      return const [];
    }
    final raw = decoded['candidates'];
    if (raw is! List) {
      return const [];
    }
    final result = <TargetCandidate>[];
    final seen = <String>{};
    for (final item in raw) {
      if (item is! Map) {
        continue;
      }
      final candidateJson = Map<String, dynamic>.from(item);
      // VM connection metadata belongs only to the canonical manual-target
      // store. Never rehydrate it from this paint-fast discovery cache, even
      // if an older or externally modified cache contains such an entry.
      if (candidateJson['location'] == 'virtual-machine' ||
          candidateJson.containsKey('runtimeConnection')) {
        continue;
      }
      // A cache is paint-fast metadata, not executable authority. Do not stat
      // cached paths here: they may point at macOS-protected user folders or
      // network volumes and trigger privacy prompts during app startup. The
      // mandatory background rescan restores a current executable binding.
      candidateJson.remove('binaryPath');
      if (candidateJson['supportedActions'] is List) {
        candidateJson['supportedActions'] =
            (candidateJson['supportedActions'] as List)
                .where((action) => action != 'runtime.message.send')
                .toList(growable: false);
      }
      if (!candidateJson.containsKey('modelCatalog') &&
          candidateJson['modelCatalogSummary'] is Map) {
        final summary = Map<String, dynamic>.from(
          candidateJson['modelCatalogSummary'] as Map,
        );
        candidateJson['modelCatalog'] = <String, dynamic>{
          if (summary['status'] != null) 'status': summary['status'],
          if (summary['defaultModel'] != null)
            'defaultModel': summary['defaultModel'],
          if (summary['sources'] is List) 'sources': summary['sources'],
          if (summary['modelCount'] is int) 'modelCount': summary['modelCount'],
          if (summary['revision'] is String) 'revision': summary['revision'],
        };
      }
      final candidate = TargetCandidate.fromJson(candidateJson);
      final id = candidate.target.trim();
      if (id.isEmpty || !candidate.visibleInClient || !seen.add(id)) {
        continue;
      }
      result.add(candidate);
    }
    return List.unmodifiable(result);
  }

  @override
  Future<void> save(Object portableData, List<TargetCandidate> targets) {
    final candidates = <Map<String, dynamic>>[];
    final seen = <String>{};
    for (final target in targets) {
      final id = target.target.trim();
      if (id.isEmpty ||
          !target.visibleInClient ||
          target.isVirtualMachine ||
          !seen.add(id)) {
        continue;
      }
      final serialized = Map<String, dynamic>.from(target.toJson());
      final catalog = serialized.remove('modelCatalog');
      if (catalog is Map && catalog.isNotEmpty) {
        serialized['modelCatalogSummary'] = _summarizeModelCatalog(
          Map<String, dynamic>.from(catalog),
        );
      }
      candidates.add(serialized);
    }
    return _jsonStore.write(portableData, _fileName, {
      'schemaVersion': 2,
      'savedAt': DateTime.now().toUtc().toIso8601String(),
      'candidates': candidates,
    }, lock: true);
  }

  static Map<String, dynamic> _summarizeModelCatalog(
    Map<String, dynamic> catalog,
  ) {
    final models = catalog['models'];
    final modelCount = models is List
        ? models.length
        : (catalog['modelCount'] is int ? catalog['modelCount'] as int : 0);
    final revision = catalog['revision'] is String
        ? catalog['revision'] as String
        : _fnv1a64Hex(utf8.encode(jsonEncode(catalog)));
    return <String, dynamic>{
      'status': catalog['status'] ?? (modelCount > 0 ? 'available' : 'empty'),
      'modelCount': modelCount,
      if (catalog['defaultModel'] is String &&
          (catalog['defaultModel'] as String).isNotEmpty)
        'defaultModel': catalog['defaultModel'],
      if (catalog['sources'] is List) 'sources': catalog['sources'],
      'revision': revision,
    };
  }

  static String _fnv1a64Hex(List<int> bytes) {
    // 64-bit FNV-1a using two 32-bit halves? Dart VM integers are 64-bit
    // signed two's complement, which handles wrapping XOR/multiply natively.
    var hash = 0xcbf29ce484222325;
    for (final byte in bytes) {
      hash ^= byte & 0xff;
      hash = (hash * 0x100000001b3) & 0xffffffffffffffff;
    }
    return hash.toUnsigned(64).toRadixString(16).padLeft(16, '0');
  }
}
