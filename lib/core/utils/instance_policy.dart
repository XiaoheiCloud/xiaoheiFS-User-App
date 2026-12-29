import 'dart:math' as math;

List<String> _declared(Map row, String key) {
  final caps = row['capabilities'];
  final automation = caps is Map ? caps['automation'] : null;
  final values = automation is Map ? automation[key] : null;
  return values is List ? values.whereType<String>().toList() : [];
}

List<String> mappingProtocols(Map row) {
  final allowed = _declared(row, 'port_mapping_protocols');
  return ['tcp', 'udp', 'tcp+udp'].where(allowed.contains).toList();
}

bool validPort(String text) {
  final n = int.tryParse(text);
  return RegExp(r'^\d+$').hasMatch(text) && n != null && n >= 1 && n <= 65535;
}

String mappedAddress(String address, String login, String port) {
  final source = address.trim().isEmpty || address == '-'
      ? login.trim()
      : address.trim();
  if (source.isEmpty || source == '-') return '-';
  if (source.contains('://')) return address.isEmpty ? '-' : address;
  final host = source.replaceFirstMapped(
    RegExp(r'^(\[[^\]]+\]|[^:]+):\d+(?:-\d+)?$'),
    (m) => m[1]!,
  );
  if (!RegExp(r'^\d+(?:-\d+)?$').hasMatch(port))
    return address.isEmpty ? host : address;
  return (host.contains(':') && !host.startsWith('[') ? '[$host]' : host) +
      ':' +
      port;
}

double? sample(dynamic raw, {bool traffic = false}) {
  final n = double.tryParse('$raw');
  if (n == null || !n.isFinite || n < 0) return null;
  return traffic ? n / 125000 : n;
}

Map<String, dynamic> diskPolicy(
  Map detail,
  Map<String, dynamic> base,
  int current,
  int target,
) {
  final flags = _declared(detail, 'features');
  final fixed = flags.contains('disk_fixed');
  final required = flags.contains('disk_shrink') && !fixed
      ? 0
      : current - target;
  final min = base['min'] as int,
      max = base['max'] as int,
      step = base['step'] as int;
  final first = min + math.max(0, ((required - min) / step).ceil()) * step;
  return {
    ...base,
    'min': first,
    'max': fixed ? first : max,
    'fixed': fixed,
    'impossible': first > max || fixed && first != required,
  };
}
