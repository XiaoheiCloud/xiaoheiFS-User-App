import 'dart:async';
import 'renew_dialog.dart';
import '../../providers/catalog_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_colors.dart';
import '../../widgets/common/desk.dart';
import '../../../core/utils/console_filters.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../core/utils/instance_display.dart';
import '../../providers/refresh_provider.dart';
import '../../providers/vps_provider.dart';
import '../../widgets/common/console_header.dart';

import '../../widgets/common/pagination_bar.dart';
import '../../widgets/common/status_tag.dart';

/// VPS 列表页面
class VpsListPage extends ConsumerStatefulWidget {
  final String initialStatus;
  const VpsListPage({super.key, this.initialStatus = ''});

  @override
  ConsumerState<VpsListPage> createState() => _VpsListPageState();
}

class _VpsListPageState extends ConsumerState<VpsListPage> {
  Timer? _timer;
  final _checked = <int, DateTime>{};
  final _notices = <int, String>{};
  bool _listing = false, _probing = false;
  bool get _visible =>
      mounted &&
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
      TickerMode.of(context) &&
      ModalRoute.of(context)?.isCurrent != false;

  Future<void> _poll() async {
    if (!_visible || _listing) return;
    final state = ref.read(vpsListProvider);
    if (state.loading) return;
    final pending = state.items
        .where(
          (v) => [
            'pending',
            'provisioning',
            'reinstalling',
          ].contains(instanceStatus(v)),
        )
        .toList();
    final ids = pending
        .map((v) => int.tryParse("${v['id'] ?? v['ID']}"))
        .toSet();
    _checked.removeWhere((id, _) => !ids.contains(id));
    _notices.removeWhere((id, _) => !ids.contains(id));
    if (pending.isEmpty) return;
    final now = DateTime.now();
    if (!_probing) {
      for (final v in pending) {
        final created = DateTime.tryParse(
          "${v['created_at'] ?? v['CreatedAt']}",
        );
        final id = int.tryParse("${v['id'] ?? v['ID']}");
        if (id == null ||
            instanceStatus(v) != 'provisioning' ||
            created == null ||
            now.difference(created).inSeconds < 90)
          continue;
        if (_checked[id] != null &&
            now.difference(_checked[id]!).inSeconds < 60)
          continue;
        _checked[id] = now;
        unawaited(_probe(id));
        break;
      }
    }
    _listing = true;
    try {
      await ref.read(vpsListProvider.notifier).fetch(force: true, silent: true);
    } finally {
      _listing = false;
    }
  }

  Future<void> _probe(int id) async {
    _probing = true;
    try {
      final data = await ref.read(vpsRepositoryProvider).getMonitor(id);
      if (mounted && _checked.containsKey(id))
        setState(
          () => _notices[id] = data['upstream_notice']?.toString() ?? '',
        );
    } catch (_) {
      // Keep the last notice on a transient upstream timeout.
    } finally {
      _probing = false;
    }
  }

  ProviderSubscription<RefreshEvent?>? _refreshSub;
  static const _tabs = {
    '': '全部',
    'running': '运行中',
    'stopped': '已关机',
    'expiring': '即将到期',
    'expired': '已过期',
    'suspended': '已暂停',
    'locked': '已锁定',
    'provisioning': '开通中',
    'pending': '待开通',
    'reinstalling': '重装中',
  };
  late String _status = _tabs.containsKey(widget.initialStatus)
      ? widget.initialStatus
      : '';
  final _search = TextEditingController();
  String _query = '';
  bool compact = false, showNotice = true, grouped = false;
  String? region;
  int _page = 1;
  int _pageSize = 10;
  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _poll());
    Future.microtask(() {
      if (!mounted) return;
      ref.read(vpsListProvider.notifier).fetch();
      ref.read(catalogProvider.notifier).fetchCatalog();
    });
    _refreshSub = ref.listenManual<RefreshEvent?>(pageRefreshProvider, (
      _,
      next,
    ) {
      if (next?.route == '/console/vps') {
        ref.read(vpsListProvider.notifier).refresh();
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _search.dispose();
    _refreshSub?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vpsListState = ref.watch(vpsListProvider);
    final images = ref.watch(catalogProvider.select((s) => s.systemImages));
    final visible = vpsListState.items.where((v) {
      if (region != null && instanceRegion(v) != region) return false;
      if (_query.isNotEmpty &&
          ![
            v['name'],
            v['Name'],
            v['id'],
            v['ID'],
            instanceIp(v),
            instanceSystem(v, images),
            v['os_name'],
            v['system'],
            instanceRegion(v),
          ].whereType<Object>().any(
            (field) => field.toString().toLowerCase().contains(_query),
          )) {
        return false;
      }
      return switch (_status) {
        '' => true,
        'expiring' => expiresSoon(v),
        _ => instanceStatus(v) == _status,
      };
    }).toList();

    final cs = Theme.of(context).colorScheme;
    final count = vpsListState.items.where((v) => expiresSoon(v)).length;
    final regions = vpsListState.items.map(instanceRegion).toSet();
    if (grouped)
      visible.sort((a, b) => instanceRegion(a).compareTo(instanceRegion(b)));
    final page = _page
        .clamp(1, (visible.length / _pageSize).ceil().clamp(1, 99999))
        .toInt();
    final rows = visible.skip((page - 1) * _pageSize).take(_pageSize).toList();
    void filter(String status) => setState(() {
      _status = status;
      _page = 1;
    });
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () => ref.read(vpsListProvider.notifier).refresh(),
        child: DeskList(
          header: const ConsoleHeader('云服务器'),
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            if (count > 0 && showNotice) ...[
              Container(
                color: cs.primary.withValues(alpha: .065),
                padding: const EdgeInsets.fromLTRB(10, 8, 0, 8),
                child: Row(
                  children: [
                    Icon(Icons.info_outline, size: 15, color: cs.primary),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '有 $count 台云服务器将在 7 天内到期，请及时续费。',
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                    TextButton(
                      onPressed: () => filter('expiring'),
                      child: const Text(
                        '查看实例 ›',
                        style: TextStyle(fontSize: 13),
                      ),
                    ),
                    IconButton(
                      tooltip: '关闭提醒',
                      onPressed: () => setState(() => showNotice = false),
                      icon: const Icon(Icons.close, size: 15),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],
            TextField(
              controller: _search,
              onChanged: (v) => setState(() {
                _query = v.trim().toLowerCase();
                _page = 1;
              }),
              decoration: InputDecoration(
                hintText: '搜索实例名、IP、编号或系统',
                hintStyle: const TextStyle(fontSize: 14),
                prefixIcon: const Icon(Icons.search, size: 20),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        tooltip: '清空搜索',
                        onPressed: () => setState(() {
                          _search.clear();
                          _query = '';
                          _page = 1;
                        }),
                        icon: const Icon(Icons.close),
                      ),
              ),
            ),
            const SizedBox(height: 9),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => context.go('/console/buy'),
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('新建'),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(backgroundColor: cs.surface),
                  onPressed: () => _filters(regions),
                  icon: const DeskIcon('Filter', size: 16),
                  label: Text(
                    region != null || _status.isNotEmpty ? '已筛选' : '筛选',
                  ),
                ),
                const SizedBox(width: 8),
                for (final icon in ['ViewModule', 'ViewList'])
                  SizedBox(
                    width: 41,
                    child: DeskChoice(
                      padding: EdgeInsets.zero,
                      selected: compact == (icon == 'ViewList'),
                      onTap: () => setState(() => compact = icon == 'ViewList'),
                      child: Center(
                        child: DeskIcon(
                          icon,
                          color: compact == (icon == 'ViewList')
                              ? cs.primary
                              : cs.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 11),
            Row(
              children: [
                Text(
                  _status.isEmpty ? '全部实例' : _tabs[_status] ?? '全部实例',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  '　${visible.length} 台',
                  style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () => setState(() => grouped = !grouped),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(grouped ? '取消分组' : '按地域分组'),
                      Icon(
                        grouped
                            ? Icons.keyboard_arrow_up
                            : Icons.keyboard_arrow_down,
                        size: 16,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 7),
            if (vpsListState.loading)
              const LinearProgressIndicator()
            else if (vpsListState.error != null)
              TextButton(
                onPressed: () => ref.read(vpsListProvider.notifier).refresh(),
                child: const Text('实例加载失败，重试'),
              )
            else if (rows.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 48),
                child: Center(
                  child: Text(
                    _query.isEmpty && _status.isEmpty && region == null
                        ? '暂无云服务器'
                        : '没有匹配的实例',
                  ),
                ),
              )
            else
              for (final (index, v) in rows.indexed) ...[
                if (grouped &&
                    (index == 0 ||
                        instanceRegion(rows[index - 1]) != instanceRegion(v)))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(instanceRegion(v)),
                  ),
                _instance(v),
                const SizedBox(height: 12),
              ],
            PaginationBar(
              currentPage: page,
              pageSize: _pageSize,
              totalItems: visible.length,
              onPageChanged: (v) => setState(() => _page = v),
              onPageSizeChanged: (v) => setState(() {
                _page = 1;
                _pageSize = v;
              }),
            ),
          ],
        ),
      ),
    );
  }

  void _filters(Set<String> regions) {
    var selected = _status;
    var zone = region;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: StatefulBuilder(
          builder: (ctx, update) => SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('实例状态'),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final entry in _tabs.entries)
                      DeskChoice(
                        selected: selected == entry.key,
                        onTap: () => update(() => selected = entry.key),
                        child: Text(entry.value),
                      ),
                  ],
                ),
                const SizedBox(height: 20),
                const Text('地域'),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final item in <String?>[null, ...regions])
                      DeskChoice(
                        selected: zone == item,
                        onTap: () => update(() => zone = item),
                        child: Text(item ?? '全部'),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => update(() {
                        selected = '';
                        zone = null;
                      }),
                      child: const Text('重置'),
                    ),
                    FilledButton(
                      onPressed: () {
                        setState(() {
                          _status = selected;
                          region = zone;
                          _page = 1;
                        });
                        Navigator.pop(ctx);
                      },
                      child: const Text('确定'),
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

  Widget _instance(Map<String, dynamic> v) {
    final id = v['id'] ?? v['ID'];
    final cs = Theme.of(context).colorScheme;
    final due = DateFormatter.parse(v['expire_at'] ?? v['ExpireAt']);
    final days = due == null
        ? null
        : (due.difference(DateTime.now()).inSeconds / Duration.secondsPerDay)
              .ceil();
    final soon = expiresSoon(v);
    final locked = instanceStatus(v) == 'locked' || v['locked'] == true;
    final panel = !locked && instanceSupports(v, 'panel_login');
    final vnc = !locked && instanceSupports(v, 'vnc');
    final system = instanceSystem(v, ref.read(catalogProvider).systemImages);
    final muted = TextStyle(fontSize: 13, color: cs.onSurfaceVariant);
    void open([String action = '']) {
      if (action == 'renew') {
        showRenewDialog(context, v, monthly: true);
        return;
      }
      context.go('/console/vps/$id${action.isEmpty ? '' : '?action=$action'}');
    }

    return Card(
      child: InkWell(
        onTap: () => open(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 12, 8),
              child: Row(
                children: [
                  if (!compact) ...[
                    SystemIcon(system, size: 34),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${v['name'] ?? v['Name'] ?? '#$id'}',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 3),
                        StatusTag.vps(instanceStatus(v)),
                        if (instanceStatus(v) == 'provisioning' &&
                            (_notices[int.tryParse('$id')] ?? '').isNotEmpty)
                          Text(
                            _notices[int.tryParse('$id')]!,
                            style: const TextStyle(
                              color: Colors.deepOrange,
                              fontSize: 12,
                            ),
                          ),
                      ],
                    ),
                  ),
                  OutlinedButton(
                    onPressed: locked ? null : () => open('connect'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(48, 34),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    child: const Text('连接'),
                  ),
                  const SizedBox(width: 7),
                  PopupMenuButton<String>(
                    tooltip: '更多操作',
                    onSelected: open,
                    itemBuilder: (_) => [
                      for (final e in {
                        '': '管理',
                        if (panel) 'panel': '管理面板',
                        if (vnc) 'vnc': 'VNC',
                        'renew': '续费',
                        if (!locked && instanceSupports(v, 'resize'))
                          'resize': '变更配置',
                        if (!locked && instanceSupports(v, 'reinstall'))
                          'reinstall': '重装系统',
                      }.entries)
                        PopupMenuItem(value: e.key, child: Text(e.value)),
                    ],
                    child: Container(
                      width: 36,
                      height: 34,
                      decoration: BoxDecoration(
                        border: Border.all(color: cs.outlineVariant),
                      ),
                      child: const Icon(Icons.more_horiz, size: 18),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!compact) ...[
                    const SizedBox(height: 8),
                    Text("${instanceRegion(v)}　$system", style: muted),
                    const SizedBox(height: 9),
                    Text(
                      instanceSpec(v, compact: true),
                      style: const TextStyle(fontSize: 13),
                    ),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: Text('IP　${instanceIp(v)}', style: muted),
                      ),
                      TextButton(
                        onPressed: () => open(),
                        child: const Text('管理 ›'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Container(
              color: soon
                  ? AppColors.warning.withValues(alpha: .065)
                  : cs.surfaceContainerLow,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Row(
                children: [
                  if (days != null && days >= 0)
                    Icon(
                      Icons.schedule,
                      size: 16,
                      color: soon ? AppColors.warning : cs.onSurfaceVariant,
                    ),
                  Expanded(
                    child: Text(
                      "${days != null && days >= 0 ? ' $days 天后到期　' : ''}${DateFormatter.format(due, DateFormatter.formatDate)}",
                      style: muted.copyWith(
                        color: soon ? AppColors.warning : null,
                      ),
                    ),
                  ),
                  if (panel || vnc)
                    TextButton(
                      onPressed: () => open(panel ? 'panel' : 'vnc'),
                      child: Text(
                        panel ? '管理面板' : 'VNC',
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 36),
                      padding: EdgeInsets.zero,
                    ),
                    onPressed: () => open('renew'),
                    child: const Text('续费 ›', style: TextStyle(fontSize: 13)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
