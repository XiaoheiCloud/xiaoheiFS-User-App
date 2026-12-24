import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/input_limits.dart';
import '../../../core/utils/instance_display.dart';
import '../../providers/ticket_provider.dart';
import '../../providers/vps_provider.dart';
import '../../widgets/common/console_dialog.dart';
import '../../widgets/common/desk.dart';

class CreateTicketDialog extends ConsumerStatefulWidget {
  const CreateTicketDialog({super.key, this.initialInstance});
  final int? initialInstance;
  @override
  ConsumerState<CreateTicketDialog> createState() => _CreateTicketDialogState();
}

class _CreateTicketDialogState extends ConsumerState<CreateTicketDialog> {
  String title = '', description = '', query = '';
  String? error;
  bool sending = false;
  late final selected = <int>{
    if (widget.initialInstance != null) widget.initialInstance!,
  };
  int? idOf(Map row) => int.tryParse('${row['id'] ?? row['ID']}');
  String nameOf(Map row) =>
      '${row['name'] ?? row['Name'] ?? 'VPS-${idOf(row)}'}';
  String specs(Map<String, dynamic> row) =>
      '${instanceRegion(row)} · ${instanceSpec(row, compact: true)}';
  Future<void> submit(List<Map<String, dynamic>> rows) async {
    if (sending) return;
    setState(() {
      sending = true;
      error = null;
    });
    try {
      final resources = [
        for (final row in rows)
          if (selected.contains(idOf(row)))
            <String, dynamic>{
              'resource_type': 'vps',
              'resource_id': idOf(row),
              'resource_name': String.fromCharCodes(
                nameOf(row).runes.take(InputLimits.resourceName),
              ),
            },
      ];
      final id = await ref
          .read(ticketListProvider.notifier)
          .createTicket(
            subject: title.trim(),
            content: description.trim(),
            resources: resources,
          );
      if (mounted) Navigator.pop(context, id ?? 0);
    } catch (e) {
      if (mounted)
        setState(() {
          error = '提交失败，$e';
          sending = false;
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(vpsListProvider);
    final rows = state.items.where((v) => idOf(v) != null).toList();
    final filtered = rows
        .where(
          (v) => '${nameOf(v)} ${idOf(v)} ${instanceIp(v)} ${specs(v)}'
              .toLowerCase()
              .contains(query),
        )
        .toList();
    final cs = Theme.of(context).colorScheme;
    final canSend =
        title.trim().isNotEmpty &&
        description.trim().isNotEmpty &&
        !state.loading;
    final count = rows.where((v) => selected.contains(idOf(v))).length;
    return ConsoleDialog(
      title: '提交工单',
      confirm: '提交工单',
      busy: sending,
      error: error,
      onSubmit: canSend ? () => submit(rows) : null,
      children: [
        const FieldTitle('问题标题'),
        TextField(
          maxLength: InputLimits.ticketSubject,
          onChanged: (v) => setState(() => title = v),
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(
            hintText: '请简要描述遇到的问题',
            hintStyle: TextStyle(fontSize: 14),
          ),
        ),
        const FieldTitle('问题描述'),
        TextField(
          maxLength: InputLimits.ticketContent,
          minLines: 4,
          maxLines: 6,
          onChanged: (v) => setState(() => description = v),
          decoration: const InputDecoration(
            hintText: '请描述问题发生的时间、现象与操作步骤，请勿发送密码或密钥',
            hintMaxLines: 3,
            hintStyle: TextStyle(fontSize: 14, height: 1.6),
          ),
        ),
        FieldTitle('关联云服务器（选填）${count == 0 ? '' : '  已选 $count 台'}'),
        if (state.loading)
          const LinearProgressIndicator()
        else if (state.error != null)
          TextButton(
            onPressed: () => ref.read(vpsListProvider.notifier).refresh(),
            child: const Text('实例加载失败，点击重试'),
          )
        else if (rows.isEmpty)
          const Text('暂无可关联的实例')
        else ...[
          TextField(
            onChanged: (v) => setState(() => query = v.trim().toLowerCase()),
            decoration: const InputDecoration(
              hintText: '搜索实例名称、IP 或地域',
              hintStyle: TextStyle(fontSize: 13),
              prefixIcon: Padding(
                padding: EdgeInsets.all(12),
                child: DeskIcon('Search', size: 16),
              ),
            ),
          ),
          const SizedBox(height: 8),
          if (filtered.isEmpty)
            const Text('没有匹配的实例')
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 182),
              child: ListView.separated(
                primary: false,
                shrinkWrap: true,
                itemCount: filtered.length,
                separatorBuilder: (_, _) => const SizedBox(height: 6),
                itemBuilder: (ctx, i) {
                  final v = filtered[i];
                  final id = idOf(v)!;
                  final checked = selected.contains(id);
                  return Material(
                    color: checked
                        ? cs.primary.withValues(alpha: .045)
                        : cs.surface,
                    shape: Border.all(
                      color: checked ? cs.primary : cs.outlineVariant,
                    ),
                    child: CheckboxListTile(
                      value: checked,
                      controlAffinity: ListTileControlAffinity.leading,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 4,
                      ),
                      title: Text(
                        '${nameOf(v)}　${instanceIp(v)}',
                        style: const TextStyle(fontSize: 14),
                      ),
                      subtitle: Text(
                        specs(v),
                        style: TextStyle(
                          fontSize: 12,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                      onChanged: (_) => setState(() {
                        if (checked) {
                          selected.remove(id);
                        } else {
                          selected.add(id);
                        }
                      }),
                    ),
                  );
                },
              ),
            ),
        ],
      ],
    );
  }
}
