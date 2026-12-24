import '../../widgets/common/provider_payment.dart';
import '../../widgets/common/desk.dart';
import '../cart/cart_line.dart';
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../widgets/common/console_dialog.dart';
import '../../../core/constants/app_colors.dart';

import '../../../core/constants/input_limits.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../core/utils/money_formatter.dart';
import '../../providers/catalog_provider.dart';
import '../../providers/order_provider.dart';
import '../../providers/vps_provider.dart';
import '../../widgets/common/console_header.dart';
import '../../widgets/common/status_tag.dart';

class OrderDetailPage extends ConsumerStatefulWidget {
  final int id;
  const OrderDetailPage({super.key, required this.id});

  @override
  ConsumerState<OrderDetailPage> createState() => _OrderDetailPageState();
}

class _OrderDetailPageState extends ConsumerState<OrderDetailPage> {
  static final RegExp _moneyPattern = RegExp(r'^\d+(\.\d{1,2})?$');
  List<Map<String, dynamic>> _paymentProviders = [];
  Timer? _pollingTimer;
  bool _autoNavigated = false;
  ProviderSubscription<OrderDetailState>? _detailSub;

  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      await ref.read(orderDetailProvider.notifier).fetchDetail(widget.id);
      if (!mounted) return;
      ref.read(catalogProvider.notifier).fetchCatalog();
      await _loadProviders();
    });
    _detailSub = ref.listenManual<OrderDetailState>(orderDetailProvider, (
      prev,
      next,
    ) {
      if ('${next.order?['id'] ?? next.order?['ID']}' != '${widget.id}') {
        _stopPolling();
        return;
      }
      final isProv = _isProvisioning(next);
      if (isProv) {
        _startPolling();
      } else {
        _stopPolling();
      }
      if (!_autoNavigated) {
        _tryAutoNavigate(prev, next);
      }
    });
  }

  @override
  void dispose() {
    _stopPolling();
    _detailSub?.close();
    super.dispose();
  }

  Future<void> _loadProviders() async {
    try {
      final res = await ref
          .read(orderRepositoryProvider)
          .listPaymentProviders();
      final items = res['items'];
      if (mounted && items is List) {
        setState(() {
          _paymentProviders = items
              .whereType<Map<String, dynamic>>()
              .where(
                (e) =>
                    e['enabled'] != false &&
                    (e['key'] ?? e['code'] ?? '').toString().isNotEmpty,
              )
              .toList();
        });
      }
    } catch (_) {}
  }

  Map<String, dynamic>? _findProvider(String? key) {
    if (key == null) return null;
    for (final provider in _paymentProviders) {
      final providerKey =
          provider['key']?.toString() ?? provider['code']?.toString();
      if (providerKey == key) return provider;
    }
    return null;
  }

  List<Map<String, dynamic>> _normalizeSchemaFields(String? schemaJson) {
    if (schemaJson == null || schemaJson.isEmpty) return [];
    try {
      final parsed = jsonDecode(schemaJson);
      if (parsed is List) {
        return parsed.cast<Map<String, dynamic>>();
      }
      if (parsed is Map && parsed['fields'] is List) {
        return (parsed['fields'] as List).cast<Map<String, dynamic>>();
      }
      if (parsed is Map) {
        final props = parsed['properties'] is Map
            ? parsed['properties'] as Map
            : {};
        final required = parsed['required'] is List
            ? Set.from(parsed['required'])
            : <dynamic>{};
        return props.keys.map<Map<String, dynamic>>((key) {
          final prop = props[key] is Map ? props[key] as Map : {};
          final enumValues = prop['enum'] is List ? prop['enum'] as List : null;
          final type = enumValues != null
              ? 'select'
              : prop['format'] == 'password'
              ? 'password'
              : prop['format'] == 'textarea'
              ? 'textarea'
              : prop['type'] == 'number' || prop['type'] == 'integer'
              ? 'number'
              : prop['type'] == 'boolean'
              ? 'boolean'
              : 'text';
          return {
            'key': key,
            'label': prop['title'] ?? prop['label'] ?? key,
            'type': type,
            'required': required.contains(key),
            'placeholder': prop['description'] ?? prop['placeholder'] ?? '',
            'default': prop['default'],
            'options': enumValues != null
                ? enumValues
                      .map(
                        (value) => {'label': value.toString(), 'value': value},
                      )
                      .toList()
                : <Map<String, dynamic>>[],
          };
        }).toList();
      }
    } catch (_) {}
    return [];
  }

  String _providerInstructions(Map<String, dynamic>? provider) {
    final configJson = provider?['config_json']?.toString();
    if (configJson == null || configJson.isEmpty) return '';
    try {
      final parsed = jsonDecode(configJson);
      if (parsed is Map) {
        return parsed['instructions']?.toString() ??
            parsed['notice']?.toString() ??
            '';
      }
    } catch (_) {}
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(orderDetailProvider);

    return Scaffold(
      body: state.loading
          ? const Center(child: CircularProgressIndicator())
          : state.error != null ||
                '${state.order?['id'] ?? state.order?['ID']}' != '${widget.id}'
          ? Center(
              child: TextButton(
                onPressed: () => ref
                    .read(orderDetailProvider.notifier)
                    .fetchDetail(widget.id),
                child: const Text('订单不存在或加载失败，点击重试'),
              ),
            )
          : _buildContent(context, state),
    );
  }

  Widget _buildContent(BuildContext context, OrderDetailState state) {
    final order = state.order ?? {};
    final status = order['status'] ?? order['Status'] ?? '';
    final orderNo = order['order_no'] ?? order['OrderNo'] ?? '';
    final total = order['total_amount'] ?? order['TotalAmount'] ?? 0;
    final createdAt = order['created_at'] ?? order['CreatedAt'] ?? '';
    final catalog = ref.watch(catalogProvider);
    final colors = Theme.of(context).colorScheme;
    final dim = TextStyle(fontSize: 12, color: colors.onSurfaceVariant);
    const strong = TextStyle(fontWeight: FontWeight.w600, fontSize: 16);
    const steps = ['草稿', '待支付', '待审核', '已通过', '开通中', '已完成'];
    final active = _orderStepIndex(status);
    final pending = status == 'pending_payment';
    final balance = double.tryParse('${_findProvider("balance")?["balance"]}');
    final insufficient = balance != null && balance < decimal(total);
    final hasOther = _paymentProviders.any(
      (p) => (p['key'] ?? p['code']) != 'balance',
    );
    void recharge() =>
        context.go('/console/billing?tab=recharge&order=${widget.id}');
    final notice = switch (status) {
      'pending_review' => '等待管理员审核。${order['pending_reason'] ?? ''}',
      'rejected' => '订单已驳回　${order['rejected_reason'] ?? ''}',
      'active' => '订单已完成',
      'pending_payment' when _paymentProviders.isEmpty =>
        '暂无可用支付方式，请刷新订单或联系支持。',
      _ => '',
    };
    return DeskList(
      header: const ConsoleHeader('订单详情'),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(child: Text('订单 #${widget.id}', style: strong)),
                    StatusTag.order(status),
                  ],
                ),
                const SizedBox(height: 14),
                for (final item in state.items)
                  Builder(
                    builder: (ctx) {
                      final row = CartLine(item, catalog);
                      return Column(
                        children: [
                          const Divider(),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                flex: 3,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      item['name'] ?? row.name,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    Text(
                                      _formatSpec(item, catalog.packages),
                                      style: dim.copyWith(height: 1.6),
                                    ),
                                    Text(
                                      "明细 #${item['id'] ?? '—'}　套餐 #${item['package_id'] ?? '—'}",
                                      style: dim,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 10),
                              Flexible(
                                flex: 2,
                                child: Align(
                                  alignment: Alignment.centerRight,
                                  child: Text(
                                    row.location,
                                    style: dim,
                                    textAlign: TextAlign.right,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  "${row.os}\n系统 #${item['system_id'] ?? '—'}",
                                  style: dim,
                                ),
                              ),
                              Text(
                                item['duration_months'] == null
                                    ? '—'
                                    : "${item['duration_months']} 个月",
                                style: dim,
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: Text('${row.quantity} 台', style: dim),
                              ),
                              Text(
                                money(row.cents / 100),
                                style: strong.copyWith(
                                  color: AppColors.warning,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 18),
                        ],
                      );
                    },
                  ),
                const Divider(),
                const SizedBox(height: 14),
                const Text('合计'),
                if (balance != null) Text('可用余额 ${money(balance)}', style: dim),
                if (decimal(order['coupon_discount']) > 0)
                  Text(
                    '已优惠 ${money(decimal(order['coupon_discount']))}',
                    style: dim,
                  ),
                const SizedBox(height: 8),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      money(decimal(total)),
                      style: strong.copyWith(
                        fontSize: 20,
                        color: AppColors.warning,
                      ),
                    ),
                    if (pending || status == 'pending_review')
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          TextButton(
                            onPressed: () => _cancelOrder(context),
                            child: const Text('取消订单'),
                          ),
                          if (pending && insufficient && hasOther)
                            TextButton(
                              onPressed: recharge,
                              child: const Text('去充值'),
                            ),
                          if (pending && insufficient && !hasOther)
                            FilledButton(
                              onPressed: recharge,
                              child: const Text('余额不足，去充值'),
                            )
                          else if (pending)
                            FilledButton(
                              onPressed: _paymentProviders.isEmpty
                                  ? null
                                  : () => _openPayDialog(context, total),
                              child: Text(
                                balance != null && !hasOther ? '余额支付' : '立即支付',
                              ),
                            ),
                        ],
                      ),
                  ],
                ),
                if (notice.isNotEmpty) const SizedBox(height: 16),
                if (notice.isNotEmpty)
                  Container(
                    color: colors.primary.withValues(alpha: .09),
                    padding: const EdgeInsets.all(12),
                    child: Text(notice, style: const TextStyle(fontSize: 13)),
                  ),
                const SizedBox(height: 15),
                InkWell(
                  onTap: () => _copyOrderNo('$orderNo'),
                  child: Text('订单号 $orderNo', style: dim),
                ),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '创建时间 ${DateFormatter.formatIso(createdAt.toString())}',
                        style: dim,
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        ref
                            .read(orderDetailProvider.notifier)
                            .refresh(widget.id);
                        _loadProviders();
                      },
                      child: const Text('刷新订单'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('开通进度', style: strong),
                const SizedBox(height: 12),
                if (active < 0)
                  StatusTag.order(status)
                else
                  LayoutBuilder(
                    builder: (ctx, box) {
                      final cols = box.maxWidth >= 510 ? 6 : 3;
                      return Wrap(
                        runSpacing: 18,
                        children: [
                          for (final (i, label) in steps.indexed)
                            SizedBox(
                              width: box.maxWidth / cols,
                              child: Column(
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: i % cols == 0
                                            ? const SizedBox()
                                            : Divider(
                                                color: i <= active
                                                    ? colors.primary
                                                    : null,
                                              ),
                                      ),
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                        ),
                                        child: i < active
                                            ? Icon(
                                                Icons.check_circle_outline,
                                                color: colors.primary,
                                                size: 23,
                                              )
                                            : CircleAvatar(
                                                radius: 12,
                                                backgroundColor: i == active
                                                    ? colors.primary
                                                    : colors.outlineVariant,
                                                child: Text(
                                                  '${i + 1}',
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    color: i == active
                                                        ? Colors.white
                                                        : colors
                                                              .onSurfaceVariant,
                                                  ),
                                                ),
                                              ),
                                      ),
                                      Expanded(
                                        child: (i + 1) % cols == 0
                                            ? const SizedBox()
                                            : Divider(
                                                color: i < active
                                                    ? colors.primary
                                                    : null,
                                              ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    label,
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: i == active
                                          ? colors.primary
                                          : colors.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      );
                    },
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        _buildPayments(state.payments),
      ],
    );
  }

  Future<void> _copyOrderNo(String orderNo) async {
    await Clipboard.setData(ClipboardData(text: orderNo));
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('订单号已复制')));
  }

  Widget _buildPayments(List<Map<String, dynamic>> payments) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('历史付款', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            if (payments.isEmpty)
              const Text('暂无付款记录')
            else
              ...payments.map((p) {
                final method = p['method'] ?? p['Method'] ?? '';
                final amount = p['amount'] ?? p['Amount'] ?? 0;
                final status = p['status'] ?? p['Status'] ?? '';
                return ListTile(
                  title: Text('$method'),
                  subtitle: Text('状态: $status'),
                  trailing: Text(MoneyFormatter.format(amount)),
                );
              }),
          ],
        ),
      ),
    );
  }

  bool _isProvisioning(OrderDetailState state) {
    final status = state.order?['status'] ?? state.order?['Status'] ?? '';
    if (status.toString().toLowerCase() == 'provisioning') return true;
    for (final item in state.items) {
      final itemStatus = item['status'] ?? item['Status'] ?? '';
      if (itemStatus.toString().toLowerCase() == 'provisioning') return true;
    }
    return false;
  }

  void _startPolling() {
    if (_pollingTimer != null) return;
    _pollingTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      ref.read(orderDetailProvider.notifier).fetchDetail(widget.id);
    });
  }

  void _stopPolling() {
    _pollingTimer?.cancel();
    _pollingTimer = null;
  }

  Future<void> _tryAutoNavigate(
    OrderDetailState? prev,
    OrderDetailState next,
  ) async {
    final prevStatus = prev?.order?['status'] ?? prev?.order?['Status'];
    final nextStatus = next.order?['status'] ?? next.order?['Status'];
    if (prevStatus?.toString() != 'provisioning' ||
        nextStatus?.toString() != 'active') {
      return;
    }
    if (next.items.length != 1) return;
    final orderItemId = next.items.first['id'] ?? next.items.first['ID'];
    if (orderItemId == null) return;
    try {
      final vpsList = await ref.read(vpsRepositoryProvider).listVps();
      final vps = vpsList.firstWhere(
        (row) => row['order_item_id']?.toString() == orderItemId.toString(),
        orElse: () => {},
      );
      final vpsId = vps['id'] ?? vps['ID'];
      if (vpsId == null || _autoNavigated) return;
      _autoNavigated = true;
      _stopPolling();
      if (mounted) {
        context.go('/console/vps/$vpsId');
      }
    } catch (_) {}
  }

  int _orderStepIndex(String? status) {
    final steps = [
      'draft',
      'pending_payment',
      'pending_review',
      'approved',
      'provisioning',
      'active',
    ];
    final idx = steps.indexOf((status ?? '').toLowerCase());
    return idx;
  }

  Map<String, dynamic>? _findPackage(
    List<Map<String, dynamic>> packages,
    dynamic packageId,
  ) {
    if (packageId == null) return null;
    final pid = packageId.toString();
    for (final pkg in packages) {
      if ((pkg['id'] ?? pkg['ID'] ?? '').toString() == pid) return pkg;
    }
    return null;
  }

  String _formatSpec(
    Map<String, dynamic> item,
    List<Map<String, dynamic>> packages,
  ) {
    final rawSpec = item['spec'] ?? item['Spec'];
    Map<String, dynamic> specMap = {};
    if (rawSpec is String) {
      try {
        specMap = jsonDecode(rawSpec) is Map
            ? Map<String, dynamic>.from(jsonDecode(rawSpec))
            : {};
      } catch (_) {}
    } else if (rawSpec is Map) {
      specMap = rawSpec.cast<String, dynamic>();
    }

    final packageId = item['package_id'] ?? item['PackageID'];
    final pkg = _findPackage(packages, packageId);
    final baseCores = int.tryParse('${pkg?['cores'] ?? pkg?['cpu'] ?? 0}') ?? 0;
    final baseMem =
        int.tryParse('${pkg?['memory_gb'] ?? pkg?['mem_gb'] ?? 0}') ?? 0;
    final baseDisk = int.tryParse('${pkg?['disk_gb'] ?? 0}') ?? 0;
    final baseBw = int.tryParse('${pkg?['bandwidth_mbps'] ?? 0}') ?? 0;

    final addCores = int.tryParse('${specMap['add_cores'] ?? 0}') ?? 0;
    final addMem = int.tryParse('${specMap['add_mem_gb'] ?? 0}') ?? 0;
    final addDisk = int.tryParse('${specMap['add_disk_gb'] ?? 0}') ?? 0;
    final addBw = int.tryParse('${specMap['add_bw_mbps'] ?? 0}') ?? 0;

    final totalCores = baseCores + addCores;
    final totalMem = baseMem + addMem;
    final totalDisk = baseDisk + addDisk;
    final totalBw = baseBw + addBw;

    final duration =
        specMap['duration_months'] ??
        item['duration_months'] ??
        item['DurationMonths'];

    final parts = <String>[];
    if (totalCores > 0 || totalMem > 0 || totalDisk > 0 || totalBw > 0) {
      parts.add('CPU $totalCores');
      parts.add('内存 ${totalMem}G');
      parts.add('磁盘 ${totalDisk}G');
      parts.add('带宽 ${totalBw}M');
    }
    if (duration != null && duration.toString().isNotEmpty) {
      parts.add('时长 $duration 个月');
    }
    return parts.isEmpty ? '-' : parts.join(' / ');
  }

  Future<void> _cancelOrder(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => ConsoleDialog(
        title: '取消订单',
        cancel: '返回',
        confirm: '确认取消',
        onSubmit: () => Navigator.pop(ctx, true),
        children: [Text('订单 #${widget.id} 取消后无法恢复。')],
      ),
    );
    if (!mounted || confirmed != true) return;
    try {
      await ref.read(orderRepositoryProvider).cancelOrder(widget.id);
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('订单已取消')));
        await ref.read(orderDetailProvider.notifier).fetchDetail(widget.id);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  Future<void> _openPayDialog(BuildContext context, dynamic total) async {
    String? method;
    var amountString = decimal(total).toStringAsFixed(2),
        note = '',
        tradeNo = '',
        screenshot = '';
    bool busy = false;
    String? error;
    final balance = double.tryParse('${_findProvider("balance")?["balance"]}');
    final insufficient = balance != null && balance < decimal(total);
    final Map<String, dynamic> extraValues = {};

    List<Map<String, dynamic>> schemaFields = [];
    String instructions = '';

    int? schemaFieldLimit(String key) {
      final lower = key.toLowerCase();
      if (lower == 'method') return InputLimits.paymentMethod;
      if (lower == 'note') return InputLimits.paymentNote;
      if (lower == 'approval' ||
          lower.contains('approval') ||
          lower.contains('reason')) {
        return InputLimits.approval;
      }
      if (lower == 'screenshot_url') return InputLimits.screenshotUrl;
      return null;
    }

    void setProviderFields(String? key) {
      method = key;
      final provider = _findProvider(key);
      instructions = _providerInstructions(provider);
      if (provider != null &&
          [
            'approval',
            'balance',
            'custom',
            'yipay',
          ].contains(provider['key'])) {
        schemaFields = [];
      } else {
        schemaFields = _normalizeSchemaFields(
          provider?['schema_json']?.toString(),
        );
      }
      error = null;
      if (key == 'wechat_jsapi' &&
          !schemaFields.any((field) => field['key'] == 'openid'))
        schemaFields = [
          ...schemaFields,
          {'key': 'openid', 'label': '微信 OpenID', 'required': true},
        ];
      extraValues.clear();
      for (final field in schemaFields) {
        final fieldKey = field['key']?.toString() ?? '';
        final defaultValue = field['default'];
        extraValues[fieldKey] = defaultValue;
      }
    }

    if (_paymentProviders.length == 1) {
      final provider = _paymentProviders.single;
      setProviderFields((provider['key'] ?? provider['code'])?.toString());
    }

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) => ConsoleDialog(
          title: '发起支付',
          busy: busy,
          error: error,
          confirm: method == 'approval' ? '提交付款信息' : '确认支付',
          onSubmit: method == null || (method == 'balance' && insufficient)
              ? null
              : () async {
                  final amountText = amountString.trim();
                  final amount = double.tryParse(amountText) ?? 0;
                  if (method == 'approval' &&
                      (!_moneyPattern.hasMatch(amountText) || amount <= 0)) {
                    setModalState(() => error = '请输入有效金额，最多保留两位小数');
                    return;
                  }
                  for (final field in schemaFields) {
                    final key = field['key']?.toString() ?? '';
                    final val = extraValues[key];
                    final limit = schemaFieldLimit(key);
                    if (limit != null &&
                        val is String &&
                        runeLength(val.trim()) > limit) {
                      setModalState(
                        () =>
                            error = '${field["label"] ?? key}长度不能超过 $limit 个字符',
                      );
                      return;
                    }
                    if ((field['required'] == true || key == 'openid') &&
                        (val == null || val.toString().trim().isEmpty)) {
                      setModalState(
                        () => error = '请填写${field["label"] ?? key}',
                      );
                      return;
                    }
                  }
                  setModalState(() {
                    busy = true;
                    error = null;
                  });
                  try {
                    if (method == 'approval') {
                      await ref
                          .read(orderRepositoryProvider)
                          .submitOrderPayment(
                            widget.id,
                            {
                              'method': method,
                              'amount': amount,
                              if (note.isNotEmpty) 'note': note,
                              if (tradeNo.isNotEmpty) 'trade_no': tradeNo,
                              if (screenshot.isNotEmpty)
                                'screenshot_url': screenshot,
                            },
                            idempotencyKey:
                                'pay-${DateTime.now().millisecondsSinceEpoch}',
                          );
                      if (context.mounted) {
                        Navigator.pop(context);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('已提交审核支付信息')),
                        );
                        await ref
                            .read(orderDetailProvider.notifier)
                            .fetchDetail(widget.id);
                      }
                      return;
                    }

                    final extra = <String, dynamic>{};
                    for (final field in schemaFields) {
                      final key = field['key']?.toString() ?? '';
                      final value = extraValues[key];
                      if (value != null &&
                          (!(value is String) || value.trim().isNotEmpty)) {
                        extra[key] = value;
                      }
                    }

                    final payload = {'method': method, 'extra': extra};
                    final res = await ref
                        .read(orderRepositoryProvider)
                        .createOrderPayment(widget.id, payload);
                    final result = res['data'] ?? res;
                    if (context.mounted) {
                      Navigator.pop(context);
                      if (!mounted) return;
                      await _handlePaymentResult(
                        this.context,
                        method ?? '',
                        result,
                      );
                      if (!mounted) return;
                      await ref
                          .read(orderDetailProvider.notifier)
                          .fetchDetail(widget.id);
                    }
                  } catch (e) {
                    if (context.mounted)
                      setModalState(() {
                        busy = false;
                        error = e.toString();
                      });
                  }
                },
          children: [
            DropdownButtonFormField<String>(
              initialValue: method,
              isExpanded: true,
              decoration: const InputDecoration(labelText: '支付方式'),
              items: _paymentProviders
                  .map(
                    (e) => DropdownMenuItem<String>(
                      value: e['key']?.toString() ?? e['code']?.toString(),
                      child: Text(
                        e['name']?.toString() ?? e['label']?.toString() ?? '方式',
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (value) {
                setModalState(() {
                  setProviderFields(value);
                });
              },
            ),
            if (instructions.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.primary.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(instructions),
              ),
            ],

            if (method == 'balance') ...[
              const SizedBox(height: 12),
              DialogNote(
                '钱包余额　¥ ${balance?.toStringAsFixed(2) ?? "—"}${insufficient ? "　余额不足" : ""}',
                warning: insufficient,
              ),
            ],
            if (method == 'approval') ...[
              const SizedBox(height: 16),
              const FieldTitle('付款金额'),
              TextFormField(
                initialValue: amountString,
                onChanged: (v) => amountString = v,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(suffixText: '元'),
              ),
              const SizedBox(height: 12),
              const FieldTitle('交易号'),
              TextField(
                onChanged: (v) => tradeNo = v.trim(),
                maxLength: 128,
                decoration: const InputDecoration(
                  hintText: '请输入交易号',
                  counterText: '',
                ),
              ),
              const SizedBox(height: 12),
              const FieldTitle('截图 URL'),
              TextField(
                onChanged: (v) => screenshot = v.trim(),
                maxLength: InputLimits.screenshotUrl,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                  hintText: '请输入付款截图链接',
                  counterText: '',
                ),
              ),
              const SizedBox(height: 12),
              const FieldTitle('备注'),
              TextField(
                onChanged: (v) => note = v.trim(),
                maxLength: InputLimits.paymentNote,
                minLines: 3,
                maxLines: 5,
                decoration: const InputDecoration(hintText: '请输入备注信息'),
              ),
            ],
            if (schemaFields.isNotEmpty) const SizedBox(height: 12),
            ...schemaFields.map((field) {
              final fieldKey = field['key']?.toString() ?? '';
              final fieldLabel = field['label']?.toString() ?? fieldKey;
              final fieldType = field['type']?.toString() ?? 'text';
              final fieldPlaceholder = field['placeholder']?.toString() ?? '';
              final isRequired = field['required'] == true;
              if (fieldType == 'select') {
                final options = field['options'] is List
                    ? field['options'] as List
                    : [];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: DropdownButtonFormField<dynamic>(
                    value: extraValues[fieldKey],
                    decoration: InputDecoration(labelText: fieldLabel),
                    items: options
                        .map(
                          (opt) => DropdownMenuItem<dynamic>(
                            value: opt['value'],
                            child: Text(
                              opt['label']?.toString() ??
                                  opt['value']?.toString() ??
                                  '',
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (value) => setModalState(() {
                      extraValues[fieldKey] = value;
                    }),
                  ),
                );
              }
              if (fieldType == 'boolean') {
                final value = extraValues[fieldKey] == true;
                return SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(fieldLabel),
                  value: value,
                  onChanged: (val) => setModalState(() {
                    extraValues[fieldKey] = val;
                  }),
                );
              }

              final maxLength = schemaFieldLimit(fieldKey);
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: TextFormField(
                  key: ValueKey('$method-$fieldKey'),
                  initialValue: extraValues[fieldKey]?.toString(),
                  keyboardType: fieldType == 'number'
                      ? TextInputType.number
                      : TextInputType.text,
                  obscureText: fieldType == 'password',
                  maxLines: fieldType == 'textarea' ? 3 : 1,
                  maxLength: maxLength,
                  decoration: InputDecoration(
                    labelText: isRequired ? '$fieldLabel *' : fieldLabel,
                    hintText: fieldPlaceholder,
                  ),
                  onChanged: (value) => extraValues[fieldKey] = value,
                ),
              );
            }).toList(),
          ],
        ),
      ),
    );
  }

  Future<void> _handlePaymentResult(
    BuildContext context,
    String method,
    Map<String, dynamic> result,
  ) async {
    final extra = result['extra'] is Map<String, dynamic>
        ? result['extra'] as Map<String, dynamic>
        : <String, dynamic>{};
    if (method == 'balance' || method == 'approval') {
      final text =
          extra['instructions'] ??
          (method == 'balance' ? '已提交余额支付，请核对订单状态' : '已提交付款信息');
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('$text')));
      return;
    }
    await showProviderPayment(context, result, title: '订单支付');
  }
}
