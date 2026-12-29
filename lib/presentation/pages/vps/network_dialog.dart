import '../../../core/utils/instance_policy.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/vps_provider.dart';
import '../../widgets/common/console_dialog.dart';

class NetworkDialog extends ConsumerStatefulWidget {
  const NetworkDialog(this.id, {super.key, required this.firewall});
  final int id;
  final bool firewall;
  @override
  ConsumerState<NetworkDialog> createState() => _NetworkDialogState();
}

class _NetworkDialogState extends ConsumerState<NetworkDialog> {
  final external = TextEditingController();
  String direction = 'In',
      protocol = 'tcp',
      method = 'allowed',
      ip = '0.0.0.0',
      priority = '100',
      port = '',
      name = '',
      internal = '';
  bool busy = false;
  String? error;
  Timer? timer;
  int version = 0;
  List<int> candidates = [];
  @override
  void initState() {
    super.initState();
    if (!widget.firewall) {
      protocol =
          mappingProtocols(
            ref.read(vpsDetailProvider).detail ?? {},
          ).firstOrNull ??
          '';
      search('');
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    external.dispose();
    super.dispose();
  }

  void search(String value) {
    final current = ++version;
    timer?.cancel();
    timer = Timer(const Duration(milliseconds: 300), () async {
      try {
        final result = await ref
            .read(vpsRepositoryProvider)
            .listPortCandidates(widget.id, keywords: value.trim());
        if (!mounted || version != current) return;
        final ports = result
            .map(
              (x) => x is Map
                  ? x['port'] ?? x['value'] ?? x['Port'] ?? x['Value']
                  : x,
            )
            .map((p) => int.tryParse('$p'))
            .whereType<int>()
            .where((p) => p > 0 && p <= 65535)
            .toSet();
        setState(() => candidates = ports.take(8).toList());
      } catch (_) {
        if (mounted && version == current) setState(() => candidates = []);
      }
    });
  }

  bool valid(String s) =>
      int.tryParse(s) != null && int.parse(s) >= 1 && int.parse(s) <= 65535;
  Future<void> save() async {
    if (busy) return;
    String? problem;
    if (widget.firewall) {
      if (port.trim().isEmpty || ip.trim().isEmpty) problem = '请输入端口和 IP 地址';
      if (!valid(priority)) problem = '优先级应在 1–65535 之间';
    } else {
      final row = ref.read(vpsDetailProvider).detail ?? {};
      final allowed = mappingProtocols(row);
      if (protocol.isEmpty ? allowed.isNotEmpty : !allowed.contains(protocol))
        problem = '可用协议已变化，请重新打开添加窗口';
      if (!validPort(internal.trim())) problem = '请输入 1–65535 之间的内网端口';
      if (external.text.trim().isNotEmpty && !validPort(external.text.trim()))
        problem = '外网端口应在 1–65535 之间，或留空';
    }
    setState(() {
      error = problem;
      busy = problem == null;
    });
    if (!busy) return;
    try {
      final repo = ref.read(vpsRepositoryProvider);
      if (widget.firewall) {
        await repo.addFirewallRule(widget.id, {
          'direction': direction,
          'protocol': protocol,
          'method': method,
          'port': port.trim(),
          'ip': ip.trim(),
          'priority': int.parse(priority),
        });
      } else {
        await repo.addPortMapping(widget.id, {
          'name': name.trim(),
          'sport': external.text.trim(),
          'dport': int.parse(internal.trim()),
          if (protocol.isNotEmpty) 'protocol': protocol,
        });
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted)
        setState(() {
          busy = false;
          error = '添加失败，$e';
        });
    }
  }

  Widget select(
    String value,
    Map<String, String> items,
    ValueChanged<String> change,
  ) => DropdownButtonFormField<String>(
    initialValue: value,
    isExpanded: true,
    items: [
      for (final entry in items.entries)
        DropdownMenuItem(value: entry.key, child: Text(entry.value)),
    ],
    onChanged: (v) {
      if (v != null) change(v);
    },
  );
  @override
  Widget build(BuildContext context) {
    final protocols = mappingProtocols(
      ref.watch(vpsDetailProvider).detail ?? {},
    );
    final digits = [
      TextInputFormatter.withFunction(
        (old, next) => RegExp(r'^\d{0,5}$').hasMatch(next.text) ? next : old,
      ),
    ];
    const gap = SizedBox(height: 14);
    return ConsoleDialog(
      title: widget.firewall ? '添加防火墙规则' : '添加端口映射',
      confirm: '确认添加',
      busy: busy,
      error: error,
      onSubmit: save,
      children: widget.firewall
          ? [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const FieldTitle('方向'),
                        select(direction, {
                          'In': '入站',
                          'Out': '出站',
                        }, (v) => direction = v),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const FieldTitle('协议'),
                        select(protocol, {
                          'tcp': 'TCP',
                          'udp': 'UDP',
                          'all': '全部',
                        }, (v) => protocol = v),
                      ],
                    ),
                  ),
                ],
              ),
              gap,
              const FieldTitle('策略'),
              select(method, {
                'allowed': '允许',
                'denied': '拒绝',
              }, (v) => method = v),
              gap,
              const FieldTitle('端口'),
              TextField(
                onChanged: (v) => port = v,
                decoration: const InputDecoration(hintText: '22 或 8000-8080'),
              ),
              gap,
              const FieldTitle('IPv4 地址或网段'),
              TextFormField(initialValue: ip, onChanged: (v) => ip = v),
              gap,
              const FieldTitle('优先级'),
              TextFormField(
                initialValue: priority,
                keyboardType: TextInputType.number,
                inputFormatters: digits,
                onChanged: (v) => priority = v,
              ),
            ]
          : [
              if (protocols.isNotEmpty) ...[
                const FieldTitle('协议'),
                DropdownButtonFormField<String>(
                  key: ValueKey(protocols.join(',')),
                  initialValue: protocols.contains(protocol) ? protocol : null,
                  isExpanded: true,
                  items: [
                    for (final v in protocols)
                      DropdownMenuItem(
                        value: v,
                        child: Text(v.toUpperCase().replaceAll('+', ' + ')),
                      ),
                  ],
                  onChanged: busy ? null : (v) => protocol = v ?? '',
                ),
                gap,
              ],
              const FieldTitle('服务名称'),
              TextField(
                maxLength: 100,
                onChanged: (v) => name = v,
                decoration: const InputDecoration(hintText: '选填'),
              ),
              const FieldTitle('外网端口'),
              TextField(
                controller: external,
                onChanged: search,
                inputFormatters: digits,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(hintText: '留空自动分配'),
              ),
              if (candidates.isNotEmpty) ...[
                const SizedBox(height: 8),
                const FieldTitle('可用端口'),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final p in candidates)
                      OutlinedButton(
                        onPressed: () {
                          external.text = '$p';
                          setState(() => candidates = []);
                        },
                        child: Text('$p'),
                      ),
                  ],
                ),
              ],
              gap,
              const FieldTitle('内网端口'),
              TextField(
                inputFormatters: digits,
                keyboardType: TextInputType.number,
                onChanged: (v) => internal = v,
                decoration: const InputDecoration(hintText: '实例内部服务端口'),
              ),
            ],
    );
  }
}
