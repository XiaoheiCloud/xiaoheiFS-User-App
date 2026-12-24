import 'dart:math' as math;
import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/constants/app_colors.dart';
import '../../providers/catalog_provider.dart';
import '../../providers/cart_provider.dart';
import '../../providers/order_provider.dart';
import '../../widgets/common/console_header.dart';
import '../../widgets/common/console_panel.dart';
import '../../widgets/common/desk.dart';
import '../cart/cart_line.dart';

class BuyVpsPage extends ConsumerStatefulWidget {
  const BuyVpsPage({super.key});
  @override
  ConsumerState<BuyVpsPage> createState() => _BuyVpsPageState();
}

class _BuyVpsPageState extends ConsumerState<BuyVpsPage> {
  int? typeId, regionId, groupId, packageId, imageId, cycleId;
  int periods = 1, imageRequest = 0;
  late int quantity = _initialQuantity();
  int _initialQuantity() {
    final n = number(GoRouterState.of(context).uri.queryParameters['count']);
    return n >= 1 && n <= 10 ? n : 1;
  }

  bool loadingImages = false, busy = false;
  final code = TextEditingController();
  final positions = <String, int>{};
  List<CartMap> images = [];
  double? discounted;
  String? failure;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) ref.read(catalogProvider.notifier).fetchCatalog(force: true);
    });
  }

  @override
  void dispose() {
    code.dispose();
    super.dispose();
  }

  void select(VoidCallback change) {
    setState(() {
      change();
      discounted = null;
      failure = null;
    });
  }

  Future<void> loadImages(CartMap? group, List<CartMap> catalog) async {
    final request = ++imageRequest;
    final id = group?['id'];
    final line = group?['line_id'];
    setState(() {
      images = [];
      imageId = null;
      loadingImages = id != null;
    });
    if (id == null) return;
    final local = catalog
        .where(
          (row) =>
              row['plan_group_id'] == id ||
              (row['plan_group_id'] == null &&
                  line != null &&
                  row['line_id'] == line),
        )
        .toList();
    try {
      final list = await ref
          .read(catalogRepositoryProvider)
          .listSystemImages(
            planGroupId: number(id),
            lineId: line == null ? null : number(line),
          );
      if (!mounted || request != imageRequest) return;
      images = (list.isEmpty && line == null ? local : list)
          .where((row) => row['enabled'] != false && row['Enabled'] != false)
          .map(
            (row) => <String, dynamic>{
              ...row,
              'name': row['name'] ?? row['Name'],
              'id': number(row['id'] ?? row['ID']),
            },
          )
          .where((row) => row['id'] > 0)
          .toList();
    } catch (_) {
      if (!mounted || request != imageRequest) return;
      images = local.where((row) => row['enabled'] != false).toList();
    }
    setState(() {
      loadingImages = false;
      imageId = images.firstOrNull?['id'];
    });
  }

  Future<void> checkout(String action, CartMap item) async {
    if (busy) return;
    setState(() {
      busy = true;
      failure = null;
    });
    final coupon = code.text.trim();
    final order = {
      'items': [item],
      if (coupon.isNotEmpty) 'coupon_code': coupon,
    };
    try {
      if (action == 'cart') {
        await ref.read(cartProvider.notifier).addItem(item);
        if (mounted) context.go('/console/cart');
      } else if (action == 'coupon') {
        final result = await ref
            .read(orderRepositoryProvider)
            .previewCoupon(order);
        if (!mounted) return;
        final total = double.tryParse('${result['final_total']}');
        if (total == null) throw const FormatException('无法获取优惠金额');
        setState(() => discounted = total);
      } else {
        final result = await ref
            .read(orderRepositoryProvider)
            .createOrderItems(
              order,
              idempotencyKey: 'order-${DateTime.now().microsecondsSinceEpoch}',
            );
        final row = result['order'] ?? result;
        final id = row['id'] ?? row['ID'] ?? row['order_id'];
        if (mounted)
          context.go(id == null ? '/console/orders' : '/console/orders/$id');
      }
    } catch (e) {
      if (mounted)
        setState(() => failure = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(catalogProvider);
    final cs = Theme.of(context).colorScheme;
    final params = GoRouterState.of(context).uri.queryParameters;
    bool visible(CartMap row) =>
        row['active'] != false && row['visible'] != false;
    bool sold(CartMap row) => number(row['capacity_remaining'], -1) == 0;
    CartMap? choose(List<CartMap> rows, int? id) {
      final current = lookup(rows, id);
      return current != null && !sold(current)
          ? current
          : rows.where((r) => !sold(r)).firstOrNull;
    }

    final types = catalog.goodsTypes.where(visible).toList();
    if (catalog.goodsTypes.isEmpty &&
        catalog.regions.any((r) => r['goods_type_id'] == 0)) {
      types.add({'id': 0, 'name': '云服务器'});
    }
    final type = choose(types, typeId);
    final regions = catalog.regions
        .where((r) => visible(r) && r['goods_type_id'] == type?['id'])
        .toList();
    final region = choose(regions, regionId);
    final groups = catalog.planGroups
        .where(
          (g) =>
              visible(g) &&
              g['goods_type_id'] == type?['id'] &&
              g['region_id'] == region?['id'],
        )
        .toList();
    final group = choose(groups, groupId);
    final packages = catalog.packages
        .where((p) => visible(p) && p['plan_group_id'] == group?['id'])
        .toList();
    final plan = params['plan'] ?? 'standard';
    final match = const {
      'basic': '基础型',
      'standard': '标准型',
      'performance': '高性能型',
      'enterprise': '企业型',
    }[plan];
    final preferred = packages
        .where(
          (p) =>
              '${p['id']}' == plan ||
              match != null && '${p['name']}'.contains(match),
        )
        .firstOrNull;
    final pkg = choose(packages, packageId ?? preferred?['id']);
    final cycles = catalog.billingCycles.where(visible).toList();
    final requestedMonths = number(params['months'], 1);
    final supported =
        cycles.where((c) {
            final m = number(c['months']);
            if (m <= 0 || requestedMonths % m != 0) return false;
            final q = requestedMonths ~/ m;
            final low = math.max(1, number(c['min_qty']));
            final high = number(c['max_qty']);
            return q >= low && q <= (high > 0 ? high : math.max(12, low));
          }).toList()
          ..sort((a, b) => number(b['months']).compareTo(number(a['months'])));
    final preferredCycle = supported.firstOrNull;
    final cycle = choose(cycles, cycleId ?? preferredCycle?['id']);
    final minimum = math.max(1, number(cycle?['min_qty']));
    final maximum = number(cycle?['max_qty']) > 0
        ? number(cycle?['max_qty'])
        : math.max(minimum, 12);
    final initialPeriods = cycleId == null && preferredCycle != null
        ? requestedMonths ~/ number(preferredCycle['months'])
        : periods;
    final count = initialPeriods
        .clamp(minimum, math.max(minimum, maximum))
        .toInt();
    final months = number(cycle?['months'], 1) * count;
    final multiplier =
        decimal(cycle?['multiplier'] ?? cycle?['months'] ?? 1) * count;
    final groupChanged = groupId != group?['id'];
    if (groupChanged) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || groupId == group?['id']) return;
        groupId = group?['id'];
        positions.clear();
        discounted = null;
        loadImages(group, catalog.systemImages);
      });
    }
    final image = groupChanged ? null : lookup(images, imageId);
    final line = CartLine({'package_id': pkg?['id']}, catalog);
    final addons = cartAddons(line);
    for (final addon in addons) {
      addon.position = (positions[addon.key] ?? 0).clamp(0, addon.steps);
    }
    final monthly =
        decimal(pkg?['monthly_price']) +
        addons.fold<double>(0, (sum, a) => sum + a.amount * a.price);
    final total =
        discounted ??
        ((monthly * 100).round() * multiplier).round() * quantity / 100;
    var available = 10;
    for (final row in [group, pkg]) {
      final remaining = number(row?['capacity_remaining'], -1);
      if (remaining >= 0) available = math.min(available, remaining);
    }
    final ready =
        !busy &&
        !catalog.loading &&
        catalog.error == null &&
        pkg != null &&
        image != null &&
        quantity <= available &&
        count <= maximum;
    final item = <String, dynamic>{
      'package_id': pkg?['id'],
      'system_id': image?['id'],
      'qty': quantity,
      'spec': {
        for (final a in addons) a.field: a.amount,
        if (cycle != null) 'billing_cycle_id': cycle['id'],
        'cycle_qty': count,
        'duration_months': months,
      },
    };
    Widget field(String title, Widget child) => Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: TextStyle(color: cs.onSurfaceVariant)),
          const SizedBox(height: 9),
          child,
        ],
      ),
    );
    Widget choices(
      List<CartMap> rows,
      CartMap? current,
      void Function(int) change, {
      bool duration = false,
      bool system = false,
    }) => Wrap(
      runSpacing: 8,
      spacing: 8,
      children: [
        for (final row in rows)
          DeskChoice(
            selected: current == row,
            onTap: sold(row) ? null : () => select(() => change(row['id'])),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 11),
            child: system
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SystemIcon("${row['name']} ${row['type']}"),
                      const SizedBox(width: 6),
                      Flexible(child: Text("${row['name']}")),
                    ],
                  )
                : Text(
                    duration
                        ? '${row['months']} 个月'
                        : "${row['name']}${sold(row) ? ' · 售罄' : ''}",
                  ),
          ),
        if (rows.isEmpty) Text(duration ? '1 个月' : '暂无可用选项'),
      ],
    );
    return Scaffold(
      body: AbsorbPointer(
        absorbing: busy,
        child: DeskList(
          header: const ConsoleHeader('选购云服务器'),
          children: [
            if (catalog.loading) const LinearProgressIndicator(),
            if (catalog.error != null)
              TextButton(
                onPressed: () => ref
                    .read(catalogProvider.notifier)
                    .fetchCatalog(force: true),
                child: const Text('加载购买配置失败，重试'),
              ),
            ConsolePanel(
              title: '基础配置',
              action: TextButton(
                onPressed: () => openGuide(context, '/docs/instance'),
                child: const Text('选购指南'),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (types.length > 1)
                    field(
                      '商品类型',
                      choices(types, type, (id) {
                        typeId = id;
                        regionId = null;
                        groupId = null;
                        packageId = null;
                      }),
                    ),
                  field(
                    '地域',
                    choices(regions, region, (id) {
                      regionId = id;
                      groupId = null;
                      packageId = null;
                    }),
                  ),
                  field(
                    '线路',
                    choices(groups, group, (id) {
                      if (id != groupId) {
                        groupId = null;
                        packageId = null;
                        positions.clear();
                        final row = lookup(groups, id);
                        groupId = id;
                        loadImages(row, catalog.systemImages);
                      }
                    }),
                  ),
                  field(
                    '实例套餐',
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (packages.isEmpty) const Text('暂无可用套餐'),
                        for (final p in packages)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: DeskChoice(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 14,
                              ),
                              selected: p == pkg,
                              onTap: sold(p)
                                  ? null
                                  : () => select(() => packageId = p['id']),
                              child: Column(
                                children: [
                                  Row(
                                    children: [
                                      Icon(
                                        p == pkg
                                            ? Icons.radio_button_checked
                                            : Icons.radio_button_off,
                                        size: 16,
                                        color: p == pkg
                                            ? cs.primary
                                            : cs.outline,
                                      ),
                                      const SizedBox(width: 7),
                                      Expanded(
                                        child: Text(
                                          '${p['name']}',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w600,
                                            fontSize: 15,
                                            color: cs.onSurface,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        sold(p)
                                            ? '售罄'
                                            : '¥${p['monthly_price']} / 月',
                                        style: const TextStyle(
                                          fontSize: 15,
                                          color: AppColors.warning,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 9),
                                  DefaultTextStyle.merge(
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: cs.onSurfaceVariant,
                                    ),
                                    child: Wrap(
                                      alignment: WrapAlignment.spaceBetween,
                                      spacing: 12,
                                      children: [
                                        Text("${p['cores']} 核"),
                                        Text("${p['memory_gb']} GB"),
                                        Text("${p['disk_gb']} GB"),
                                        Text("${p['bandwidth_mbps']} Mbps"),
                                      ],
                                    ),
                                  ),
                                ],
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  field(
                    '系统镜像',
                    loadingImages
                        ? const LinearProgressIndicator()
                        : images.isEmpty
                        ? TextButton(
                            onPressed: () =>
                                loadImages(group, catalog.systemImages),
                            child: const Text('暂无可用镜像　重新加载'),
                          )
                        : choices(
                            images,
                            image,
                            (id) => imageId = id,
                            system: true,
                          ),
                  ),
                  field(
                    '购买时长',
                    choices(cycles, cycle, (id) {
                      cycleId = id;
                      periods = 1;
                    }, duration: true),
                  ),
                  field(
                    '购买数量',
                    Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        DropdownButton<int>(
                          value: quantity,
                          items: [
                            for (int i = 1; i <= 10; i++)
                              DropdownMenuItem(
                                value: i,
                                enabled: i <= available,
                                child: Text('$i 台'),
                              ),
                          ],
                          onChanged: (v) => select(() => quantity = v!),
                        ),
                        if (cycle != null) ...[
                          const Text('周期数量'),
                          IconButton(
                            onPressed: count > minimum
                                ? () => select(() {
                                    cycleId = cycle['id'];
                                    periods = count - 1;
                                  })
                                : null,
                            icon: const Icon(Icons.remove),
                          ),
                          Text('$count'),
                          IconButton(
                            onPressed: count < maximum
                                ? () => select(() {
                                    cycleId = cycle['id'];
                                    periods = count + 1;
                                  })
                                : null,
                            icon: const Icon(Icons.add),
                          ),
                          Text("${cycle['name']} × $count，共 $months 个月"),
                        ],
                        if (quantity > available)
                          Text(
                            '当前余量 $available 台，请调整数量',
                            style: const TextStyle(color: AppColors.warning),
                          ),
                      ],
                    ),
                  ),
                  field(
                    '附加配置',
                    Column(
                      children: [
                        for (final a in addons) ...[
                          Row(
                            children: [
                              Expanded(child: Text(a.title)),
                              Text(
                                a.steps == 0
                                    ? '已禁用'
                                    : a.amount == 0
                                    ? '不添加'
                                    : '+${a.amount} ${a.unit} · +${money(a.amount * a.price)}/月',
                              ),
                            ],
                          ),
                          Slider(
                            value: a.position.toDouble(),
                            max: math.max(1, a.steps).toDouble(),
                            divisions: a.steps > 0 ? a.steps : null,
                            onChanged: a.steps == 0
                                ? null
                                : (v) => select(
                                    () => positions[a.key] = v.round(),
                                  ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  field(
                    '优惠码',
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: code,
                            onChanged: (_) => select(() {}),
                            decoration: const InputDecoration(
                              hintText: '可选，输入优惠码',
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton(
                          onPressed: ready && code.text.trim().isNotEmpty
                              ? () => checkout('coupon', item)
                              : null,
                          child: const Text('使用'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: Material(
        color: cs.surface,
        elevation: 5,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (failure != null)
                  Text(
                    failure!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: cs.error),
                  ),
                Text(
                  [
                    pkg?['name'] ?? '请选择实例套餐',
                    region?['name'],
                    image?['name'],
                  ].whereType<String>().join('　'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13),
                ),
                const SizedBox(height: 7),
                Row(
                  children: [
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          money(total),
                          style: const TextStyle(
                            color: AppColors.warning,
                            fontWeight: FontWeight.bold,
                            fontSize: 18,
                          ),
                        ),
                      ),
                    ),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.standard,
                        padding: const EdgeInsets.symmetric(horizontal: 9),
                        foregroundColor: cs.onSurface,
                      ),
                      onPressed: ready ? () => checkout('cart', item) : null,
                      child: const Text('加入购物车'),
                    ),
                    const SizedBox(width: 6),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        visualDensity: VisualDensity.standard,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      onPressed: ready ? () => checkout('order', item) : null,
                      child: const Text('提交订单'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
