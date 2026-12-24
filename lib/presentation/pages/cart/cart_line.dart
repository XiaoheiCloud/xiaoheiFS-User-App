import '../../providers/catalog_provider.dart';

typedef CartMap = Map<String, dynamic>;

int number(dynamic value, [int fallback = 0]) =>
    int.tryParse('$value') ?? fallback;
double decimal(dynamic value) => double.tryParse('$value') ?? 0;
String money(num amount) => '¥${amount.toStringAsFixed(2)}';

CartMap? lookup(List<CartMap> rows, dynamic id) => id == null
    ? null
    : rows.where((row) => '${row['id']}' == '$id').firstOrNull;

class CartLine {
  CartLine(this.item, this.catalog);
  final CartMap item;
  final CatalogState catalog;
  int get id => number(item['id'] ?? item['ID']);
  int get quantity => number(item['qty'] ?? item['quantity'], 1);
  // amount is the server's line subtotal. Only legacy price is per unit.
  int get cents =>
      ((item['amount'] != null
                  ? decimal(item['amount'])
                  : decimal(item['price']) * quantity) *
              100)
          .round();
  late final CartMap spec = item['spec'] is Map
      ? Map<String, dynamic>.from(item['spec'])
      : {};
  late final package = lookup(catalog.packages, item['package_id']);
  late final group = lookup(catalog.planGroups, package?['plan_group_id']);
  late final line =
      lookup(catalog.lines, group?['line_id'] ?? group?['id']) ?? group;
  late final region = lookup(catalog.regions, group?['region_id']);
  late final system = lookup(catalog.systemImages, item['system_id']);
  late final cycle = lookup(catalog.billingCycles, spec['billing_cycle_id']);
  int get months => number(
    spec['duration_months'],
    number(cycle?['months'], 1) * number(spec['cycle_qty'], 1),
  );
  String get name => package?['name'] ?? '套餐 #${item['package_id']}';
  String get location => "${region?['name'] ?? '—'} / ${group?['name'] ?? '—'}";
  String get os => system?['name'] ?? '系统 #${item['system_id']}';
  String get description =>
      {
            'cores': ('add_cores', '核'),
            'memory_gb': ('add_mem_gb', 'GB 内存'),
            'disk_gb': ('add_disk_gb', 'GB 磁盘'),
            'bandwidth_mbps': ('add_bw_mbps', 'Mbps'),
          }.entries
          .map(
            (e) =>
                '${number(package?[e.key]) + number(spec[e.value.$1])}\u00a0${e.value.$2}',
          )
          .join(' ');
}

class Addon {
  Addon(
    this.key,
    this.field,
    this.title,
    this.unit,
    int fallback,
    CartLine row,
  ) {
    final line = row.line;
    final min = number(line?['add_${key}_min']);
    final max = number(line?['add_${key}_max']);
    final step = number(line?['add_${key}_step']);
    increment = step > 0 ? step : 1;
    start = min > 0 ? (min / increment).ceil() : 1;
    final end = (max > 0 ? max : fallback) ~/ increment;
    steps = min < 0 || max < 0 || end < start ? 0 : end - start + 1;
    price = decimal(line?['unit_$key']);
    initial = number(row.spec[field]);
    final index = initial ~/ increment - start + 1;
    incompatible =
        initial != 0 &&
        (index < 1 || index > steps || initial % increment != 0);
    position = incompatible || initial == 0 ? 0 : index;
  }
  final String key, field, title, unit;
  late final int start, increment, steps, initial;
  late final double price;
  late int position;
  late bool incompatible;
  int get amount => position == 0 ? 0 : (start + position - 1) * increment;
}

List<Addon> cartAddons(CartLine row) => [
  Addon('core', 'add_cores', 'CPU 核心', '核', 64, row),
  Addon('mem', 'add_mem_gb', '内存', 'GB', 256, row),
  Addon('disk', 'add_disk_gb', '磁盘空间', 'GB', 2000, row),
  Addon('bw', 'add_bw_mbps', '带宽', 'Mbps', 1000, row),
];
