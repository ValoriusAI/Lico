import 'package:licoup/src/contracts/meshrix/meshrix_plugin_models.dart';
import 'package:licoup/src/platform/native_client/native_cli_ports.dart';

/// Typed JSON-RPC 2.0 client actions for the `Lico` <-> `Meshrix` account-bound
/// plugin (`plugin.meshrix.*`). Verifies plan-tree heads directly against
/// `Meshrix`'s single authoritative `Pactium` ledger without creating a second
/// ledger inside Lico or BadTower.
final class NativeMeshrixPluginActions {
  const NativeMeshrixPluginActions({
    required NativeStdioRpcTransport stdioRpcTransport,
  }) : _transport = stdioRpcTransport;

  final NativeStdioRpcTransport _transport;

  Future<MeshrixPluginStatus> bind({
    required String origin,
    required String bearerToken,
    String? accountLabel,
    List<Map<String, dynamic>> trustedSigners = const <Map<String, dynamic>>[],
    bool discoverSigners = true,
  }) async {
    final result = await _transport.executeStructured(
      'plugin.meshrix.bind',
      <String, dynamic>{
        'origin': origin,
        'bearerToken': bearerToken,
        if (accountLabel != null && accountLabel.isNotEmpty)
          'accountLabel': accountLabel,
        if (trustedSigners.isNotEmpty) 'trustedSigners': trustedSigners,
        if (trustedSigners.isEmpty && discoverSigners) 'discoverSigners': true,
      },
    );
    return MeshrixPluginStatus.fromJson(result);
  }

  Future<MeshrixPluginStatus> status({String? conversationId}) async {
    final result = await _transport
        .executeStructured('plugin.meshrix.status', <String, dynamic>{
          if (conversationId != null && conversationId.isNotEmpty)
            'conversationId': conversationId,
        });
    return MeshrixPluginStatus.fromJson(result);
  }

  Future<bool> unbind() async {
    final result = await _transport.executeStructured(
      'plugin.meshrix.unbind',
      const <String, dynamic>{},
    );
    return result['removed'] == true;
  }

  Future<List<MeshrixPlanSummary>> listPlans() async {
    final result = await _transport.executeStructured(
      'plugin.meshrix.plans',
      const <String, dynamic>{},
    );
    final raw = result['plans'];
    if (raw is! List) return const <MeshrixPlanSummary>[];
    return raw
        .whereType<Map<dynamic, dynamic>>()
        .map((e) => MeshrixPlanSummary.fromJson(Map<String, dynamic>.from(e)))
        .toList(growable: false);
  }

  Future<MeshrixPlanDetail> getPlan(String planId) async {
    final result = await _transport.executeStructured(
      'plugin.meshrix.plan_get',
      <String, dynamic>{'planId': planId},
    );
    return MeshrixPlanDetail.fromJson(result);
  }

  Future<MeshrixPlanDetail> upsertPlan({
    required String planId,
    String? title,
    String? description,
    String? status,
    List<Object> tasks = const <Object>[],
  }) async {
    final result = await _transport
        .executeStructured('plugin.meshrix.plan_upsert', <String, dynamic>{
          'planId': planId,
          if (title != null && title.isNotEmpty) 'title': title,
          if (description != null && description.isNotEmpty)
            'description': description,
          if (status != null && status.isNotEmpty) 'status': status,
          if (tasks.isNotEmpty) 'tasks': tasks,
        });
    return MeshrixPlanDetail.fromJson(result);
  }

  Future<MeshrixPlanDetail> patchPlan({
    required String planId,
    String? title,
    String? description,
    String? status,
    List<Object> addTasks = const <Object>[],
    List<String> completeTasks = const <String>[],
  }) async {
    final result = await _transport
        .executeStructured('plugin.meshrix.plan_patch', <String, dynamic>{
          'planId': planId,
          if (title != null && title.isNotEmpty) 'title': title,
          if (description != null && description.isNotEmpty)
            'description': description,
          if (status != null && status.isNotEmpty) 'status': status,
          if (addTasks.isNotEmpty) 'addTasks': addTasks,
          if (completeTasks.isNotEmpty) 'completeTasks': completeTasks,
        });
    return MeshrixPlanDetail.fromJson(result);
  }

  Future<MeshrixPlanDetail> setTaskStatus({
    required String planId,
    required String taskId,
    required String status,
  }) async {
    final result = await _transport.executeStructured(
      'plugin.meshrix.task_set',
      <String, dynamic>{'planId': planId, 'taskId': taskId, 'status': status},
    );
    return MeshrixPlanDetail.fromJson(result);
  }

  Future<List<MeshrixRoomPlanLink>> attachPlansToRoom({
    required String conversationId,
    required List<String> planIds,
    String? title,
  }) async {
    final result = await _transport
        .executeStructured('plugin.meshrix.room_attach', <String, dynamic>{
          'conversationId': conversationId,
          'planIds': planIds,
          if (title != null && title.isNotEmpty) 'title': title,
        });
    final raw = result['attached'];
    if (raw is! List) return const <MeshrixRoomPlanLink>[];
    return raw
        .whereType<Map<dynamic, dynamic>>()
        .map((e) => MeshrixRoomPlanLink.fromJson(Map<String, dynamic>.from(e)))
        .toList(growable: false);
  }

  Future<List<MeshrixRoomPlanLink>> roomLinks(String conversationId) async {
    final result = await _transport.executeStructured(
      'plugin.meshrix.room_links',
      <String, dynamic>{'conversationId': conversationId},
    );
    final raw = result['links'];
    if (raw is! List) return const <MeshrixRoomPlanLink>[];
    return raw
        .whereType<Map<dynamic, dynamic>>()
        .map((e) => MeshrixRoomPlanLink.fromJson(Map<String, dynamic>.from(e)))
        .toList(growable: false);
  }

  Future<Map<String, dynamic>> syncRoomPlans({
    required String conversationId,
    String? planId,
    bool projectBlackboard = true,
  }) => _transport
      .executeStructured('plugin.meshrix.room_sync', <String, dynamic>{
        'conversationId': conversationId,
        if (planId != null && planId.isNotEmpty) 'planId': planId,
        'projectBlackboard': projectBlackboard,
      });
}
