import '../../widgets/common/console_dialog.dart';
import '../../widgets/common/desk.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/date_formatter.dart';
import '../../providers/order_provider.dart';
import '../../providers/refresh_provider.dart';
import '../../widgets/common/console_header.dart';
import '../../widgets/common/console_record.dart';
import '../../widgets/common/pagination_bar.dart';
import '../../widgets/common/status_tag.dart';

/// 订单列表页面
class OrdersListPage extends ConsumerStatefulWidget {
  final String initialStatus;
  const OrdersListPage({super.key, this.initialStatus = ''});

  @override
  ConsumerState<OrdersListPage> createState() => _OrdersListPageState();
}

class _OrdersListPageState extends ConsumerState<OrdersListPage> {
  ProviderSubscription<RefreshEvent?>? _refreshSub;
  static const _tabs = {
    '': '全部订单',
    'pending_payment': '待支付',
    'pending_review': '待审核',
    'provisioning': '开通中',
    'active': '已完成',
    'rejected': '已驳回',
    'canceled': '已取消',
    'failed': '失败',
    'approved': '已通过',
    'draft': '草稿',
  };
  late String _status = _tabs.containsKey(widget.initialStatus)
      ? widget.initialStatus
      : '';
  int _page = 1;
  int _pageSize = 10;

  @override
  void initState() {
    super.initState();
    Future.microtask(() => _fetch());
    _refreshSub = ref.listenManual<RefreshEvent?>(pageRefreshProvider, (
      _,
      next,
    ) {
      if (next?.route == '/console/orders') {
        _fetch(force: true);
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
        .read(orderListProvider.notifier)
        .fetchOrders(
          status: _status.isEmpty ? null : _status,
          limit: _pageSize,
          offset: (_page - 1) * _pageSize,
          force: force,
          silent: false,
        );
  }

  bool _canceling = false;

  Future<void> _cancel(int id) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => ConsoleDialog(
        title: '撤销订单',
        cancel: '取消',
        confirm: '确认撤销',
        onSubmit: () => Navigator.pop(ctx, true),
        children: [Text('订单 #$id 撤销后无法继续支付。')],
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() => _canceling = true);
    try {
      await ref.read(orderRepositoryProvider).cancelOrder(id);
      if (!mounted) return;
      ref.invalidate(orderListProvider);
      setState(() => _page = 1);
      await _fetch(force: true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('撤销失败，$e')));
      }
    } finally {
      if (mounted) setState(() => _canceling = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(orderListProvider);
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () => _fetch(force: true),
        child: DeskList(
          header: const ConsoleHeader('订单管理'),
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(12),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: ConsoleTabs(
                            tabs: _tabs,
                            selected: _status,
                            onSelect: (v) {
                              if (_status == v) return;
                              setState(() {
                                _status = v;
                                _page = 1;
                              });
                              _fetch(force: true);
                            },
                          ),
                        ),
                        IconButton(
                          tooltip: '刷新订单',
                          onPressed: state.loading
                              ? null
                              : () => _fetch(force: true),
                          icon: const DeskIcon('Refresh', size: 16),
                        ),
                      ],
                    ),
                    const Divider(),
                    const SizedBox(height: 22),
                    if (state.loading)
                      const LinearProgressIndicator()
                    else if (state.error != null)
                      TextButton(
                        onPressed: () => _fetch(force: true),
                        child: const Text('订单加载失败，重试'),
                      )
                    else if (state.items.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 64),
                        child: Text('没有该状态的订单'),
                      )
                    else ...[
                      for (final order in state.items) _order(order),
                      PaginationBar(
                        currentPage: _page,
                        pageSize: _pageSize,
                        totalItems: state.total,
                        onPageChanged: (p) {
                          setState(() => _page = p);
                          _fetch();
                        },
                        onPageSizeChanged: (v) {
                          setState(() {
                            _page = 1;
                            _pageSize = v;
                          });
                          _fetch(force: true);
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _order(Map<String, dynamic> order) {
    final id = int.tryParse('${order['id'] ?? order['ID']}');
    final no = '${order['order_no'] ?? order['orderNo'] ?? ''}';
    final status = '${order['status'] ?? order['Status'] ?? ''}';
    final amount = double.tryParse(
      '${order['total_amount'] ?? order['totalAmount']}',
    );
    final kind = const {
      'ORD': '新购',
      'UPG': '变配',
      'REN': '续费',
      'EMR': '紧急续费',
      'REF': '退款',
    }[no.split('-').first];
    void open() {
      if (id != null) context.go('/console/orders/$id');
    }

    return ConsoleRecord(
      open: open,
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('#${id ?? '—'}'),
          if (no.isNotEmpty)
            Text(
              no,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 12,
                fontWeight: FontWeight.normal,
              ),
            ),
        ],
      ),
      trailing: Text('云服务器${kind ?? ''}'),
      detail: Text(
        amount == null ? '—' : '¥${amount.toStringAsFixed(2)}',
        style: const TextStyle(color: AppColors.warning, fontSize: 15),
      ),
      extra: StatusTag.order(status),
      time: DateFormatter.formatIso(
        (order['created_at'] ?? order['CreatedAt'])?.toString(),
      ),
      actions: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          RecordAction(status == 'pending_payment' ? '去支付' : '查看详情', open),
          if (id != null &&
              ['pending_payment', 'pending_review'].contains(status)) ...[
            const SizedBox(width: 12),
            RecordAction('撤销', _canceling ? null : () => _cancel(id)),
          ],
        ],
      ),
    );
  }
}
