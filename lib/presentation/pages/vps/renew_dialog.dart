import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../providers/catalog_provider.dart';
import '../../providers/vps_provider.dart';
import '../../widgets/common/console_dialog.dart';

Future<void> showRenewDialog(
  BuildContext context,
  Map<String, dynamic> instance, {
  bool monthly = false,
}) async {
  final path = await showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _RenewDialog(instance, monthly),
  );
  if (context.mounted && path != null) context.go(path);
}

class _RenewDialog extends ConsumerStatefulWidget {
  const _RenewDialog(this.instance, this.monthly);
  final Map<String, dynamic> instance;
  final bool monthly;
  @override
  ConsumerState<_RenewDialog> createState() => _RenewDialogState();
}

class _RenewDialogState extends ConsumerState<_RenewDialog> {
  int? cycle;
  int qty = 1;
  bool busy = false, conflict = false;
  String? error;
  Future<void> submit(int months) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final row = widget.instance;
      final id = int.parse('${row['id'] ?? row['ID']}');
      final result = await ref.read(vpsRepositoryProvider).createRenewOrder(
        id,
        {'duration_months': months},
      );
      final order = result['order'] ?? result;
      final orderId = order['id'] ?? order['ID'] ?? result['order_id'];
      if (mounted)
        Navigator.pop(
          context,
          orderId == null ? '/console/orders' : '/console/orders/$orderId',
        );
    } catch (e) {
      if (!mounted) return;
      final body = e is DioException ? e.response?.data : null;
      setState(() {
        busy = false;
        conflict = e is DioException && e.response?.statusCode == 409;
        error =
            (body is Map ? body['error'] ?? body['message'] : null)
                ?.toString() ??
            (conflict ? '已有待处理续费订单' : '续费失败，请稍后重试');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (conflict)
      return ConsoleDialog(
        title: '已有待处理续费订单',
        confirm: '去订单列表处理',
        cancel: '我知道了',
        onSubmit: () => Navigator.pop(context, '/console/orders'),
        children: [DialogNote(error!, warning: true)],
      );
    final row = widget.instance;
    final catalog = ref.watch(catalogProvider);
    final cycles = catalog.billingCycles
        .where((c) => c['active'] != false && c['id'] != null)
        .toList();
    final current =
        cycles.where((c) => c['id'] == cycle).firstOrNull ?? cycles.firstOrNull;
    final limit = widget.monthly ? 120 : 24;
    final months =
        qty * (widget.monthly ? 1 : int.tryParse('${current?['months']}') ?? 1);
    final price = double.tryParse(
      '${row['monthly_price'] ?? row['MonthlyPrice']}',
    );
    final ready = widget.monthly || current != null && !catalog.loading;
    return ConsoleDialog(
      title: '续费 · ${row['name'] ?? row['Name'] ?? row['id']}',
      confirm: '生成续费订单',
      busy: busy,
      error: error,
      onSubmit: ready ? () => submit(months) : null,
      children: [
        if (!widget.monthly) ...[
          const FieldTitle('续费周期'),
          if (catalog.loading)
            const LinearProgressIndicator()
          else if (current == null)
            TextButton(
              onPressed: () =>
                  ref.read(catalogProvider.notifier).fetchCatalog(force: true),
              child: const Text('暂无可用周期，重新加载'),
            )
          else
            DropdownButtonFormField<int>(
              initialValue: current['id'],
              isExpanded: true,
              items: [
                for (final c in cycles)
                  DropdownMenuItem(
                    value: c['id'],
                    child: Text("${c['name']}（${c['months']} 个月）"),
                  ),
              ],
              onChanged: (v) => setState(() => cycle = v),
            ),
          const SizedBox(height: 16),
        ],
        FieldTitle(widget.monthly ? '续费时长' : '购买数量'),
        Row(
          children: [
            OutlinedButton(
              onPressed: qty > 1 ? () => setState(() => qty--) : null,
              child: const Icon(Icons.remove, size: 17),
            ),
            Expanded(
              child: DropdownButtonHideUnderline(
                child: DropdownButton<int>(
                  isExpanded: true,
                  value: qty,
                  menuMaxHeight: 260,
                  items: [
                    for (int i = 1; i <= limit; i++)
                      DropdownMenuItem(
                        value: i,
                        child: Center(
                          child: Text(
                            '$i ${widget.monthly ? "个月" : "个周期"}',
                            style: const TextStyle(fontSize: 14),
                          ),
                        ),
                      ),
                  ],
                  onChanged: (n) => setState(() => qty = n ?? qty),
                ),
              ),
            ),
            OutlinedButton(
              onPressed: qty < limit ? () => setState(() => qty++) : null,
              child: const Icon(Icons.add, size: 17),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (ready)
          DialogNote(
            '续费 $months 个月${price == null ? '' : '　预计合计 ¥${(price * months).toStringAsFixed(2)}'}\n实际金额以订单为准。',
          ),
      ],
    );
  }
}
