import '../../widgets/common/console_dialog.dart';
import '../../widgets/common/console_header.dart';
import '../../widgets/common/desk.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_colors.dart';
import '../../providers/cart_provider.dart';
import '../../providers/catalog_provider.dart';
import '../../providers/order_provider.dart';
import '../../providers/refresh_provider.dart';
import '../../providers/wallet_provider.dart';
import '../../widgets/common/console_panel.dart';
import 'cart_editor.dart';
import 'cart_line.dart';

class CartPage extends ConsumerStatefulWidget {
  const CartPage({super.key});
  @override
  ConsumerState<CartPage> createState() => _CartPageState();
}

class _CartPageState extends ConsumerState<CartPage> {
  final _code = TextEditingController();
  CartMap? _preview;
  double? _balance;
  bool _saving = false, _checking = false;
  int _revision = 0;
  String? _orderKey;

  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      if (!mounted) return;
      if (ref.read(catalogProvider).packages.isEmpty) {
        ref.read(catalogProvider.notifier).fetchCatalog();
      }
      _refresh();
      try {
        final data = await ref.read(walletRepositoryProvider).getWallet();
        final value = double.tryParse('${(data['wallet'] ?? data)['balance']}');
        if (mounted) setState(() => _balance = value);
      } catch (_) {
        /* Balance is optional for checkout. */
      }
    });
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _invalidate() {
    _revision++;
    _preview = null;
    _orderKey = null;
  }

  bool get _busy => _saving || ref.read(cartProvider).loading;
  void _notify(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _refresh() async {
    if (_busy) return;
    setState(_invalidate);
    await ref.read(cartProvider.notifier).fetchCart(force: true);
  }

  Future<void> _apply() async {
    if (_busy || _checking) return;
    final code = _code.text.trim();
    if (code.isEmpty) {
      _notify('请先输入优惠码');
      return;
    }
    final revision = _revision;
    setState(() {
      _checking = true;
      _preview = null;
    });
    try {
      final response = await ref.read(orderRepositoryProvider).previewCoupon({
        'coupon_code': code,
      });
      if (!mounted || revision != _revision) return;
      setState(() => _preview = response);
      _notify('优惠码已应用');
    } catch (e) {
      if (mounted && revision == _revision) _notify('优惠码应用失败，$e');
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _submit() async {
    final cart = ref.read(cartProvider);
    if (_busy || _checking || cart.items.isEmpty || cart.error != null) return;
    setState(() => _saving = true);
    try {
      final response = await ref
          .read(orderRepositoryProvider)
          .createOrderFromCart(
            idempotencyKey: _orderKey ??=
                'order-${DateTime.now().microsecondsSinceEpoch}',
            couponCode: _code.text.trim(),
          );
      if (!mounted) return;
      final order = response['order'] ?? response;
      final id = order['id'] ?? order['ID'] ?? response['order_id'];
      ref.read(cartProvider.notifier).fetchCart(force: true);
      _notify('订单已创建');
      context.go(id == null ? '/console/orders' : '/console/orders/$id');
    } catch (e) {
      _notify('提交失败，$e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _change(
    CartLine row,
    CartMap? changes, {
    bool editing = false,
  }) async {
    if (_busy) return;
    setState(() {
      _saving = true;
      _invalidate();
    });
    final cart = ref.read(cartProvider.notifier);
    try {
      if (changes == null) {
        await cart.removeItem(row.id);
      } else {
        await cart.updateItem(row.id, changes);
      }
    } catch (e) {
      if (editing) rethrow;
      if (mounted) await cart.fetchCart(force: true);
      _notify('更新失败，$e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _remove(CartLine row) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => ConsoleDialog(
        title: '移除商品',
        cancel: '取消',
        confirm: '确定',
        onSubmit: () => Navigator.pop(ctx, true),
        children: [Text('确定要移除这个商品吗？')],
      ),
    );
    if (mounted && ok == true) await _change(row, null);
  }

  Widget _link(String label, VoidCallback? onTap) => TextButton(
    style: TextButton.styleFrom(
      padding: EdgeInsets.zero,
      minimumSize: const Size(0, 36),
      visualDensity: VisualDensity.standard,
    ),
    onPressed: onTap,
    child: Text(label, style: const TextStyle(fontSize: 14)),
  );

  @override
  Widget build(BuildContext context) {
    ref.listen(pageRefreshProvider, (_, event) {
      if (event?.route == '/console/cart') _refresh();
    });
    final cart = ref.watch(cartProvider);
    final catalog = ref.watch(catalogProvider);
    final rows = cart.items.map((item) => CartLine(item, catalog)).toList();
    final count = rows.fold(0, (n, row) => n + row.quantity);
    final subtotal = rows.fold(0, (n, row) => n + row.cents) / 100;
    final total = _preview?['final_total'] == null
        ? subtotal
        : decimal(_preview!['final_total']);
    final busy = _saving || cart.loading;
    void buy() => context.go('/console/buy');
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: DeskList(
          header: const ConsoleHeader('购物车'),
          padding: const EdgeInsets.all(12),
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            ConsolePanel(
              title: '已选配置',
              action: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _link('刷新', busy ? null : _refresh),
                  const SizedBox(width: 14),
                  _link('继续选购', buy),
                ],
              ),
              child: cart.error != null
                  ? _empty('购物车加载失败', _link('重试', _refresh))
                  : rows.isEmpty
                  ? cart.loading
                        ? _empty('正在加载购物车…', null)
                        : _empty('购物车为空', _link('选购云服务器', buy))
                  : LayoutBuilder(
                      builder: (context, box) => Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (box.maxWidth < 690)
                            for (final row in rows) _mobileRow(row, busy)
                          else
                            Table(
                              columnWidths: const {
                                0: FlexColumnWidth(2),
                                1: FlexColumnWidth(1.35),
                                4: FixedColumnWidth(82),
                                6: FixedColumnWidth(134),
                              },
                              defaultVerticalAlignment:
                                  TableCellVerticalAlignment.middle,
                              border: TableBorder(
                                horizontalInside: BorderSide(
                                  color: Theme.of(context).dividerColor,
                                ),
                              ),
                              children: [
                                TableRow(
                                  decoration: BoxDecoration(
                                    color: Theme.of(
                                      context,
                                    ).scaffoldBackgroundColor,
                                  ),
                                  children: [
                                    for (final label in [
                                      '套餐',
                                      '地域 / 线路',
                                      '系统镜像',
                                      '时长',
                                      '数量',
                                      '小计',
                                      '操作',
                                    ])
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 12,
                                        ),
                                        child: Text(label),
                                      ),
                                  ],
                                ),
                                for (final row in rows)
                                  TableRow(
                                    children: [
                                      for (final cell in _cells(row, busy))
                                        Padding(
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 14,
                                          ),
                                          child: cell,
                                        ),
                                    ],
                                  ),
                              ],
                            ),
                          const SizedBox(height: 20),
                          _coupon(busy),
                          const SizedBox(height: 20),
                          const Divider(),
                          const SizedBox(height: 15),
                          Row(
                            children: [
                              Expanded(child: Text('合计 $count 台')),
                              if (_balance != null)
                                Text(
                                  '可用余额 ${money(_balance!)}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onSurfaceVariant,
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      money(total),
                                      style: const TextStyle(
                                        fontSize: 20,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.warning,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              FilledButton(
                                style: FilledButton.styleFrom(
                                  visualDensity: VisualDensity.standard,
                                  minimumSize: const Size(96, 42),
                                ),
                                onPressed: busy || _checking ? null : _submit,
                                child: const Text('提交订单'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _empty(String text, Widget? link) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 64),
    child: Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 14,
      children: [
        Text(
          text,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        ?link,
      ],
    ),
  );

  List<Widget> _cells(CartLine row, bool busy) {
    final secondary = TextStyle(
      fontSize: 12,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
    return [
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            row.name,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          if (row.package != null)
            Text(row.description, style: secondary.copyWith(height: 1.55)),
        ],
      ),
      Text(row.location, style: secondary, textAlign: TextAlign.right),
      Text(row.os, style: secondary),
      Text('${row.months} 个月', style: secondary, textAlign: TextAlign.right),
      Align(
        alignment: Alignment.centerLeft,
        child: SizedBox(
          width: 78,
          height: 40,
          child: DropdownButtonFormField<int>(
            key: ValueKey((row.id, row.quantity, _saving)),
            initialValue: row.quantity,
            isExpanded: true,
            decoration: const InputDecoration(
              contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            ),
            items: [
              for (int n = 1; n <= 99; n++)
                DropdownMenuItem(
                  value: n,
                  child: Text('$n 台', style: const TextStyle(fontSize: 13)),
                ),
            ],
            onChanged: busy
                ? null
                : (v) {
                    if (v != null && v != row.quantity) {
                      _change(row, {'qty': v, 'spec': row.spec});
                    }
                  },
          ),
        ),
      ),
      Text(
        money(row.cents / 100),
        textAlign: TextAlign.right,
        style: const TextStyle(
          color: AppColors.warning,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
      ),
      Wrap(
        spacing: 12,
        children: [
          _link(
            '修改配置',
            busy || row.package == null || row.line == null
                ? null
                : () => showDialog<void>(
                    context: context,
                    barrierDismissible: false,
                    builder: (_) => CartEditor(
                      row: row,
                      save: (changes) => _change(row, changes, editing: true),
                    ),
                  ),
          ),
          _link('移除', busy ? null : () => _remove(row)),
        ],
      ),
    ];
  }

  Widget _mobileRow(CartLine row, bool busy) {
    final cells = _cells(row, busy);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(),
        const SizedBox(height: 14),
        for (int i = 0; i < 6; i += 2) ...[
          Row(
            children: [
              Expanded(flex: 66, child: cells[i]),
              const SizedBox(width: 10),
              Expanded(flex: 34, child: cells[i + 1]),
            ],
          ),
          const SizedBox(height: 6),
        ],
        cells.last,
        const SizedBox(height: 14),
      ],
    );
  }

  Widget _coupon(bool busy) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text('优惠码', style: TextStyle(fontWeight: FontWeight.w500)),
      const SizedBox(height: 10),
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 340),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _code,
                maxLength: 64,
                enabled: !busy,
                onChanged: (_) => setState(_invalidate),
                onSubmitted: (_) => _apply(),
                decoration: const InputDecoration(
                  hintText: '可选，输入优惠码',
                  hintStyle: TextStyle(fontSize: 14),
                  counterText: '',
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(58, 34),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                foregroundColor: Theme.of(context).colorScheme.onSurface,
              ),
              onPressed: busy || _checking ? null : _apply,
              child: Text(_checking ? '验证中' : '使用'),
            ),
          ],
        ),
      ),
      if (_preview case final p?)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            "原价 ${money(decimal(p['original_total']))}　优惠 ${money(decimal(p['discount']))}　应付 ${money(decimal(p['final_total']))}",
            style: const TextStyle(fontSize: 12),
          ),
        ),
    ],
  );
}
