import 'package:licoup/src/contracts/presentation/messaging_unread_cursors.dart';
import 'package:licoup/src/platform/storage/client_json_document_store.dart';

final class PlatformMessagingUnreadCursorStore {
  const PlatformMessagingUnreadCursorStore({
    ClientJsonDocumentStore jsonStore = const ClientJsonDocumentStore(),
  }) : _jsonStore = jsonStore;

  static const _fileName = 'messaging-unread-cursors.json';
  static const _schemaVersion = 3;
  final ClientJsonDocumentStore _jsonStore;

  Future<MessagingUnreadCursorSnapshot?> load(Object portableData) async {
    final document = _current(
      await _jsonStore.readCurrent(portableData, _fileName),
    );
    if (document == null) return null;
    final raw = document['cursors'] as Map<String, dynamic>;
    final cursors = <String, int>{};
    for (final entry in raw.entries) {
      final id = entry.key;
      final value = entry.value;
      if (id.trim().isNotEmpty && value is int && value >= 0) {
        cursors[id.trim()] = value;
      }
    }
    return MessagingUnreadCursorSnapshot(cursors: Map.unmodifiable(cursors));
  }

  Future<Map<String, int>> save(
    Object portableData,
    Map<String, int> cursors,
  ) async {
    final resolved = <String, int>{
      for (final entry in cursors.entries)
        if (entry.key.trim().isNotEmpty && entry.value >= 0)
          entry.key.trim(): entry.value,
    };
    await _jsonStore.write(
      portableData,
      _fileName,
      null,
      updateLocked: (current) => {
        ...?_current(current),
        'schemaVersion': _schemaVersion,
        'cursors': resolved,
      },
    );
    return Map.unmodifiable(resolved);
  }

  // Older cursors include passive reads. Leave incompatible files untouched
  // and let the tracker keep this session's changes in memory.
  Map<String, dynamic>? _current(Object? decoded) {
    if (decoded == null) return null;
    if (decoded is! Map<String, dynamic> ||
        decoded['schemaVersion'] != _schemaVersion) {
      throw StateError('messaging_unread_cursors_requires_startup_migration');
    }
    if (decoded['cursors'] is! Map) {
      throw const FormatException('invalid_unread_cursors');
    }
    return decoded;
  }
}
