import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/utils/date_formatter.dart';
import '../../providers/notification_provider.dart';
import '../../providers/refresh_provider.dart';
import '../../widgets/common/console_header.dart';
import '../../widgets/common/empty_state.dart';
import '../../widgets/common/pagination_bar.dart';

class NotificationsPage extends ConsumerStatefulWidget {
  const NotificationsPage({super.key});

  @override
  ConsumerState<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends ConsumerState<NotificationsPage> {
  String _status = 'unread';
  int _page = 1;
  int _pageSize = 20;
  ProviderSubscription<RefreshEvent?>? _refreshSub;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      _fetch(force: true);
      ref.read(notificationProvider.notifier).fetchUnreadCount();
    });
    _refreshSub = ref.listenManual<RefreshEvent?>(pageRefreshProvider, (
      _,
      next,
    ) {
      if (next?.route == '/console/notifications') {
        _fetch(force: true);
        ref.read(notificationProvider.notifier).fetchUnreadCount();
      }
    });
  }

  @override
  void dispose() {
    _refreshSub?.close();
    super.dispose();
  }

  Future<void> _fetch({bool force = false}) async {
    await ref
        .read(notificationProvider.notifier)
        .fetchNotifications(
          status: _status,
          limit: _pageSize,
          offset: (_page - 1) * _pageSize,
          force: force,
        );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(notificationProvider);

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () => _fetch(force: true),
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: ConsoleHeader(
                '消息中心',
                tabs: {
                  'unread': state.unreadCount > 0
                      ? '未读 (${state.unreadCount})'
                      : '未读',
                  'read': '已读',
                  'all': '全部',
                },
                selected: _status,
                onSelect: (value) {
                  setState(() {
                    _status = value;
                    _page = 1;
                  });
                  _fetch(force: true);
                },
                action: TextButton(
                  onPressed: state.unreadCount == 0
                      ? null
                      : () async {
                          final notifier = ref.read(
                            notificationProvider.notifier,
                          );
                          await notifier.markAllRead();
                          if (mounted) _fetch(force: true);
                        },
                  child: const Text(AppStrings.markAllRead),
                ),
              ),
            ),
            if (state.loading)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(child: CircularProgressIndicator()),
              )
            else if (state.items.isEmpty)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: EmptyState(
                  message: AppStrings.noNotifications,
                  icon: Icons.notifications_off_outlined,
                ),
              )
            else ...[
              SliverPadding(
                padding: const EdgeInsets.all(12),
                sliver: SliverList.separated(
                  itemCount: state.items.length,
                  separatorBuilder: (_, index) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final item = state.items[index];
                    final id = item['id'] ?? item['ID'];
                    final title =
                        item['title'] ??
                        item['type'] ??
                        AppStrings.notification;
                    final content = item['content'] ?? item['message'] ?? '';
                    final createdAt = item['created_at'] ?? item['CreatedAt'];
                    final readAt = item['read_at'] ?? item['ReadAt'];
                    final isUnread =
                        readAt == null || readAt.toString().isEmpty;
                    return InkWell(
                      borderRadius: BorderRadius.circular(2),
                      onTap: () async {
                        if (id != null) {
                          await ref
                              .read(notificationProvider.notifier)
                              .markRead(id);
                          ref
                              .read(notificationProvider.notifier)
                              .fetchUnreadCount();
                          await _fetch(force: true);
                        }
                      },
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surface,
                          borderRadius: BorderRadius.circular(2),
                          border: Border.all(
                            color: isUnread
                                ? AppColors.primary.withValues(alpha: 0.3)
                                : Theme.of(context).colorScheme.outlineVariant,
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: AppColors.primary.withValues(
                                  alpha: 0.12,
                                ),
                                borderRadius: BorderRadius.circular(2),
                              ),
                              child: Icon(
                                Icons.notifications,
                                color: AppColors.primary,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          '$title',
                                          style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: isUnread
                                                ? FontWeight.bold
                                                : FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        DateFormatter.formatIso(createdAt),
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: AppColors.gray500,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    '$content',
                                    maxLines: 3,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: AppColors.gray400,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  child: PaginationBar(
                    dense: true,
                    currentPage: _page,
                    pageSize: _pageSize,
                    totalItems: state.total,
                    onPageChanged: (page) async {
                      setState(() => _page = page);
                      await _fetch();
                    },
                    onPageSizeChanged: (size) async {
                      setState(() {
                        _pageSize = size;
                        _page = 1;
                      });
                      await _fetch(force: true);
                    },
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
