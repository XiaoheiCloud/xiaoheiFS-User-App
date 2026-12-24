import 'dart:math' as math;
import 'package:flutter/material.dart';

import 'cart_line.dart';

class CartEditor extends StatefulWidget {
  const CartEditor({super.key, required this.row, required this.save});
  final CartLine row;
  final Future<void> Function(CartMap) save;
  @override
  State<CartEditor> createState() => _CartEditorState();
}

class _CartEditorState extends State<CartEditor> {
  late final row = widget.row;
  late final addons = cartAddons(row);
  late final cycles = row.catalog.billingCycles
      .where((c) => c['active'] != false)
      .toList();
  late int quantity = row.quantity;
  late int duration = number(row.spec['cycle_qty'], 1);
  late int cycleId = number(row.spec['billing_cycle_id']);
  CartMap? get cycle => lookup(cycles, cycleId);
  int get min => math.max(1, number(cycle?['min_qty']));
  int get max => number(cycle?['max_qty']) > 0
      ? number(cycle?['max_qty'])
      : math.max(12, min);
  int get months =>
      cycle == null ? row.months : duration * number(cycle?['months'], 1);
  bool get valid =>
      quantity > 0 &&
      quantity <= 99 &&
      (cycleId == 0 || cycle != null) &&
      duration >= min &&
      duration <= max &&
      addons.every((a) => !a.incompatible);
  double get estimate {
    final monthly = addons.fold(
      decimal(row.package?['monthly_price']),
      (n, a) => n + a.price * a.amount,
    );
    final multiplier = cycle == null
        ? months
        : decimal(cycle?['multiplier'] ?? cycle?['months']) * duration;
    return ((monthly * 100).round() * multiplier).round() * quantity / 100;
  }

  bool saving = false;
  String? error;

  Future<void> _save() async {
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.save({
        'qty': quantity,
        'spec': {
          ...row.spec,
          for (final a in addons) a.field: a.amount,
          if (cycleId != 0) 'billing_cycle_id': cycleId,
          'cycle_qty': duration,
          'duration_months': months,
        },
      });
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          saving = false;
          error = '保存失败，$e';
        });
      }
    }
  }

  Widget _counter(
    String title,
    int value,
    int from,
    int to,
    ValueChanged<int> update,
  ) {
    final border = BoxDecoration(
      border: Border.all(color: Theme.of(context).dividerTheme.color!),
    );
    Widget change(int delta) => InkWell(
      onTap: value + delta >= from && value + delta <= to
          ? () => setState(() => update(value + delta))
          : null,
      child: Container(
        alignment: Alignment.center,
        width: 32,
        height: 40,
        decoration: border,
        child: Icon(
          delta > 0 ? Icons.add : Icons.remove,
          size: 18,
          color: value + delta < from || value + delta > to
              ? Theme.of(context).disabledColor
              : null,
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title),
        const SizedBox(height: 4),
        Row(
          children: [
            change(-1),
            const SizedBox(width: 4),
            Expanded(
              child: Container(
                alignment: Alignment.center,
                height: 40,
                decoration: border,
                child: Text('$value', style: const TextStyle(fontSize: 16)),
              ),
            ),
            const SizedBox(width: 4),
            change(1),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return PopScope(
      canPop: !saving,
      child: AlertDialog(
        alignment: MediaQuery.sizeOf(context).height < 700
            ? Alignment.center
            : const Alignment(0, .64),
        insetPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 18),
        titlePadding: const EdgeInsets.fromLTRB(20, 14, 12, 0),
        title: Row(
          children: [
            const Expanded(
              child: Text(
                '修改配置',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 18),
              ),
            ),
            IconButton(
              tooltip: '关闭',
              onPressed: saving ? null : () => Navigator.pop(context),
              icon: const Icon(Icons.close, size: 16),
            ),
          ],
        ),
        contentPadding: const EdgeInsets.fromLTRB(28, 10, 28, 6),
        content: SizedBox(
          width: 500,
          child: SingleChildScrollView(
            child: AbsorbPointer(
              absorbing: saving,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${row.name} · ${row.group?['name'] ?? '—'}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 16),
                  for (final a in addons) ...[
                    Row(
                      children: [
                        Expanded(child: Text(a.title)),
                        if (a.incompatible)
                          TextButton(
                            onPressed: () =>
                                setState(() => a.incompatible = false),
                            child: const Text('重置'),
                          )
                        else
                          Text(
                            a.steps == 0 ? '不可扩容' : '+${a.amount} ${a.unit}',
                            style: TextStyle(
                              color: colors.primary,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                      ],
                    ),
                    if (a.incompatible)
                      Text(
                        '原配置 +${a.initial} ${a.unit} 已超出当前规则',
                        style: TextStyle(color: colors.error),
                      ),
                    SizedBox(
                      height: 28,
                      child: Slider(
                        padding: const EdgeInsets.symmetric(horizontal: 7),
                        value: a.position.toDouble(),
                        max: math.max(1, a.steps).toDouble(),
                        divisions: a.steps > 0 ? a.steps : null,
                        onChanged: a.steps == 0 || a.incompatible
                            ? null
                            : (v) => setState(() => a.position = v.round()),
                      ),
                    ),
                    const SizedBox(height: 4),
                  ],
                  if (cycles.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('计费周期'),
                              const SizedBox(height: 4),
                              DropdownButtonFormField<int>(
                                initialValue: cycle == null ? null : cycleId,
                                isExpanded: true,
                                decoration: const InputDecoration(
                                  contentPadding: EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 8,
                                  ),
                                  hintText: '原购买时长',
                                ),
                                items: [
                                  for (final c in cycles)
                                    DropdownMenuItem(
                                      value: number(c['id']),
                                      child: Text(
                                        c['name'] ?? "${c['months']} 个月",
                                      ),
                                    ),
                                ],
                                onChanged: (v) => setState(() {
                                  cycleId = v ?? 0;
                                  duration = min;
                                }),
                              ),
                            ],
                          ),
                        ),
                        if (cycle != null) ...[
                          const SizedBox(width: 10),
                          Expanded(
                            child: _counter(
                              '周期数',
                              duration,
                              min,
                              max,
                              (n) => duration = n,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 8),
                  ],
                  _counter('数量', quantity, 1, 99, (n) => quantity = n),
                  const SizedBox(height: 12),
                  if (valid)
                    Text.rich(
                      TextSpan(
                        text: '共 $months 个月，预计小计 ',
                        children: [
                          TextSpan(
                            text: money(estimate),
                            style: const TextStyle(
                              color: Color(0xffff7200),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const TextSpan(text: '，以保存后报价为准'),
                        ],
                      ),
                      style: TextStyle(
                        fontSize: 14,
                        color: colors.onSurfaceVariant,
                        height: 1.5,
                      ),
                    )
                  else
                    Text(
                      '请确认扩容选项、计费周期及数量',
                      style: TextStyle(color: colors.error),
                    ),
                  if (error != null)
                    Text(error!, style: TextStyle(color: colors.error)),
                ],
              ),
            ),
          ),
        ),
        actionsPadding: const EdgeInsets.fromLTRB(18, 18, 18, 20),
        actions: [
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: colors.outlineVariant,
              foregroundColor: colors.onSurface,
              minimumSize: const Size(64, 36),
              padding: const EdgeInsets.symmetric(horizontal: 16),
            ),
            onPressed: saving ? null : () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: !valid || saving ? null : _save,
            child: Text(saving ? '保存中…' : '保存配置'),
          ),
        ],
      ),
    );
  }
}
