import 'package:flutter/material.dart';
import 'package:licoup/src/contracts/meshrix/meshrix_plugin_models.dart';
import 'package:licoup/src/frontend/features/plugin_management/ui/plugin_surface.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';

/// Account-bound `Meshrix` plugin projection panel (`A4`).
///
/// Displays ONLY the `1..N` plans exposed by `Meshrix` under the user's
/// cloud-configured account authorization and shows the `cordinary::pactium`
/// verification status against `Meshrix`'s single authoritative `Pactium`
/// plan-tree ledger.
final class MeshrixPluginPanel extends StatelessWidget {
  const MeshrixPluginPanel({
    super.key,
    required this.status,
    this.availablePlans = const <MeshrixPlanSummary>[],
    this.verifications = const <String, MeshrixPactiumVerification>{},
    this.onSyncRoom,
    this.onAttachPlan,
    this.onUnbind,
  });

  final MeshrixPluginStatus status;
  final List<MeshrixPlanSummary> availablePlans;
  final Map<String, MeshrixPactiumVerification> verifications;
  final VoidCallback? onSyncRoom;
  final void Function(String planId)? onAttachPlan;
  final VoidCallback? onUnbind;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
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
                  ),
                ),
                if (status.bound && onSyncRoom != null)
                  TextButton.icon(
                    key: const Key('meshrix-plugin-sync'),
                    onPressed: onSyncRoom,
                    icon: const Icon(Icons.sync, size: 16),
                    label: const Text('Sync Plans'),
                  ),
                if (status.bound && onUnbind != null)
                  TextButton(
                    key: const Key('meshrix-plugin-unbind'),
                    onPressed: onUnbind,
                    child: const Text('Disconnect'),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            if (!status.bound)
              Text(
                'Not bound to a Meshrix account. Connect an authorized account to project 1..N plans into Prism rooms.',
                style: TextStyle(fontSize: 12, color: colors.textMuted),
              )
            else ...[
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
                    verification: verifications[link.planId],
                    textColor: colors.text,
                    mutedColor: colors.textMuted,
                  ),
              ],
              if (availablePlans.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final plan in availablePlans)
                      ActionChip(
                        key: Key('meshrix-attach-${plan.planId}'),
                        label: Text(
                          plan.title.isNotEmpty ? plan.title : plan.planId,
                        ),
                        onPressed: onAttachPlan == null
                            ? null
                            : () => onAttachPlan!(plan.planId),
                      ),
                  ],
                ),
              ],
            ],
          ],
        ),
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
  });

  final MeshrixRoomPlanLink link;
  final MeshrixPactiumVerification? verification;
  final Color textColor;
  final Color mutedColor;

  @override
  Widget build(BuildContext context) {
    final verified =
        verification?.verified ?? (link.lastVerifiedHeadRoot != null);
    final seq = verification?.headSeq ?? link.lastVerifiedSeq;
    return Padding(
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
  }
}
