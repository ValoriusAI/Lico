import 'dart:async';

import 'package:flutter/material.dart';
import 'package:licoup/src/contracts/meshrix/meshrix_plugin_models.dart';
import 'package:licoup/src/frontend/features/plugin_management/ui/plugin_surface.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';
import 'package:licoup/src/platform/native_client/native_meshrix_plugin_actions.dart';

const String defaultMeshrixGatewayOrigin = 'https://gateway.meshrix.io';

/// Account-bound `Meshrix` plugin projection panel (`A4`).
///
/// Displays ONLY the `1..N` plans exposed by `Meshrix` under the user's
/// cloud-configured account authorization and shows the `cordinary::pactium`
/// verification status against `Meshrix`'s single authoritative `Pactium`
/// plan-tree ledger.
final class MeshrixPluginPanel extends StatefulWidget {
  const MeshrixPluginPanel({
    super.key,
    required this.status,
    this.availablePlans = const <MeshrixPlanSummary>[],
    this.activePlan,
    this.verifications = const <String, MeshrixPactiumVerification>{},
    this.onSyncRoom,
    this.onAttachPlan,
    this.onSelectPlan,
    this.onToggleTask,
    this.onAddTask,
    this.onBind,
    this.onUnbind,
    this.busy = false,
    this.errorMessage,
  });

  final MeshrixPluginStatus status;
  final List<MeshrixPlanSummary> availablePlans;
  final MeshrixPlanDetail? activePlan;
  final Map<String, MeshrixPactiumVerification> verifications;
  final VoidCallback? onSyncRoom;
  final void Function(String planId)? onAttachPlan;
  final void Function(String planId)? onSelectPlan;
  final void Function(String planId, String taskId, String nextStatus)?
  onToggleTask;
  final void Function(String planId, String title)? onAddTask;
  final void Function(String origin, String bearerToken, String? accountLabel)?
  onBind;
  final VoidCallback? onUnbind;
  final bool busy;
  final String? errorMessage;

  @override
  State<MeshrixPluginPanel> createState() => _MeshrixPluginPanelState();
}

final class _MeshrixPluginPanelState extends State<MeshrixPluginPanel> {
  final TextEditingController _originController = TextEditingController(
    text: defaultMeshrixGatewayOrigin,
  );
  final TextEditingController _tokenController = TextEditingController();
  final TextEditingController _labelController = TextEditingController();
  final TextEditingController _addTaskController = TextEditingController();

  @override
  void dispose() {
    _originController.dispose();
    _tokenController.dispose();
    _labelController.dispose();
    _addTaskController.dispose();
    super.dispose();
  }

  void _submitBind() {
    final onBind = widget.onBind;
    if (onBind == null || widget.busy) return;
    final origin = _originController.text.trim();
    final token = _tokenController.text.trim();
    if (origin.isEmpty || token.isEmpty) return;
    final label = _labelController.text.trim();
    onBind(origin, token, label.isEmpty ? null : label);
  }

  void _submitAddTask() {
    final plan = widget.activePlan;
    final onAddTask = widget.onAddTask;
    if (plan == null || onAddTask == null || widget.busy) return;
    final title = _addTaskController.text.trim();
    if (title.isEmpty) return;
    _addTaskController.clear();
    onAddTask(plan.planId, title);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    final status = widget.status;
    final activePlan = widget.activePlan;
    return PluginSurface(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const Icon(Icons.account_tree_outlined, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Meshrix Account Plugin',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: colors.text,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (widget.busy)
                  const Padding(
                    padding: EdgeInsets.only(right: 8),
                    child: SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                if (status.bound && widget.onSyncRoom != null)
                  TextButton.icon(
                    key: const Key('meshrix-plugin-sync'),
                    onPressed: widget.busy ? null : widget.onSyncRoom,
                    icon: const Icon(Icons.sync, size: 16),
                    label: const Text('Sync Plans'),
                  ),
                if (status.bound && widget.onUnbind != null)
                  TextButton(
                    key: const Key('meshrix-plugin-unbind'),
                    onPressed: widget.busy ? null : widget.onUnbind,
                    child: const Text('Disconnect'),
                  ),
              ],
            ),
            if (widget.errorMessage != null &&
                widget.errorMessage!.trim().isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                widget.errorMessage!,
                key: const Key('meshrix-plugin-error'),
                style: TextStyle(fontSize: 12, color: colors.error),
              ),
            ],
            const SizedBox(height: 8),
            if (!status.bound) ...[
              Text(
                'Not bound to a Meshrix account. Connect an authorized account to project 1..N plans into Prism rooms.',
                style: TextStyle(fontSize: 12, color: colors.textMuted),
              ),
              if (widget.onBind != null) ...[
                const SizedBox(height: 10),
                TextField(
                  key: const Key('meshrix-bind-origin-input'),
                  controller: _originController,
                  enabled: !widget.busy,
                  decoration: const InputDecoration(
                    labelText: 'Gateway Origin',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  key: const Key('meshrix-bind-token-input'),
                  controller: _tokenController,
                  enabled: !widget.busy,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Scoped Bearer Token',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('meshrix-bind-label-input'),
                        controller: _labelController,
                        enabled: !widget.busy,
                        decoration: const InputDecoration(
                          labelText: 'Account Label (optional)',
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      key: const Key('meshrix-bind-submit'),
                      onPressed: widget.busy ? null : _submitBind,
                      child: const Text('Connect'),
                    ),
                  ],
                ),
              ],
            ] else ...[
              Text(
                'Origin: ${status.origin ?? ''}'
                '${status.accountLabel != null ? ' (${status.accountLabel})' : ''}'
                ' · Authoritative Pactium Ledger: Meshrix',
                style: TextStyle(fontSize: 12, color: colors.textMuted),
              ),
              if (status.attachedPlans.isNotEmpty) ...[
                const SizedBox(height: 10),
                for (final link in status.attachedPlans)
                  _PlanLinkRow(
                    link: link,
                    verification: widget.verifications[link.planId],
                    textColor: colors.text,
                    mutedColor: colors.textMuted,
                    onTap: widget.onSelectPlan == null
                        ? null
                        : () => widget.onSelectPlan!(link.planId),
                  ),
              ],
              if (widget.availablePlans.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final plan in widget.availablePlans)
                      ActionChip(
                        key: Key('meshrix-attach-${plan.planId}'),
                        label: Text(
                          plan.title.isNotEmpty ? plan.title : plan.planId,
                        ),
                        onPressed: widget.busy
                            ? null
                            : () {
                                if (widget.onSelectPlan != null) {
                                  widget.onSelectPlan!(plan.planId);
                                } else {
                                  widget.onAttachPlan?.call(plan.planId);
                                }
                              },
                      ),
                  ],
                ),
              ],
              if (activePlan != null) ...[
                const SizedBox(height: 12),
                Divider(height: 1, color: colors.line),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Icon(
                      activePlan.verification.verified
                          ? Icons.verified_outlined
                          : Icons.pending_outlined,
                      size: 16,
                      color: activePlan.verification.verified
                          ? colors.success
                          : colors.textMuted,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '${activePlan.title ?? activePlan.planId} · seq=${activePlan.verification.headSeq}',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: colors.text,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                for (final task in activePlan.tasks)
                  _TaskChecklistRow(
                    planId: activePlan.planId,
                    task: task,
                    busy: widget.busy,
                    colors: colors,
                    onToggleTask: widget.onToggleTask,
                  ),
                if (widget.onAddTask != null) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          key: const Key('meshrix-add-task-input'),
                          controller: _addTaskController,
                          enabled: !widget.busy,
                          onSubmitted: (_) => _submitAddTask(),
                          decoration: const InputDecoration(
                            hintText: '新任务标题',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.tonalIcon(
                        key: const Key('meshrix-add-task-submit'),
                        onPressed: widget.busy ? null : _submitAddTask,
                        icon: const Icon(Icons.add, size: 16),
                        label: const Text('+ 添加任务'),
                      ),
                    ],
                  ),
                ],
              ],
            ],
          ],
        ),
      ),
    );
  }
}

final class _TaskChecklistRow extends StatelessWidget {
  const _TaskChecklistRow({
    required this.planId,
    required this.task,
    required this.busy,
    required this.colors,
    required this.onToggleTask,
  });

  final String planId;
  final Map<String, dynamic> task;
  final bool busy;
  final LicoThemeColors colors;
  final void Function(String planId, String taskId, String nextStatus)?
  onToggleTask;

  @override
  Widget build(BuildContext context) {
    final taskId = _taskString(task['id'] ?? task['taskId']);
    final title = _taskString(task['title']);
    final status = _taskString(task['status']).toLowerCase();
    final completed = status == 'completed' || status == 'done';
    final nextStatus = completed ? 'open' : 'completed';
    final displayStatus = status.isEmpty ? 'open' : status;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Checkbox(
            key: Key('meshrix-task-checkbox-$taskId'),
            value: completed,
            onChanged: busy || onToggleTask == null || taskId.isEmpty
                ? null
                : (_) => onToggleTask!(planId, taskId, nextStatus),
          ),
          Expanded(
            child: Text(
              title.isNotEmpty ? title : taskId,
              style: TextStyle(
                fontSize: 12,
                color: completed ? colors.textMuted : colors.text,
                decoration: completed ? TextDecoration.lineThrough : null,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: completed
                  ? colors.success.withAlpha(24)
                  : colors.textMuted.withAlpha(20),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              displayStatus,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: completed ? colors.success : colors.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

final class _PlanLinkRow extends StatelessWidget {
  const _PlanLinkRow({
    required this.link,
    required this.verification,
    required this.textColor,
    required this.mutedColor,
    this.onTap,
  });

  final MeshrixRoomPlanLink link;
  final MeshrixPactiumVerification? verification;
  final Color textColor;
  final Color mutedColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final verified =
        verification?.verified ?? (link.lastVerifiedHeadRoot != null);
    final seq = verification?.headSeq ?? link.lastVerifiedSeq;
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Icon(
            verified ? Icons.verified_outlined : Icons.pending_outlined,
            size: 15,
            color: verified ? Colors.green : mutedColor,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              '${link.planTitle ?? link.planId} · Pactium seq=$seq',
              style: TextStyle(fontSize: 12, color: textColor),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return row;
    return InkWell(onTap: onTap, child: row);
  }
}

/// Non-blocking self-hydrating container mounted inside `AdapterPluginPanel`.
/// Frame-1 shell rendering is never blocked; any load or write failure stays
/// localized inside the card.
final class MeshrixAccountPlanSection extends StatefulWidget {
  const MeshrixAccountPlanSection({super.key, required this.actions});

  final NativeMeshrixPluginActions actions;

  @override
  State<MeshrixAccountPlanSection> createState() =>
      _MeshrixAccountPlanSectionState();
}

final class _MeshrixAccountPlanSectionState
    extends State<MeshrixAccountPlanSection> {
  MeshrixPluginStatus _status = const MeshrixPluginStatus(
    bound: false,
    credentialStored: false,
    trustedSignerCount: 0,
  );
  List<MeshrixPlanSummary> _plans = const <MeshrixPlanSummary>[];
  MeshrixPlanDetail? _activePlan;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_refresh());
    });
  }

  Future<void> _runGuarded(Future<void> Function() op) async {
    if (!mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await op();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'meshrix_operation_failed';
      });
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  Future<void> _refresh() => _runGuarded(() async {
    final status = await widget.actions.status();
    if (!mounted) return;
    _status = status;
    if (!status.bound) {
      _plans = const <MeshrixPlanSummary>[];
      _activePlan = null;
      return;
    }
    final plans = await widget.actions.listPlans();
    if (!mounted) return;
    _plans = plans;
    final selectedId =
        _activePlan?.planId ?? (plans.isNotEmpty ? plans.first.planId : null);
    if (selectedId != null && selectedId.isNotEmpty) {
      final detail = await widget.actions.getPlan(selectedId);
      if (!mounted) return;
      _activePlan = detail;
    }
  });

  Future<void> _bind(String origin, String token, String? label) =>
      _runGuarded(() async {
        final status = await widget.actions.bind(
          origin: origin,
          bearerToken: token,
          accountLabel: label,
        );
        if (!mounted) return;
        _status = status;
        final plans = await widget.actions.listPlans();
        if (!mounted) return;
        _plans = plans;
        if (plans.isNotEmpty) {
          _activePlan = await widget.actions.getPlan(plans.first.planId);
        }
      });

  Future<void> _unbind() => _runGuarded(() async {
    await widget.actions.unbind();
    if (!mounted) return;
    _status = const MeshrixPluginStatus(
      bound: false,
      credentialStored: false,
      trustedSignerCount: 0,
    );
    _plans = const <MeshrixPlanSummary>[];
    _activePlan = null;
  });

  Future<void> _selectPlan(String planId) => _runGuarded(() async {
    final detail = await widget.actions.getPlan(planId);
    if (!mounted) return;
    _activePlan = detail;
  });

  Future<void> _toggleTask(String planId, String taskId, String nextStatus) =>
      _runGuarded(() async {
        final detail = await widget.actions.setTaskStatus(
          planId: planId,
          taskId: taskId,
          status: nextStatus,
        );
        if (!mounted) return;
        _activePlan = detail;
      });

  Future<void> _addTask(String planId, String title) => _runGuarded(() async {
    final detail = await widget.actions.patchPlan(
      planId: planId,
      addTasks: <Object>[title],
    );
    if (!mounted) return;
    _activePlan = detail;
  });

  @override
  Widget build(BuildContext context) {
    return MeshrixPluginPanel(
      status: _status,
      availablePlans: _plans,
      activePlan: _activePlan,
      busy: _busy,
      errorMessage: _error,
      onSyncRoom: _status.bound ? () => unawaited(_refresh()) : null,
      onSelectPlan: _status.bound ? (id) => unawaited(_selectPlan(id)) : null,
      onToggleTask: _status.bound
          ? (planId, taskId, next) =>
                unawaited(_toggleTask(planId, taskId, next))
          : null,
      onAddTask: _status.bound
          ? (planId, title) => unawaited(_addTask(planId, title))
          : null,
      onBind: (origin, token, label) => unawaited(_bind(origin, token, label)),
      onUnbind: _status.bound ? () => unawaited(_unbind()) : null,
    );
  }
}

String _taskString(Object? value) => value is String ? value.trim() : '';
