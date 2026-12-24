import 'dart:convert';

Map<String, dynamic> _parseJson(dynamic input) {
  if (input == null) return {};
  if (input is Map<String, dynamic>) return input;
  if (input is String) {
    try {
      return Map<String, dynamic>.from(jsonDecode(input));
    } catch (_) {
      return {};
    }
  }
  return {};
}

String instanceIp(Map<String, dynamic> vps) {
  final access = _parseJson(
    vps['access_info'] ??
        vps['AccessInfo'] ??
        vps['access_info_json'] ??
        vps['AccessInfoJSON'],
  );
  final ip =
      access['remote_ip'] ??
      access['ip'] ??
      access['public_ip'] ??
      access['ipv4'] ??
      access['Ip'] ??
      vps['ip'] ??
      vps['Ip'];
  return ip == null || ip.toString().isEmpty ? '-' : ip.toString();
}

String instanceRegion(Map<String, dynamic> vps) {
  final access = _parseJson(
    vps['access_info'] ??
        vps['AccessInfo'] ??
        vps['access_info_json'] ??
        vps['AccessInfoJSON'],
  );
  final region = vps['region'] ?? vps['Region'] ?? '-';
  final line =
      vps['line'] ??
      vps['Line'] ??
      vps['line_name'] ??
      vps['LineName'] ??
      access['line'] ??
      '';
  return line.toString().isEmpty ? '$region' : '$region/$line';
}

String instanceSpec(Map<String, dynamic> vps, {bool compact = false}) {
  dynamic spec =
      vps['spec'] ?? vps['Spec'] ?? vps['spec_json'] ?? vps['SpecJSON'];
  spec ??= vps;
  if (spec is String) {
    try {
      spec = jsonDecode(spec);
    } catch (_) {
      return spec;
    }
  }
  if (spec is! Map) return '';
  final cpu =
      spec['cpu'] ??
      spec['cores'] ??
      spec['CPU'] ??
      spec['Cores'] ??
      vps['cpu'] ??
      0;
  final mem =
      spec['memory_gb'] ??
      spec['mem_gb'] ??
      spec['MemoryGB'] ??
      vps['memory_gb'] ??
      vps['MemoryGB'] ??
      0;
  final disk =
      spec['disk_gb'] ?? spec['DiskGB'] ?? vps['disk_gb'] ?? vps['DiskGB'] ?? 0;
  final bw =
      spec['bandwidth_mbps'] ??
      spec['BandwidthMB'] ??
      spec['bandwidth'] ??
      vps['bandwidth_mbps'];
  if (compact) return '$cpu 核　$mem GB 内存　$disk GB 磁盘　${bw ?? "-"} Mbps';
  final parts = [
    'CPU ${cpu}核',
    '内存 ${mem}G',
    '磁盘 ${disk}G',
    if (bw != null) '带宽 ${bw}M',
  ];
  return parts.join(' / ');
}

String instanceStatus(Map<String, dynamic> vps) {
  final rawStatus = vps['status'] ?? vps['Status'];
  final automationState = vps['automation_state'] ?? vps['AutomationState'];
  if (automationState == null) return rawStatus?.toString() ?? '';
  switch (int.tryParse(automationState.toString()) ?? -1) {
    case 1:
    case 13:
      return 'provisioning';
    case 2:
      return 'running';
    case 3:
      return 'stopped';
    case 4:
      return 'reinstalling';
    case 5:
      return 'reinstall_failed';
    case 10:
      return 'locked';
    case 11:
      return 'failed';
    case 12:
      return 'deleting';
    default:
      return rawStatus?.toString() ?? '';
  }
}

String instanceSystem(
  Map<String, dynamic> row,
  List<Map<String, dynamic>> images,
) {
  final spec = _parseJson(
    row['spec'] ?? row['Spec'] ?? row['spec_json'] ?? row['SpecJSON'],
  );
  final id =
      row['system_id'] ??
      row['SystemID'] ??
      row['systemId'] ??
      spec['system_id'];
  final image = id == null
      ? null
      : images.where((x) => '${x['id']}' == '$id').firstOrNull ??
            images.where((x) => '${x['image_id']}' == '$id').firstOrNull;
  for (final value in [
    spec['system_name'],
    spec['os_name'],
    spec['os'],
    spec['image_name'],
    image?['name'],
    row['system_name'],
    row['os_name'],
    row['system'],
    row['os'],
  ]) {
    if (value is String && value.trim().isNotEmpty) return value;
  }
  return id == null ? '-' : '系统 ID $id';
}

bool instanceSupports(Map<String, dynamic> row, String feature) {
  final automation = row['capabilities']?['automation'];
  final features = automation is Map ? automation['features'] : null;
  if (features is! List) return true;
  return features.any(
    (value) => switch (value.toString().toLowerCase().trim()) {
      'upgrade' || 'downgrade' => feature == 'resize',
      'refund_request' => feature == 'refund',
      final other => other == feature,
    },
  );
}
