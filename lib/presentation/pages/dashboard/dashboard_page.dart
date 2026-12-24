import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../core/utils/instance_display.dart';
import '../../providers/auth_provider.dart';
import '../../providers/dashboard_provider.dart';
import '../../providers/notification_provider.dart';
import '../../providers/refresh_provider.dart';
import '../../providers/ticket_provider.dart';
import '../../widgets/common/console_panel.dart';
import '../../widgets/common/status_tag.dart';
import 'overview_cards.dart';

class DashboardPage extends ConsumerStatefulWidget {
  const DashboardPage({super.key});
  @override
  ConsumerState<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends ConsumerState<DashboardPage> {
  Object? dismissedId;
  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) {
        ref.read(notificationProvider.notifier).fetchNotifications(force: true);
      }
    });
  }

  Future<void> _refresh() async {
    ref.invalidate(ticketSummaryProvider);
    final messages = ref.read(notificationProvider.notifier);
    await Future.wait([
      ref.read(dashboardProvider.notifier).refresh(),
      messages.fetchNotifications(force: true),
      messages.fetchUnreadCount(),
    ]);
  }

  Future<void> _notice(Map<String, dynamic> item) async {
    final id = int.tryParse('${item['id'] ?? item['ID']}');
    if (id != null &&
        item['status'] != 'read' &&
        item['read_at'] == null &&
        item['ReadAt'] == null) {
      ref.read(notificationProvider.notifier).markRead(id).catchError((_) {
        if (mounted) ref.read(notificationProvider.notifier).fetchUnreadCount();
      });
    }
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${item['title'] ?? item['Title'] ?? '通知'}'),
        content: SingleChildScrollView(
          child: SelectableText(
            '${item['content'] ?? item['message'] ?? item['Content'] ?? ''}',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('关闭'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('消息中心'),
          ),
        ],
      ),
    );
    if (go == true && mounted) context.go('/console/notifications');
  }

  Future<void> _help(String path) async {
    final uri = Uri.tryParse(
      ApiClient.instance.dio.options.baseUrl,
    )?.resolve(path);
    try {
      if (uri != null &&
          ['http', 'https'].contains(uri.scheme) &&
          await launchUrl(uri)) {
        return;
      }
    } catch (_) {
      /* Browsers and external applications may be unavailable. */
    }
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('无法打开帮助文档')));
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(pageRefreshProvider, (_, event) {
      if (event?.route == '/console') _refresh();
    });
    final data = ref.watch(dashboardProvider);
    final tickets = ref.watch(ticketSummaryProvider);
    final notice = ref.watch(
      notificationProvider.select((s) => s.items.firstOrNull),
    );
    final noticeId =
        notice?['id'] ?? notice?['ID'] ?? notice?['title'] ?? notice?['Title'];
    final user = ref.watch(authProvider).user;
    final metrics = data.metrics;
    if (data.loading && data.wallet == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (data.error != null && data.wallet == null) {
      return Center(
        child: FilledButton.icon(
          onPressed: _refresh,
          icon: const Icon(Icons.refresh),
          label: const Text('概览加载失败，重新加载'),
        ),
      );
    }
    final overview = AccountOverview(
      metrics: metrics,
      activeTickets: tickets.valueOrNull?.active,
      onRecharge: () => context.go('/console/billing?tab=recharge'),
    );
    final recent = ConsolePanel(
      title: '近期工单',
      action: const ConsoleLink('全部', '/console/tickets'),
      child: tickets.when(
        loading: () => const LinearProgressIndicator(),
        error: (_, st) => TextButton(
          onPressed: () => ref.invalidate(ticketSummaryProvider),
          child: const Text('重新加载工单'),
        ),
        data: (value) => value.recent.isEmpty
            ? const Text('暂无工单')
            : Column(
                children: [
                  for (final ticket in value.recent)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: Text(
                        '${ticket['subject'] ?? ticket['Subject'] ?? ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: StatusTag.ticket(
                        '${ticket['status'] ?? ticket['Status']}',
                      ),
                      onTap: () => context.go(
                        '/console/tickets/${ticket['id'] ?? ticket['ID']}',
                      ),
                    ),
                ],
              ),
      ),
    );
    final support = ConsolePanel(
      title: '帮助与支持',
      child: Column(
        children: [
          for (final (icon, label, path) in [
            (Icons.menu_book_outlined, '云服务器入门', '/docs/start'),
            (Icons.terminal, '远程连接教程', '/tutorials/connect'),
            (Icons.headset_mic_outlined, '提交新工单', '/console/tickets?new=1'),
          ])
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
              title: Text(label),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                if (path.startsWith('/console/')) {
                  context.go(path);
                } else {
                  _help(path);
                }
              },
            ),
        ],
      ),
    );
    const gap = SizedBox(height: 12);
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth > 900;
        final side = wide ? 24.0 : 12.0;
        final dark = Theme.of(context).brightness == Brightness.dark;
        final verified = metrics.realnameStatus == 'verified';
        return RefreshIndicator(
          onRefresh: _refresh,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: Stack(
              children: [
                Positioned(
                  left: 0,
                  top: 0,
                  right: 0,
                  height: 144,
                  child: ClipRect(
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        OverflowBox(
                          alignment: const Alignment(.4, -1),
                          minWidth: 0,
                          maxWidth: double.infinity,
                          minHeight: 288,
                          maxHeight: 288,
                          child: Image.asset(
                            'assets/console/computing.webp',
                            height: 288,
                            fit: BoxFit.cover,
                          ),
                        ),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: dark
                                  ? const [
                                      Color(0xff171f30),
                                      Color(0xff1a2741),
                                      Color(0x99112244),
                                    ]
                                  : const [
                                      Color(0xffedf5ff),
                                      Color(0xffe4f0ff),
                                      Color(0x60d6e9ff),
                                    ],
                              stops: const [0, .49, .94],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(side, 24, side, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: Text(
                          '欢迎回来，${user?.username ?? '用户'}',
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w600,
                            height: 1.4,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 12,
                          children: [
                            Text(
                              '账号 ID　${user?.id ?? '—'}',
                              style: TextStyle(
                                fontSize: 13,
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                              ),
                            ),
                            TextButton.icon(
                              onPressed: () => context.go('/console/realname'),
                              style: TextButton.styleFrom(
                                foregroundColor: verified
                                    ? (dark
                                          ? Colors.tealAccent
                                          : AppColors.success)
                                    : null,
                                padding: EdgeInsets.zero,
                                minimumSize: const Size(0, 32),
                              ),
                              icon: const Icon(
                                Icons.verified_user_outlined,
                                size: 15,
                              ),
                              label: Text(
                                verified ? '个人已认证' : '未认证',
                                style: const TextStyle(fontSize: 13),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      if (data.error != null)
                        TextButton(
                          onPressed: _refresh,
                          child: const Text('刷新失败，点击重试'),
                        ),
                      if (notice != null && noticeId != dismissedId) ...[
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.only(left: 10),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.notifications_none,
                                  size: 20,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                                const SizedBox(width: 7),
                                Expanded(
                                  child: InkWell(
                                    onTap: () => _notice(notice),
                                    child: Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            '${notice['title'] ?? notice['Title'] ?? '通知'}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 13,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          '查看详情  ›',
                                          style: TextStyle(
                                            fontSize: 13,
                                            color: Theme.of(
                                              context,
                                            ).colorScheme.primary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                IconButton(
                                  tooltip: '关闭通知',
                                  onPressed: () =>
                                      setState(() => dismissedId = noticeId),
                                  icon: const Icon(Icons.close, size: 16),
                                  constraints: const BoxConstraints(
                                    minWidth: 40,
                                    minHeight: 44,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        gap,
                      ],
                      if (wide)
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(flex: 12, child: overview),
                            const SizedBox(width: 16),
                            const Expanded(flex: 10, child: CommonServices()),
                          ],
                        )
                      else ...[
                        overview,
                        gap,
                        const CommonServices(),
                      ],
                      gap,
                      if (wide)
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(flex: 2, child: _instances(data)),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(children: [recent, gap, support]),
                            ),
                          ],
                        )
                      else ...[
                        _instances(data),
                        gap,
                        recent,
                        gap,
                        support,
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _instances(DashboardState data) {
    final items = data.instances;
    final running = items.where((v) => instanceStatus(v) == 'running').length;
    final stopped = items.where((v) => instanceStatus(v) == 'stopped').length;
    return ConsolePanel(
      title: '云服务器',
      caption: '${items.length} 台',
      action: FilledButton.icon(
        onPressed: () => context.go('/console/buy'),
        icon: const Icon(Icons.add, size: 17),
        label: const Text('新建实例'),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 6,
            runSpacing: 8,
            children: [
              for (final (label, count, color) in [
                ('运行中', running, AppColors.success),
                ('已关机', stopped, AppColors.gray500),
                ('即将到期', data.metrics.expiring, AppColors.warning),
              ])
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.circle, size: 7, color: color),
                    const SizedBox(width: 5),
                    Text(
                      '$label  $count',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 12),
          LinearProgressIndicator(
            value: items.isEmpty ? 0 : running / items.length,
            color: AppColors.success,
          ),
          for (final item in items.take(5)) ...[
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                '${item['name'] ?? item['Name'] ?? '云服务器'}',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.primary,
                  fontWeight: FontWeight.w600,
                ),
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                '${instanceIp(item)}  ·  ${instanceRegion(item)}\n${instanceSpec(item)}\n到期时间  ${DateFormatter.formatIso((item['expire_at'] ?? item['ExpireAt'])?.toString(), DateFormatter.formatDate)}',
                style: const TextStyle(fontSize: 12, height: 1.6),
              ),
              trailing: StatusTag.vps(instanceStatus(item)),
              onTap: () =>
                  context.go('/console/vps/${item['id'] ?? item['ID']}'),
            ),
            const Divider(),
          ],
          const Center(child: ConsoleLink('管理全部实例', '/console/vps')),
        ],
      ),
    );
  }
}
