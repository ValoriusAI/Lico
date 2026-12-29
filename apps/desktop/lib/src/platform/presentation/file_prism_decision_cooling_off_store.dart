import 'package:licoup/src/contracts/presentation/prism_decision_cooling_off_preference.dart';
import 'package:licoup/src/platform/storage/client_json_document_store.dart';
import 'package:licoup/src/platform/storage/portable_data_root.dart';

/// File-backed storage for [PrismDecisionCoolingOffPreference] under the
/// portable client directory.
final class FilePrismDecisionCoolingOffStore {
  const FilePrismDecisionCoolingOffStore([
    this._documents = const ClientJsonDocumentStore(),
  ]);

  static const String fileName = 'prism-decision-cooling-off.json';

  final ClientJsonDocumentStore _documents;

  Future<PrismDecisionCoolingOffPreference> load(PortableDataRoot root) async {
    try {
      final raw = await _documents.read(root, fileName);
      return PrismDecisionCoolingOffPreference.fromJson(raw);
    } on Object {
      return PrismDecisionCoolingOffPreference.defaults;
    }
  }

  Future<void> save(
    PortableDataRoot root,
    PrismDecisionCoolingOffPreference preference,
  ) => _documents.write(root, fileName, preference.toJson(), lock: true);
}
