import '../../widgets/common/console_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/date_formatter.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/common/desk.dart';
import 'package:go_router/go_router.dart';
import '../../../core/constants/input_limits.dart';
import '../../providers/ticket_provider.dart';
import '../../widgets/common/console_header.dart';
import '../../widgets/common/status_tag.dart';

class TicketDetailPage extends ConsumerStatefulWidget {
  final int id;
  const TicketDetailPage({super.key, required this.id});

  @override
  ConsumerState<TicketDetailPage> createState() => _TicketDetailPageState();
}

class _TicketDetailPageState extends ConsumerState<TicketDetailPage> {
  final _messageController = TextEditingController();
  final _reply = FocusNode();
  bool _reverse = false;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      await ref.read(ticketDetailProvider.notifier).fetchDetail(widget.id);
    });
  }

  @override
  void dispose() {
    _messageController.dispose();
    _reply.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final loading = ref.watch(ticketDetailProvider.select((s) => s.loading));
    final error = ref.watch(ticketDetailProvider.select((s) => s.error));

    return Scaffold(
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : error != null
          ? Center(child: Text(error))
          : _buildContent(context),
    );
  }

  Widget _buildContent(BuildContext context) {
    final ticket =
        ref.watch(ticketDetailProvider.select((s) => s.ticket)) ?? {};
    final subject = ticket['subject'] ?? ticket['Subject'] ?? '';
    final status = ticket['status'] ?? ticket['Status'] ?? '';
    final isClosed = status == 'closed';
    final state = ref.watch(ticketDetailProvider);
    final user = ref.watch(authProvider).user?.username ?? '您';
    final cs = Theme.of(context).colorScheme;
    final history = <({String label, List<Map<String, dynamic>> entries})>[];
    void stage(String label, [Map<String, dynamic>? message]) {
      if (history.isEmpty || history.last.label != label)
        history.add((label: label, entries: []));
      if (message != null) history.last.entries.add(message);
    }

    for (final (index, message) in state.messages.indexed) {
      final admin = message['sender_role'] == 'admin';
      stage(
        index == 0
            ? '已建单'
            : admin
            ? (index == state.messages.length - 1 && status == 'waiting_user'
                  ? '待补充'
                  : '处理中')
            : '已补充',
        message,
      );
    }
    if (isClosed) stage('已结单');
    if (status == 'waiting_admin') stage('待客服回复');
    if (status == 'waiting_user') stage('待补充');
    return RefreshIndicator(
      onRefresh: () => ref
          .read(ticketDetailProvider.notifier)
          .fetchDetail(widget.id, showLoading: false),
      child: DeskList(
        header: ConsoleHeader('工单号：${widget.id}'),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      ColoredBox(
                        color: cs.primary.withValues(alpha: .07),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 6,
                          ),
                          child: Text(
                            isClosed ? '已结单' : StatusTag.ticket(status).text,
                            style: TextStyle(color: cs.primary, fontSize: 12),
                          ),
                        ),
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Tooltip(
                          message: '提单人 $user',
                          child: Text(
                            user,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                      if (!isClosed) ...[
                        FilledButton(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(44, 34),
                            padding: const EdgeInsets.symmetric(horizontal: 9),
                          ),
                          onPressed: _reply.requestFocus,
                          child: const Text(
                            '回复',
                            style: TextStyle(fontSize: 13),
                          ),
                        ),
                        const SizedBox(width: 6),
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(64, 34),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          onPressed: _sending
                              ? null
                              : () => _closeTicket(context),
                          child: const Text(
                            '关闭工单',
                            style: TextStyle(fontSize: 13),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '$subject',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () => setState(() => _reverse = !_reverse),
                        icon: const Icon(Icons.swap_vert, size: 16),
                        label: Text(
                          _reverse ? '倒序查看' : '正序查看',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                  for (final resource in state.resources)
                    TextButton(
                      onPressed: resource['resource_id'] == null
                          ? null
                          : () => context.go(
                              '/console/vps/${resource['resource_id']}',
                            ),
                      child: Text('${resource['resource_name'] ?? '关联实例'}'),
                    ),
                  const SizedBox(height: 16),
                  const Divider(),
                  for (final step in _reverse ? history.reversed : history) ...[
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        DeskIcon('Time', color: cs.primary, size: 18),
                        const SizedBox(width: 8),
                        Text(
                          step.label,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                    for (final message
                        in _reverse ? step.entries.reversed : step.entries)
                      Padding(
                        padding: const EdgeInsets.only(left: 24, top: 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                DeskIcon(
                                  message['sender_role'] == 'admin'
                                      ? 'Service'
                                      : 'User',
                                  size: 17,
                                  color: cs.primary,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    message['sender_name'] ??
                                        (message['sender_role'] == 'admin'
                                            ? '客服'
                                            : user),
                                    style: const TextStyle(fontSize: 13),
                                  ),
                                ),
                                Text(
                                  DateFormatter.formatIso(
                                    message['created_at']?.toString(),
                                  ),
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            SelectableText(
                              '${message['content'] ?? message['Content'] ?? ''}',
                            ),
                          ],
                        ),
                      ),
                  ],
                  if (!isClosed) ...[
                    const SizedBox(height: 18),
                    const Divider(),
                    const SizedBox(height: 20),
                    TextField(
                      focusNode: _reply,
                      controller: _messageController,
                      maxLines: 5,
                      maxLength: InputLimits.ticketContent,
                      enabled: !_sending,
                      decoration: const InputDecoration(
                        hintText: '补充问题细节，请勿发送密码或密钥',
                        counterText: '',
                      ),
                    ),
                    const SizedBox(height: 10),
                    ValueListenableBuilder(
                      valueListenable: _messageController,
                      builder: (context, value, _) => Row(
                        children: [
                          FilledButton(
                            onPressed: _sending || value.text.trim().isEmpty
                                ? null
                                : () => _sendMessage(context),
                            child: const Text('回复工单'),
                          ),
                          const Spacer(),
                          Text(
                            '${value.text.runes.length} / ${InputLimits.ticketContent}',
                            style: TextStyle(
                              fontSize: 12,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: DeskIcon('Book', color: cs.primary),
                  title: const Text(
                    '运维指南',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                ListTile(
                  tileColor: cs.primary.withValues(alpha: .06),
                  title: const Text('文档中心'),
                  subtitle: const Text('查看产品文档与使用指南'),
                  onTap: () => openGuide(context, '/docs/ticket'),
                  trailing: const Icon(Icons.chevron_right),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _sendMessage(BuildContext context) async {
    final status =
        ref
            .read(ticketDetailProvider)
            .ticket?['status']
            ?.toString()
            .toLowerCase() ??
        '';
    if (status == 'closed') return;
    final text = _messageController.text.trim();
    if (text.isEmpty) return;
    if (runeLength(text) > InputLimits.ticketContent) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('回复内容长度不能超过 10000 个字符')));
      }
      return;
    }
    setState(() => _sending = true);
    try {
      await ref.read(ticketDetailProvider.notifier).addMessage(widget.id, text);
      if (mounted) {
        _messageController.clear();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _closeTicket(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => ConsoleDialog(
        title: '关闭工单',
        cancel: '取消',
        confirm: '确认关闭',
        onSubmit: () => Navigator.pop(ctx, true),
        children: [Text('关闭后无法继续回复该工单。')],
      ),
    );
    if (!mounted || ok != true) return;
    try {
      await ref.read(ticketDetailProvider.notifier).closeTicket(widget.id);
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('工单已关闭')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }
}
