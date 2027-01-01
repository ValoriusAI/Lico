import 'package:material_ui/material_ui.dart';
import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/contracts/plugin_window_host_port.dart';
import 'package:licoup/src/frontend/l10n/lico_strings.dart';

/// Host-owned actions stay available even when the plugin is offline.
final class PluginActivity extends StatelessWidget {
  const PluginActivity({super.key, required this.port, required this.pluginId});
  final PluginActivityPort port;
  final String pluginId;

  @override
  Widget build(BuildContext context) {
    final strings = LicoStrings.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        for (final tasks in [false, true])
          TextButton.icon(
            icon: Icon(
              tasks
                  ? Icons.account_tree_outlined
                  : Icons.notifications_outlined,
            ),
            label: Text(tasks ? strings.pluginTasks : strings.pluginNotices),
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) =>
                  _ActivityDialog(port: port, pluginId: pluginId, tasks: tasks),
            ),
          ),
      ],
    );
  }
}

final class _ActivityDialog extends StatefulWidget {
  const _ActivityDialog({
    required this.port,
    required this.pluginId,
    required this.tasks,
  });
  final PluginActivityPort port;
  final String pluginId;
  final bool tasks;
  @override
  State<_ActivityDialog> createState() => _ActivityDialogState();
}

final class _ActivityDialogState extends State<_ActivityDialog> {
  late Future<List<Widget>> rows = _load();

  Future<List<Widget>> _load() async {
    if (!widget.tasks) {
      final notices = await widget.port.notices(widget.pluginId);
      return [
        for (final notice in notices)
          ListTile(title: Text(notice.title), subtitle: Text(notice.body)),
      ];
    }
    final items = await widget.port.workItems(widget.pluginId);
    if (!mounted) return [];
    return [
      for (final item in items)
        ListTile(
          title: Text(item.outcome),
          subtitle: Text([item.projectId, item.id].join(' · ')),
          trailing: item.virtual
              ? TextButton(
                  onPressed: () => _split(item),
                  child: Text(LicoStrings.of(context).pluginSplit),
                )
              : null,
        ),
    ];
  }

  Future<void> _split(PluginWorkItem item) async {
    final done = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _SplitTask(port: widget.port, item: item),
    );
    if (done == true && mounted) {
      setState(() {
        rows = _load();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = LicoStrings.of(context);
    return AlertDialog(
      title: Text(widget.tasks ? strings.pluginTasks : strings.pluginNotices),
      content: SizedBox(
        width: DsActivityDialog.contentWidth,
        height: DsActivityDialog.contentHeight,
        child: FutureBuilder<List<Widget>>(
          future: rows,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(child: Text(strings.pluginActivityError));
            }
            final items = snapshot.data;
            if (items == null) {
              return const Center(child: CircularProgressIndicator());
            }
            if (items.isEmpty) return Center(child: Text(strings.pluginEmpty));
            return ListView(children: items);
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => setState(() {
            rows = _load();
          }),
          child: Text(strings.pluginWindowReload),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(MaterialLocalizations.of(context).closeButtonLabel),
        ),
      ],
    );
  }
}

final class _SplitTask extends StatefulWidget {
  const _SplitTask({required this.port, required this.item});
  final PluginActivityPort port;
  final PluginWorkItem item;
  @override
  State<_SplitTask> createState() => _SplitTaskState();
}

final class _SplitTaskState extends State<_SplitTask> {
  String text = '';
  String? error;
  bool saving = false;

  Future<void> _submit() async {
    final strings = LicoStrings.of(context);
    final tasks = <String, String>{};
    for (final line in text.trim().split('\n')) {
      final separator = line.indexOf('=');
      final id = separator < 0 ? '' : line.substring(0, separator).trim();
      final description = line.substring(separator + 1).trim();
      if (id.isEmpty || description.isEmpty || tasks.containsKey(id)) {
        setState(() => error = strings.pluginTaskInvalid);
        return;
      }
      tasks[id] = description;
    }
    setState(() => saving = true);
    try {
      await widget.port.decompose(widget.item, tasks);
      if (mounted) Navigator.pop(context, true);
    } on Object {
      if (mounted) {
        setState(() {
          saving = false;
          error = strings.pluginActivityError;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = LicoStrings.of(context);
    return AlertDialog(
      title: Text(strings.pluginSplit),
      content: SizedBox(
        width: DsSplitTask.contentWidth,
        child: TextField(
          minLines: 3,
          maxLines: 8,
          enabled: !saving,
          onChanged: (value) => text = value,
          decoration: InputDecoration(
            hintText: strings.pluginTaskHint,
            errorText: error,
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: saving ? null : () => Navigator.pop(context),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        FilledButton(
          onPressed: saving ? null : _submit,
          child: Text(strings.pluginSplit),
        ),
      ],
    );
  }
}
