import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/contracts/system_uninstall.dart';
import 'package:licoup/src/frontend/features/settings/ui/resource_usage_shared.dart';
import 'package:licoup/src/frontend/features/settings/ui/settings_control_metrics.dart';
import 'package:licoup/src/frontend/l10n/lico_strings.dart';
import 'package:licoup/src/frontend/shared/ui/apple_buttons.dart';
import 'package:licoup/src/frontend/shared/ui/continuous_stroke.dart';
import 'package:licoup/src/frontend/shared/ui/lico_radius.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';
import 'package:licoup/src/presentation/settings/settings_providers.dart';

final class UninstallButton extends ConsumerWidget {
  const UninstallButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => OutlinedButton.icon(
    key: const Key('settings-uninstall'),
    icon: const Icon(Icons.delete_outline, size: DsUninstallButton.iconSize),
    label: Text(LicoStrings.of(context).uninstallTitle),
    onPressed: () {
      final preview = ref.read(previewUninstallProvider);
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _Checklist(preview),
      );
    },
  );
}

class _Checklist extends StatefulWidget {
  const _Checklist(this.preview);
  final PreviewUninstall preview;

  @override
  State<_Checklist> createState() => _ChecklistState();
}

class _ChecklistState extends State<_Checklist> {
  late Future<UninstallPreview> _preview = widget.preview();
  final _selected = {
    for (final group in UninstallGroup.values)
      if (!group.retained) group,
  };
  bool _busy = false;
  bool? _cleaned;

  Future<void> _confirm(UninstallPreview plan, {required bool legacy}) async {
    if (_busy) return;
    final strings = LicoStrings.of(context);
    final zh = strings.isChinese;
    final title = legacy ? strings.uninstallLegacy : strings.uninstallAction;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        key: const Key('uninstall-confirmation'),
        title: Text(title),
        scrollable: true,
        content: SizedBox(
          width: DsChecklist.confirmAcceptedContentWidth,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                legacy
                    ? (zh
                          ? '仅将以下旧版项目移到废纸篓。保留当前 Lico、对话和凭据。'
                          : 'Move only these old items to Trash. Keep Lico, conversations and credentials.')
                    : (zh
                          ? 'Lico 将停止运行并清理以下类别。删除的数据无法恢复。'
                          : 'Lico will stop and remove the following categories. Deleted data cannot be recovered.'),
              ),
              const SizedBox(height: DsChecklist.confirmAcceptedContentHeight),
              if (legacy)
                for (final path in plan.legacyPaths) Text(path)
              else
                for (final group in _selected)
                  Text('• ${_label(strings, group)}'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(strings.cancel),
          ),
          FilledButton(
            key: const Key('uninstall-confirm'),
            style: FilledButton.styleFrom(
              backgroundColor: context.licoColors.error,
              backgroundBuilder: AppleControlButtons.flatBackground,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              legacy
                  ? (zh ? '移到废纸篓' : 'Move to Trash')
                  : (zh ? '确认卸载' : 'Confirm Uninstall'),
            ),
          ),
        ],
      ),
    );
    if (!mounted || accepted != true) return;
    setState(() => _busy = true);
    if (!legacy) {
      Navigator.pop(context);
      plan.uninstall!((
        personal: _selected.contains(UninstallGroup.conversations),
        credentials: _selected.contains(UninstallGroup.credentials),
      ));
      return;
    }
    try {
      await plan.cleanLegacy!();
      _cleaned = true;
    } on Object {
      _cleaned = false;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _selected.removeWhere((group) => group.retained);
      _preview = widget.preview();
    });
  }

  @override
  Widget build(BuildContext context) {
    final strings = LicoStrings.of(context);
    final zh = strings.isChinese;
    return FutureBuilder<UninstallPreview>(
      future: _preview,
      builder: (context, snapshot) {
        final plan = snapshot.connectionState == ConnectionState.done
            ? snapshot.data
            : null;
        return PopScope(
          canPop: !_busy,
          child: AlertDialog(
            title: Text(strings.uninstallTitle),
            scrollable: true,
            content: SizedBox(
              width: DsChecklist.contentWidth,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (snapshot.hasError)
                    TextButton(
                      onPressed: () =>
                          setState(() => _preview = widget.preview()),
                      child: Text(strings.retry),
                    )
                  else if (plan == null || _busy)
                    const LinearProgressIndicator()
                  else ...[
                    if (_cleaned != null)
                      Text(
                        _cleaned!
                            ? (zh
                                  ? '旧版项目已移到废纸篓。'
                                  : 'Legacy items moved to Trash.')
                            : (zh
                                  ? '清理未完成，请检查剩余项目。'
                                  : 'Cleanup did not finish. Review remaining items.'),
                      ),
                    if (plan.uninstall != null)
                      Text(
                        zh
                            ? '整机卸载会清理前三类项目。对话和凭据可单独选择。'
                            : 'Uninstall removes the first three groups. Conversations and credentials are optional.',
                      ),
                    if (plan.localScan)
                      Text(
                        zh
                            ? '本地扫描仅显示可识别的文件。整机卸载需要更新 Lico 命令行工具。'
                            : 'Local scan shows recognized files only. Update the Lico CLI for machine uninstall.',
                      ),
                    if (!plan.machine)
                      Text(
                        zh
                            ? '当前仅预览指定的数据目录。'
                            : 'Preview limited to the selected data folder.',
                      ),
                    for (final group in UninstallGroup.values)
                      _group(context, strings, plan, group),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: _busy ? null : () => Navigator.pop(context),
                child: Text(strings.cancel),
              ),
              OutlinedButton(
                key: const Key('uninstall-legacy-only'),
                onPressed: _busy || plan == null || plan.cleanLegacy == null
                    ? null
                    : () => _confirm(plan, legacy: true),
                child: Text(strings.uninstallLegacy),
              ),
              FilledButton(
                key: const Key('uninstall-machine'),
                onPressed: _busy || plan == null || plan.uninstall == null
                    ? null
                    : () => _confirm(plan, legacy: false),
                child: Text(strings.uninstallAction),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _group(
    BuildContext context,
    LicoStrings strings,
    UninstallPreview plan,
    UninstallGroup group,
  ) {
    final colors = context.licoColors;
    final entries = plan.items.where((item) => item.group == group).toList();
    final zh = strings.isChinese;
    return Container(
      margin: DsChecklist.groupMargin,
      padding: DsChecklist.groupPadding3,
      decoration: continuousHairlineDecoration(
        color: colors.surfaceLow,
        stroke: colors.line,
        borderRadius: BorderRadius.circular(LicoRadius.chip),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Checkbox(
                key: Key('uninstall-${group.name}'),
                value: _selected.contains(group),
                onChanged:
                    !group.retained || entries.isEmpty || plan.uninstall == null
                    ? null
                    : (value) => setState(() {
                        if (value == true) {
                          _selected.add(group);
                        } else {
                          _selected.remove(group);
                        }
                      }),
              ),
              Expanded(
                child: Wrap(
                  spacing: DsChecklist.groupSpacing,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      _label(strings, group),
                      style: settingsRowTitleStyle(context),
                    ),
                    if (group.retained)
                      Container(
                        padding: DsChecklist.groupPadding2,
                        decoration: continuousHairlineDecoration(
                          color: colors.surface,
                          stroke: colors.line,
                          borderRadius: BorderRadius.circular(LicoRadius.well),
                        ),
                        child: Text(
                          zh ? '默认保留' : 'Kept by default',
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          Padding(
            padding: DsChecklist.groupPadding,
            child: DefaultTextStyle(
              style: Theme.of(
                context,
              ).textTheme.bodySmall!.copyWith(color: colors.textMuted),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (entries.isEmpty)
                    Text(zh ? '未检测到文件' : 'No files detected'),
                  for (final item in entries)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: SelectableText(item.path)),
                        const SizedBox(width: DsChecklist.groupWidth),
                        Text(switch (item.bytes) {
                          null => '—',
                          final bytes when bytes < 1024 * 1024 => '$bytes B',
                          final bytes => formatMemoryCapacity(bytes),
                        }),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String _label(LicoStrings strings, UninstallGroup group) {
  final zh = strings.isChinese;
  return switch (group) {
    UninstallGroup.application => zh ? '应用与命令行入口' : 'Lico App & CLI Symlinks',
    UninstallGroup.legacy => zh ? '旧版 LicoUp 残留数据' : 'Legacy LicoUp Residue',
    UninstallGroup.runtime => zh ? '运行缓存与日志' : 'Caches, Sockets & Logs',
    UninstallGroup.conversations =>
      zh ? '个人对话与房间记录' : 'Personal Conversations & Rooms',
    UninstallGroup.credentials => zh ? '托管密钥与登录凭据' : 'Credentials & Custody',
  };
}
