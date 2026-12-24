import '../../widgets/common/desk.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_strings.dart';
import 'wallet_dialog.dart';
import '../../widgets/common/console_dialog.dart';
import '../../widgets/common/provider_payment.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../core/utils/money_formatter.dart';
import '../../providers/auth_provider.dart';
import '../../providers/refresh_provider.dart';
import '../../providers/wallet_provider.dart';
import '../../widgets/common/console_header.dart';
import '../../widgets/common/console_panel.dart';
import '../../widgets/common/pagination_bar.dart';
import '../../widgets/common/status_tag.dart';

/// 钱包页面
class BillingPage extends ConsumerStatefulWidget {
  const BillingPage({super.key, this.initialTab = 'ledger'});
  final String initialTab;
  @override
  ConsumerState<BillingPage> createState() => _BillingPageState();
}

class _BillingPageState extends ConsumerState<BillingPage> {
  static const tabs = {
    'ledger': '收支明细',
    'recharge': '充值',
    'orders': '钱包订单',
    'withdraw': '提现',
  };
  late String tab = widget.initialTab == 'recharge' ? 'recharge' : 'ledger';
  final _amount = TextEditingController(text: '100');

  bool submitting = false;
  int _page = 1;
  int _size = 10;

  @override
  void dispose() {
    _amount.dispose();

    super.dispose();
  }

  static final RegExp _moneyPattern = RegExp(r'^\d+(\.\d{1,2})?$');

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(walletProvider);
    final returnOrder = int.tryParse(
      GoRouterState.of(context).uri.queryParameters['order'] ?? '',
    );
    Future<void> refresh() => ref.read(walletProvider.notifier).refresh();
    ref.listen(pageRefreshProvider, (_, event) {
      if (event?.route == '/console/billing') refresh();
    });
    final items = tab == 'orders' ? state.orders : state.transactions;
    final page = items.isEmpty
        ? 1
        : _page.clamp(1, (items.length / _size).ceil());
    final rows = items.skip((page - 1) * _size).take(_size).toList();
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: refresh,
        child: DeskList(
          header: const ConsoleHeader('费用中心'),
          padding: const EdgeInsets.all(12),
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            if (returnOrder != null)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => context.go('/console/orders/$returnOrder'),
                  icon: const Icon(Icons.arrow_back, size: 16),
                  label: Text('返回订单 #$returnOrder'),
                ),
              ),
            if (state.loading) const LinearProgressIndicator(),
            if (state.error != null)
              TextButton(
                onPressed: refresh,
                child: const Text('钱包数据加载失败，点击重试'),
              ),
            if (state.wallet != null) ...[
              _buildBalanceCard(state),
              const SizedBox(height: 12),
              Material(
                color: Theme.of(context).colorScheme.surface,
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: ConsoleTabs(
                            tabs: tabs,
                            selected: tab,
                            onSelect: (value) {
                              if (value == 'withdraw') {
                                _showWalletDialog(withdraw: true);
                              } else {
                                setState(() {
                                  tab = value;
                                  _page = 1;
                                });
                              }
                            },
                          ),
                        ),
                        IconButton(
                          tooltip: '刷新钱包',
                          onPressed: state.loading ? null : refresh,
                          icon: const DeskIcon(
                            'Refresh',
                            size: 18,
                            color: AppColors.primary,
                          ),
                        ),
                      ],
                    ),
                    const Divider(),
                    if (tab == 'recharge')
                      _rechargeForm()
                    else ...[
                      if (tab == 'orders')
                        _walletOrders(rows)
                      else
                        _buildTransactionList(rows),
                      PaginationBar(
                        currentPage: page,
                        pageSize: _size,
                        totalItems: items.length,
                        onPageChanged: (v) => setState(() => _page = v),
                        onPageSizeChanged: (v) => setState(() {
                          _page = 1;
                          _size = v;
                        }),
                      ),
                      if (tab == 'ledger' &&
                          page * _size >= items.length &&
                          state.totalTransactions > items.length)
                        TextButton(
                          onPressed: ref
                              .read(walletProvider.notifier)
                              .loadOlder,
                          child: const Text('加载更早的记录'),
                        ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildBalanceCard(WalletState state) {
    final wallet = state.wallet;
    final raw = wallet?['wallet'];
    final data = raw is Map ? raw : wallet;
    final balance = double.tryParse('${data?['balance']}');
    final currency = data?['currency'] ?? 'CNY';
    final unit = currency == 'CNY' ? '元' : currency;
    Widget fund(String label, double? value) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$label（$unit）', style: const TextStyle(fontSize: 13)),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value == null ? '—' : MoneyFormatter.formatSimple(value),
              style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
    return ConsolePanel(
      title: '我的钱包',
      action: const ConsoleLink('订单管理', '/console/orders'),
      child: Row(
        children: [
          fund('可用余额', balance),
          const SizedBox(width: 12),
          fund('本月消费', state.monthExpense),
        ],
      ),
    );
  }

  String _mapTxType(String type) =>
      const {'recharge': '充值', 'withdraw': '提现', 'refund': '退款'}[type] ?? type;
  Widget _walletOrders(List<Map<String, dynamic>> orders) {
    if (orders.isEmpty) {
      return const Padding(padding: EdgeInsets.all(32), child: Text('暂无钱包订单'));
    }
    bool canPay(Map row) {
      final meta = row['meta'];
      final method = meta is Map ? meta['payment_method'] : null;
      return row['type'] == 'recharge' &&
          row['status'] == 'pending_review' &&
          method is String &&
          !['', 'balance', 'approval'].contains(method);
    }

    return Column(
      children: [
        for (final order in orders) ...[
          ListTile(
            title: Text(
              '${_mapTxType(order['type']?.toString() ?? '')}  #${order['id']}',
            ),
            subtitle: Text(
              DateFormatter.formatIso(
                order['created_at']?.toString(),
                DateFormatter.formatCompact,
              ),
            ),
            trailing: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  MoneyFormatter.format(
                    double.tryParse('${order['amount']}') ?? 0,
                  ),
                ),
                StatusTag.order(
                  canPay(order) ? 'pending_payment' : '${order['status']}',
                ),
              ],
            ),
          ),
          if (order['status'] == 'pending_review' &&
              ['refund', 'recharge'].contains(order['type']) &&
              order['id'] is int)
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (canPay(order))
                  TextButton(
                    onPressed: submitting
                        ? null
                        : () => _showWalletDialog(resume: order),
                    child: const Text('继续支付'),
                  ),
                TextButton(
                  onPressed: submitting ? null : () => _cancel(order['id']),
                  child: const Text('取消订单'),
                ),
              ],
            ),
        ],
      ],
    );
  }

  Widget _rechargeForm() {
    final user = ref.watch(authProvider).user;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('充值账号 ⓘ'),
          const SizedBox(height: 10),
          Text('${user?.username ?? ''}　ID ${user?.id ?? '—'}'),
          const SizedBox(height: 20),
          const Text('充值金额'),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, c) => Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final amount in [50, 100, 200, 500, 1000])
                  SizedBox(
                    width: (c.maxWidth - 16) / 3,
                    child: DeskChoice(
                      selected: _amount.text == '$amount',
                      onTap: submitting
                          ? null
                          : () => setState(() => _amount.text = '$amount'),
                      padding: const EdgeInsets.all(10),
                      child: Center(child: Text('¥ $amount')),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const Text('自定义金额'),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _amount,
                  enabled: !submitting,
                  onChanged: (_) => setState(() {}),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(hintText: '自定义金额'),
                ),
              ),
              const SizedBox(width: 8),
              const Text('元'),
              const Spacer(flex: 1),
            ],
          ),
          const SizedBox(height: 22),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton(
              onPressed: submitting ? null : _confirmRecharge,
              child: const Text('立即充值'),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmRecharge() async {
    final raw = _amount.text.trim();
    final amount = double.tryParse(raw);

    if (!_moneyPattern.hasMatch(raw) ||
        amount == null ||
        !amount.isFinite ||
        amount <= 0) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('请输入至少 0.01 元，最多保留两位小数')));
      return;
    }
    await _showWalletDialog();
  }

  Future<void> _showWalletDialog({
    bool withdraw = false,
    Map<String, dynamic>? resume,
  }) async {
    if (submitting) return;
    setState(() => submitting = true);
    try {
      final response = ref.read(walletProvider).wallet;
      final wallet = response?['wallet'] is Map
          ? response!['wallet'] as Map
          : response;
      final result = await showDialog<WalletResult>(
        context: context,
        barrierDismissible: false,
        builder: (_) => WalletDialog(
          initialAmount: withdraw ? '' : _amount.text,
          withdraw: withdraw,
          resume: resume,
          balance: double.tryParse('${wallet?['balance']}'),
        ),
      );
      if (result == null || !mounted) return;
      setState(() {
        tab = 'orders';
        _page = 1;
        if (!withdraw && resume == null) _amount.text = '100';
      });
      if (result.message.isNotEmpty)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(result.message)));
      if (result.payment != null)
        await showProviderPayment(context, result.payment!, title: '充值支付');
      if (mounted) await ref.read(walletProvider.notifier).refresh();
    } finally {
      if (mounted) setState(() => submitting = false);
    }
  }

  Future<void> _cancel(int id) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => ConsoleDialog(
        title: '取消钱包订单',
        confirm: '确认取消',
        cancel: '返回',
        onSubmit: () => Navigator.pop(ctx, true),
        children: [Text('确认取消钱包订单 #$id 吗？')],
      ),
    );
    if (!mounted || ok != true || submitting) return;
    setState(() => submitting = true);
    try {
      await ref.read(walletRepositoryProvider).cancelOrder(id);
      if (mounted) await ref.read(walletProvider.notifier).refresh();
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('取消失败，$e')));
    } finally {
      if (mounted) setState(() => submitting = false);
    }
  }

  Widget _buildTransactionList(List<Map<String, dynamic>> transactions) {
    if (transactions.isEmpty)
      return const Padding(
        padding: EdgeInsets.all(32),
        child: Text(AppStrings.noTransactions),
      );
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          for (final tx in transactions)
            Builder(
              builder: (context) {
                final value = double.tryParse('${tx['amount']}') ?? 0;
                final label =
                    const {
                      'order': '余额支付',
                      'resize_refund': '变配退款',
                      'vps_refund': '实例退款',
                      'admin_adjust': '余额调整',
                    }[tx['ref_type']] ??
                    ('${tx['note'] ?? ''}'.isNotEmpty
                        ? tx['note']
                        : value > 0
                        ? '收入'
                        : '支出');
                return Column(
                  children: [
                    const Divider(),
                    InkWell(
                      onTap: tx['ref_type'] == 'order' && tx['ref_id'] != null
                          ? () => context.go('/console/orders/${tx['ref_id']}')
                          : null,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '$label',
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                Text(
                                  '${value > 0 ? '+' : ''}${value.toStringAsFixed(2)} 元',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    color: value > 0
                                        ? AppColors.success
                                        : cs.onSurface,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            DefaultTextStyle.merge(
                              style: TextStyle(
                                fontSize: 13,
                                color: cs.onSurfaceVariant,
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      DateFormatter.formatIso(
                                        tx['created_at']?.toString(),
                                      ),
                                    ),
                                  ),
                                  Text('${tx['ref_id'] ?? '—'}'),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }
}
