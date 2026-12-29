import '../../../core/utils/instance_policy.dart';
import 'renew_dialog.dart';
import '../../widgets/common/console_dialog.dart';
import '../../widgets/common/desk.dart';
import '../../widgets/common/console_panel.dart';
import '../../../core/utils/instance_display.dart';
import 'network_dialog.dart';
import 'dart:convert';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../core/utils/desktop_launcher.dart';
import '../../../core/utils/money_formatter.dart';
import '../../../core/utils/platform_utils.dart';
import '../../providers/catalog_provider.dart';
import '../../providers/refresh_provider.dart';
import '../../providers/site_provider.dart';
import '../../providers/vps_provider.dart';
import '../../widgets/common/console_header.dart';
import '../../widgets/charts/line_chart.dart';
import '../../widgets/common/empty_state.dart';
import '../../widgets/common/status_tag.dart';

enum _ResourceChange { delete, restore }

class VpsDetailPage extends ConsumerStatefulWidget {
  final int id;
  const VpsDetailPage({super.key, required this.id});

  @override
  ConsumerState<VpsDetailPage> createState() => _VpsDetailPageState();
}

class _VpsDetailPageState extends ConsumerState<VpsDetailPage>
    with TickerProviderStateMixin {
  static const int _maxPasswordLength = 128;
  static const int _maxRefundReasonLength = 500;

  late TabController _tabController;
  List<int> _sections = [0, 1, 2, 3, 4, 5, 6];
  int get _section => _sections[_tabController.index];
  void _configureTabs(Map<String, dynamic> row) {
    const features = {
      2: 'firewall',
      3: 'port_mapping',
      4: 'snapshot',
      5: 'backup',
    };
    final available = [
      for (int i = 0; i < 7; i++)
        if (!features.containsKey(i) || instanceSupports(row, features[i]!)) i,
    ];
    if (available.join() == _sections.join()) return;
    final index = available.indexOf(_section);
    _tabController.removeListener(_handleTabChanged);
    _tabController.dispose();
    _sections = available;
    _tabController = TabController(
      length: available.length,
      initialIndex: index < 0 ? 0 : index,
      vsync: this,
    )..addListener(_handleTabChanged);
  }

  ProviderSubscription<RefreshEvent?>? _refreshSub;
  bool _handledAction = false;
  bool _showOsPassword = false;
  bool _showPanelPassword = false;
  String _currentRoute = '';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 7, vsync: this);
    _tabController.addListener(_handleTabChanged);

    Future.microtask(() {
      ref.read(vpsDetailProvider.notifier).fetch(widget.id);
      ref.read(catalogProvider.notifier).fetchCatalog();
      ref.read(siteProvider.notifier).fetchSettings();
    });

    _refreshSub = ref.listenManual<RefreshEvent?>(pageRefreshProvider, (
      _,
      next,
    ) {
      if (next == null) return;
      if (next.route == _currentRoute) {
        _refreshCurrentPage();
      }
    });
  }

  @override
  void dispose() {
    _refreshSub?.close();
    _tabController.removeListener(_handleTabChanged);
    _tabController.dispose();
    super.dispose();
  }

  void _handleTabChanged() {
    if (!mounted) return;
    setState(() {
      if (_section != 0) {
        _showPanelPassword = false;
        _showOsPassword = false;
      }
    });
    if (_tabController.indexIsChanging) return;
    _refreshSecurityTabIfNeeded(_section);
  }

  void _refreshSecurityTabIfNeeded(int index) {
    if (index == 2) {
      ref.invalidate(vpsFirewallProvider(widget.id));
    } else if (index == 3) {
      ref.invalidate(vpsPortsProvider(widget.id));
    } else if (index == 4) {
      ref.invalidate(vpsSnapshotsProvider(widget.id));
    } else if (index == 5) {
      ref.invalidate(vpsBackupsProvider(widget.id));
    } else if (index == 6) {
      ref.invalidate(vpsTasksProvider(widget.id));
    }
  }

  Future<void> _refreshCurrentPage() async {
    await ref.read(vpsDetailProvider.notifier).fetch(widget.id);
    await ref.read(vpsMonitorStateProvider(widget.id).notifier).fetchOnce();
    _refreshSecurityTabIfNeeded(_section);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(vpsMonitorStateProvider(widget.id).notifier);
    _currentRoute = GoRouterState.of(context).matchedLocation;
    final raw = ref.watch(vpsDetailProvider.select((s) => s.detail));
    final detail = '${raw?['id'] ?? raw?['ID']}' == '${widget.id}' ? raw : null;
    ref.watch(catalogProvider.select((s) => s.systemImages));
    if (detail != null && !_handledAction) {
      _handledAction = true;
      final action = GoRouterState.of(context).uri.queryParameters['action'];
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && action != null) _choose(action);
      });
    }
    final loading = ref.watch(vpsDetailProvider.select((s) => s.loading));
    final error = ref.watch(vpsDetailProvider.select((s) => s.error));

    return Scaffold(
      body: detail == null && error == null
          ? const Center(child: CircularProgressIndicator())
          : detail == null && error != null
          ? Center(
              child: TextButton(
                onPressed: () =>
                    ref.read(vpsDetailProvider.notifier).fetch(widget.id),
                child: const Text('加载实例失败，点击重试'),
              ),
            )
          : _buildContent(context, detail ?? {}, loading),
    );
  }

  Widget _buildContent(
    BuildContext context,
    Map<String, dynamic> detail,
    bool loading,
  ) {
    _configureTabs(detail);
    final spec = _resolveSpec(detail);
    final access = _parseAccessInfo(detail);
    final resolvedStatus = _resolveStatus(detail);
    final siteSettings = ref.watch(siteProvider.select((s) => s.settings));
    final emergencyEligible = _isEmergencyRenewEligible(detail, siteSettings);
    final isExpiringSoon = _isExpiringSoon(detail['expire_at']?.toString());

    return LayoutBuilder(
      builder: (context, box) {
        final short = box.maxHeight < 425;
        return NestedScrollView(
          headerSliverBuilder: (_, _) => [
            SliverToBoxAdapter(
              child: Column(
                children: [
                  const ConsoleHeader('实例详情'),
                  if (!short)
                    _buildHeader(
                      context,
                      detail,
                      spec,
                      resolvedStatus,
                      emergencyEligible,
                      loading,
                    ),
                  Material(
                    color: Theme.of(context).colorScheme.surface,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      child: LayoutBuilder(
                        builder: (ctx, c) {
                          const tabs = [
                            '概览',
                            '实时监控',
                            '防火墙',
                            '端口映射',
                            '快照',
                            '备份',
                            '操作记录',
                          ];
                          final columns = c.maxWidth < 320
                              ? 3
                              : c.maxWidth >= 650
                              ? 7
                              : 4;
                          final items = [
                            for (final (i, title)
                                in _sections
                                    .map((index) => tabs[index])
                                    .indexed)
                              InkWell(
                                onTap: () => _tabController.animateTo(i),
                                child: Container(
                                  width: short ? 88 : c.maxWidth / columns,
                                  height: 36,
                                  alignment: Alignment.center,
                                  decoration: _tabController.index == i
                                      ? BoxDecoration(
                                          color: AppColors.primary.withValues(
                                            alpha: .06,
                                          ),
                                          border: const Border(
                                            bottom: BorderSide(
                                              color: AppColors.primary,
                                              width: 2,
                                            ),
                                          ),
                                        )
                                      : null,
                                  child: Text(
                                    title,
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: _tabController.index == i
                                          ? Theme.of(ctx).colorScheme.primary
                                          : null,
                                    ),
                                  ),
                                ),
                              ),
                          ];
                          return short
                              ? SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  child: Row(children: items),
                                )
                              : Wrap(children: items);
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          body: TabBarView(
            controller: _tabController,
            children: [
              for (final section in _sections)
                KeyedSubtree(
                  key: ValueKey(section),
                  child: switch (section) {
                    0 => _buildOverviewTab(
                      context,
                      detail,
                      spec,
                      access,
                      resolvedStatus,
                      isExpiringSoon,
                    ),
                    1 => _buildMonitorTab(),
                    2 => _buildFirewall(context),
                    3 => _buildPorts(context),
                    4 => _buildSnapshots(context),
                    5 => _buildBackups(context),
                    _ => _history(),
                  },
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _history() {
    if (_section != 6) return const SizedBox.shrink();
    final tasks = ref.watch(vpsTasksProvider(widget.id));
    return DeskList(
      children: [
        ConsolePanel(
          title: '操作记录',
          action: IconButton(
            onPressed: () => ref.invalidate(vpsTasksProvider(widget.id)),
            icon: const Icon(Icons.refresh),
          ),
          child: tasks.when(
            data: (items) => items.isEmpty
                ? const Text('暂无操作记录')
                : Column(
                    children: [
                      for (final item in items)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            "${item['action'] ?? '—'} · ${item['status'] ?? '—'}",
                          ),
                          subtitle: Text(
                            DateFormatter.formatIso(
                              item['created_at']?.toString(),
                            ),
                          ),
                        ),
                    ],
                  ),
            loading: () => const LinearProgressIndicator(),
            error: (_, _) => const Text('记录读取失败，请刷新重试'),
          ),
        ),
      ],
    );
  }

  Future<void> _choose(String action) async {
    final row = ref.read(vpsDetailProvider).detail ?? {};
    if ((instanceStatus(row) == 'locked' || row['locked'] == true) &&
        !['refresh', 'ticket', 'renew', 'emergency', 'refund'].contains(action))
      return;
    final feature = const {
      'password': 'reset_password',
      'reinstall': 'reinstall',
      'resize': 'resize',
      'refund': 'refund',
    }[action];
    if (feature != null && !instanceSupports(row, feature)) return;
    switch (action) {
      case 'vnc':
        if (instanceSupports(row, 'vnc'))
          await _openRedirectInBrowser('vnc', actionLabel: 'VNC');
      case 'ticket':
        context.go('/console/tickets?new=1&vps=${widget.id}');
      case 'panel':
        if (instanceSupports(row, 'panel_login')) await _openPanel();
      case 'connect':
        await _openRemote();
      case 'renew':
        await _openRenewDialog(context);
      case 'resize':
        await _openResizeDialog(context);
      case 'reinstall':
        await _openReinstallDialog(context);
      case 'refund':
        await _openRefundDialog(context);
      case 'password':
        await _openResetPasswordDialog(context);
      case 'emergency':
        await _submitEmergencyRenew();
      case 'refresh':
        await _refreshCurrentPage();
      case 'start':
      case 'shutdown':
      case 'reboot':
        final name = const {
          'start': '开机',
          'shutdown': '关机',
          'reboot': '重启',
        }[action]!;
        final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => ConsoleDialog(
            title: '确认$name',
            confirm: '确认$name',
            onSubmit: () => Navigator.pop(ctx, true),
            children: [
              Text(action == 'start' ? '确认启动当前实例？' : '${name}会暂时中断当前实例的服务。'),
            ],
          ),
        );
        if (ok != true || !mounted) return;
        final repo = ref.read(vpsRepositoryProvider);
        await _operate(
          context,
          () => switch (action) {
            'start' => repo.start(widget.id),
            'shutdown' => repo.shutdown(widget.id),
            _ => repo.reboot(widget.id),
          },
          '已提交${name}请求',
        );
    }
  }

  Widget _buildHeader(
    BuildContext context,
    Map<String, dynamic> detail,
    _SpecInfo spec,
    String resolvedStatus,
    bool emergencyRenewEligible,
    bool loading,
  ) {
    final cs = Theme.of(context).colorScheme;
    final running = resolvedStatus == 'running';
    final canStart = ['stopped', 'error'].contains(resolvedStatus);
    final locked =
        resolvedStatus == 'locked' || detail['locked'] == true || loading;
    final style = OutlinedButton.styleFrom(
      minimumSize: const Size(0, 34),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      visualDensity: VisualDensity.standard,
      textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(fontSize: 13),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  ColoredBox(
                    color: cs.primary.withValues(alpha: .07),
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: DeskIcon('Server', size: 28, color: cs.primary),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                '${detail['name'] ?? detail['Name'] ?? '—'}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            StatusTag.vps(resolvedStatus),
                          ],
                        ),
                        if ((detail['upstream_notice'] ?? '')
                            .toString()
                            .isNotEmpty)
                          Text(
                            detail['upstream_notice'].toString(),
                            style: const TextStyle(
                              color: Colors.deepOrange,
                              fontSize: 12,
                            ),
                          ),
                        const SizedBox(height: 4),
                        InkWell(
                          onTap: () => _copyText('${widget.id}', '实例 ID'),
                          child: Row(
                            children: [
                              Text(
                                '实例 ID　${widget.id} ',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                              const Icon(Icons.copy, size: 14),
                              Expanded(
                                child: Text(
                                  '　${instanceRegion(detail)}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    flex: 5,
                    child: FilledButton(
                      style: style.copyWith(
                        backgroundColor: WidgetStatePropertyAll(
                          locked || (!running && !canStart)
                              ? cs.outlineVariant
                              : cs.primary,
                        ),
                        foregroundColor: const WidgetStatePropertyAll(
                          Colors.white,
                        ),
                      ),
                      onPressed: locked || (!running && !canStart)
                          ? null
                          : running
                          ? _openRemote
                          : () => _choose('start'),
                      child: Text(canStart ? '开机' : '远程登录'),
                    ),
                  ),
                  if (running) ...[
                    const SizedBox(width: 5),
                    Expanded(
                      flex: 4,
                      child: OutlinedButton(
                        style: style,
                        onPressed: locked ? null : () => _choose('reboot'),
                        child: const Text('重启'),
                      ),
                    ),
                  ],
                  const SizedBox(width: 5),
                  Expanded(
                    flex: 4,
                    child: OutlinedButton(
                      style: style,
                      onPressed: loading ? null : () => _choose('renew'),
                      child: const Text('续费'),
                    ),
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    flex: 6,
                    child: PopupMenuButton<String>(
                      onSelected: _choose,
                      itemBuilder: (_) => [
                        for (final e in {
                          if (!locked &&
                              instanceSupports(detail, 'panel_login'))
                            'panel': '管理面板',
                          if (!locked && instanceSupports(detail, 'vnc'))
                            'vnc': 'VNC',
                          'refresh': '刷新状态',
                          'ticket': '提交工单',
                          if (!locked) ...{
                            if (resolvedStatus == 'running') 'shutdown': '关机',
                            if (instanceSupports(detail, 'reinstall'))
                              'reinstall': '重装系统',
                            if (instanceSupports(detail, 'reset_password'))
                              'password': '重置密码',
                            if (_resizeEnabled()) 'resize': '变更配置',
                          },
                          if (instanceSupports(detail, 'refund'))
                            'refund': '申请退款',
                          if (emergencyRenewEligible) 'emergency': '紧急续费',
                        }.entries)
                          PopupMenuItem(value: e.key, child: Text(e.value)),
                      ],
                      child: Container(
                        alignment: Alignment.center,
                        height: 34,
                        decoration: BoxDecoration(
                          border: Border.all(color: cs.outlineVariant),
                        ),
                        child: const FittedBox(
                          child: Row(
                            children: [
                              Text('更多操作', style: TextStyle(fontSize: 13)),
                              Icon(Icons.keyboard_arrow_down, size: 15),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOverviewTab(
    BuildContext context,
    Map<String, dynamic> detail,
    _SpecInfo spec,
    _AccessInfo access,
    String resolvedStatus,
    bool isExpiringSoon,
  ) {
    final systemLabel = _resolveSystemLabel(detail);
    final remainingText = _formatRemaining(detail['expire_at']?.toString());
    final createdAt = DateFormatter.formatIso(detail['created_at']?.toString());
    final expireAt = DateFormatter.formatIso(detail['expire_at']?.toString());
    final monthlyPrice = detail['monthly_price'] == null
        ? '–'
        : MoneyFormatter.format(_toDouble(detail['monthly_price']));
    final locked = resolvedStatus == 'locked' || detail['locked'] == true;
    final ip = instanceIp(detail);
    final destroy = int.tryParse('${detail['destroy_in_days']}');
    Widget line(
      String title,
      String value, {
      String? action,
      VoidCallback? tap,
    }) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          SizedBox(
            width: 91,
            child: Text(
              title,
              style: TextStyle(
                fontSize: 13,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Flexible(child: Text(value, style: const TextStyle(fontSize: 13))),
          if (action != null)
            InkWell(
              onTap: tap,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 9),
                child: Text(
                  action,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
    return DeskList(
      children: [
        ConsolePanel(
          title: '实例信息',
          action: ConsoleLink(
            '提交工单',
            '/console/tickets?new=1&vps=${widget.id}',
          ),
          child: Column(
            children: [
              line('地域与线路', instanceRegion(detail)),
              line(
                '操作系统',
                systemLabel,
                action: !locked && instanceSupports(detail, 'reinstall')
                    ? '重装'
                    : null,
                tap: () => _choose('reinstall'),
              ),
              line(
                '实例规格',
                '${spec.cpu} 核 ${spec.memoryGb} GB',
                action: !locked && _resizeEnabled() ? '变更配置' : null,
                tap: () => _choose('resize'),
              ),
              line('系统盘', '${spec.diskGb} GB'),
              line(
                '公网带宽',
                spec.bandwidthMbps > 0
                    ? '${spec.bandwidthMbps} Mbps'
                    : '- Mbps',
              ),
              line(
                '公网 IP',
                ip,
                action: ['', '-', '—'].contains(ip) ? null : '复制',
                tap: () => _copyText(ip, '公网 IP'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        ConsolePanel(
          title: '资源监控',
          action: TextButton(
            onPressed: () => _tabController.animateTo(1),
            child: const Text('查看监控 ›'),
          ),
          child: _buildMonitorSummary(spec),
        ),
        const SizedBox(height: 12),

        ConsolePanel(
          title: '远程登录',
          action: const ConsoleLink('连接指南', '/tutorials/connect'),
          child: Column(
            children: [
              _connectionRow(
                Icons.terminal,
                _isWindowsOS(systemLabel) ? '远程桌面 RDP' : '本地 SSH',
                _isWindowsOS(systemLabel) ? '使用远程桌面客户端登录' : '使用终端连接 Linux 实例',
                locked || resolvedStatus != 'running' ? null : _openRemote,
              ),
              if (instanceSupports(detail, 'vnc'))
                _connectionRow(
                  Icons.desktop_windows_outlined,
                  'VNC 控制台',
                  '查看启动画面，排查系统故障',
                  locked ? null : () => _choose('vnc'),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        ConsolePanel(
          title: '登录信息',
          action: instanceSupports(detail, 'reset_password')
              ? TextButton(
                  onPressed: locked ? null : () => _choose('password'),
                  child: const Text('重置密码'),
                )
              : null,
          child: _buildConnectionInfo(detail, access, systemLabel),
        ),
        const SizedBox(height: 12),
        ConsolePanel(
          title: '计费信息',
          action: TextButton(
            onPressed: () => _choose('renew'),
            child: const Text('立即续费 ›'),
          ),
          child: Column(
            children: [
              line('计费方式', '包年包月 · $monthlyPrice / 月'),
              line('创建时间', createdAt),
              line('到期时间', expireAt),
              _simpleInfo('剩余时间', remainingText, highlight: isExpiringSoon),
              if (destroy != null)
                line('自动删除', destroy > 0 ? '$destroy 天后' : '已到自动删除时间'),
            ],
          ),
        ),
      ],
    );
  }

  Widget _connectionRow(
    IconData icon,
    String title,
    String desc,
    VoidCallback? open,
  ) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(
      children: [
        Icon(icon, size: 22, color: AppColors.primary),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 3),
              Text(
                desc,
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 6),
        OutlinedButton(onPressed: open, child: const Text('连接')),
      ],
    ),
  );

  Widget _buildMonitorSummary(_SpecInfo spec) {
    final monitor = ref.watch(vpsMonitorStateProvider(widget.id));
    Widget gauge(
      String name,
      String capacity,
      VpsMonitorSeries series,
      Color color, {
      double maximum = 100,
    }) {
      final pct = series.values.lastOrNull == null || maximum <= 0
          ? null
          : series.values.last! * 100 / maximum;
      return Expanded(
        child: Column(
          children: [
            SizedBox.square(
              dimension: 78,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Positioned.fill(
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: CircularProgressIndicator(
                        value: ((pct ?? 0) / 100).clamp(0, 1),
                        strokeWidth: 6,
                        strokeCap: StrokeCap.round,
                        color: color,
                        backgroundColor: color.withValues(alpha: .12),
                      ),
                    ),
                  ),
                  Text(
                    pct == null ? '–' : '${pct.round()}%',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(
              name,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12),
            ),
            SizedBox(
              height: 28,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final v in series.values)
                    Container(
                      color: color,
                      width: 2,
                      margin: const EdgeInsets.symmetric(horizontal: .5),
                      height: v == null
                          ? 0
                          : maximum <= 0
                          ? 2
                          : (v / maximum * 28).clamp(2, 28),
                    ),
                ],
              ),
            ),
            Text(
              capacity,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 12,
              ),
            ),
          ],
        ),
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        gauge('CPU 使用率', '${spec.cpu} 核', monitor.cpu, const Color(0xff1265ed)),
        gauge(
          '内存使用率',
          '${spec.memoryGb} GB',
          monitor.memory,
          const Color(0xffef9418),
        ),
        gauge(
          '入站带宽使用率',
          spec.bandwidthMbps > 0 ? '${spec.bandwidthMbps} Mbps' : '- Mbps',
          monitor.trafficIn,
          const Color(0xff00a68a),
          maximum: spec.bandwidthMbps.toDouble(),
        ),
      ],
    );
  }

  Widget _buildConnectionInfo(
    Map<String, dynamic> detail,
    _AccessInfo access,
    String systemLabel,
  ) {
    final windows = _isWindowsOS(systemLabel);
    final locked =
        _resolveStatus(detail) == 'locked' || detail['locked'] == true;
    final remote = _splitRemote(access, windows);
    final address = remote.host.isEmpty
        ? ''
        : '${remote.host.contains(':') ? '[${remote.host}]' : remote.host}:${remote.port}';
    Widget entry(
      String label,
      String value, {
      bool visible = true,
      VoidCallback? toggle,
    }) {
      final canRead = !locked && visible;
      return _infoRow(
        label,
        Row(
          children: [
            Expanded(
              child: Text(
                value.isEmpty
                    ? '–'
                    : canRead
                    ? value
                    : '••••••••',
              ),
            ),
            if (value.isNotEmpty && toggle != null)
              IconButton(
                tooltip: visible ? '隐藏$label' : '显示$label',
                onPressed: locked ? null : toggle,
                icon: Icon(
                  visible
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  size: 17,
                ),
              ),
            if (value.isNotEmpty)
              IconButton(
                tooltip: '复制$label',
                onPressed: locked ? null : () => _copyText(value, label),
                icon: const Icon(Icons.copy, size: 16),
              ),
          ],
        ),
      );
    }

    return Column(
      children: [
        _infoRow('连接方式', Text(windows ? '远程桌面（RDP）' : 'SSH')),
        entry('远程地址', address),
        entry('系统用户', windows ? 'Administrator' : 'root'),
        entry(
          '系统密码',
          access.osPassword,
          visible: _showOsPassword,
          toggle: () => setState(() => _showOsPassword = !_showOsPassword),
        ),
        if (instanceSupports(detail, 'panel_login')) ...[
          entry('面板用户', detail['name']?.toString() ?? ''),
          entry(
            '面板密码',
            access.panelPassword,
            visible: _showPanelPassword,
            toggle: () =>
                setState(() => _showPanelPassword = !_showPanelPassword),
          ),
        ],
      ],
    );
  }

  Widget _buildMonitorTab() {
    final monitor = ref.watch(vpsMonitorStateProvider(widget.id));
    Widget chart(
      String title,
      VpsMonitorSeries series,
      Color color, {
      String unit = '%',
    }) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: ConsolePanel(
        title: title,
        caption: unit,
        action: Text(
          series.values.lastOrNull?.toStringAsFixed(2) ?? '未上报',
          style: TextStyle(color: color),
        ),
        child: series.values.whereType<double>().isEmpty
            ? const SizedBox(
                height: 120,
                child: Center(child: Text('上游未上报这项指标')),
              )
            : LineChart(
                values: series.values,
                labels: series.labels,
                lineColor: color,
                height: 160,
                enablePointSelection: true,
              ),
      ),
    );
    return DeskList(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                monitor.error ?? '实时监控',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            TextButton.icon(
              onPressed: monitor.loading
                  ? null
                  : () => ref
                        .read(vpsMonitorStateProvider(widget.id).notifier)
                        .fetchOnce(),
              icon: const DeskIcon('Refresh', size: 15),
              label: const Text('刷新'),
            ),
          ],
        ),
        chart('CPU 使用率', monitor.cpu, const Color(0xff1265ed)),
        chart('内存使用率', monitor.memory, const Color(0xffef9418)),
        chart(
          '网络吞吐 · 入站',
          monitor.trafficIn,
          const Color(0xff00a68a),
          unit: 'Mbps',
        ),
        chart(
          '网络吞吐 · 出站',
          monitor.trafficOut,
          const Color(0xff0064ea),
          unit: 'Mbps',
        ),
        chart('磁盘使用率', monitor.storage, const Color(0xff775ce0)),
      ],
    );
  }

  Widget _buildFirewall(BuildContext context) {
    final firewallAsync = ref.watch(vpsFirewallProvider(widget.id));
    return _resourcePanel(
      '防火墙',
      '添加规则',
      body: firewallAsync.when(
        data: (items) {
          final rules = items.map(_normalizeFirewallRule).toList();
          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(vpsFirewallProvider(widget.id));
              await ref.read(vpsFirewallProvider(widget.id).future);
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(14),
              children: [
                if (rules.isEmpty)
                  const EmptyState(
                    message: AppStrings.noData,
                    icon: Icons.security,
                  ),
                ...rules.map((rule) {
                  return Card(
                    child: ListTile(
                      title: Text(
                        '${rule['direction'] == '' ? '-' : rule['direction']} '
                        '${rule['protocol'] == '' ? '-' : rule['protocol']} '
                        '${rule['method'] == '' ? '-' : rule['method']} 端口: '
                        '${rule['port'] == '' ? '-' : rule['port']}',
                      ),
                      subtitle: Text(
                        'IP: ${rule['ip'] == '' ? '-' : rule['ip']}',
                      ),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete, color: Colors.red),
                        onPressed: rule['id'] == null
                            ? null
                            : () async {
                                await _operate(
                                  context,
                                  () => ref
                                      .read(vpsRepositoryProvider)
                                      .deleteFirewallRule(
                                        widget.id,
                                        int.parse('${rule['id']}'),
                                      ),
                                  '已删除',
                                  confirm: _ResourceChange.delete,
                                );
                                ref.invalidate(vpsFirewallProvider(widget.id));
                              },
                      ),
                    ),
                  );
                }),
              ],
            ),
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(e.toString())),
      ),
      onPressed: () => _networkDialog(true),
    );
  }

  Widget _buildPorts(BuildContext context) {
    final portsAsync = ref.watch(vpsPortsProvider(widget.id));
    return _resourcePanel(
      '端口映射',
      '添加端口映射',
      body: portsAsync.when(
        data: (items) {
          final ports = items.map(_normalizePortMapping).toList();
          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(vpsPortsProvider(widget.id));
              await ref.read(vpsPortsProvider(widget.id).future);
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(14),
              children: [
                if (ports.isEmpty)
                  const EmptyState(
                    message: AppStrings.noData,
                    icon: Icons.swap_horiz,
                  ),
                ...ports.map((item) {
                  final external = _formatPortExternal(item);
                  final rawName = (item['name'] ?? '').toString().trim();
                  final nameLower = rawName.toLowerCase();
                  final protectedNames = {
                    'ssh',
                    '远程桌面',
                    'rdp',
                    'remote desktop',
                  };
                  final isProtected =
                      protectedNames.contains(nameLower) ||
                      protectedNames.contains(rawName);
                  return Card(
                    child: ListTile(
                      title: Text('${item['name'] == '' ? '-' : item['name']}'),
                      subtitle: Text(
                        '外网地址  $external\n内网端口  ${item['dport'] == '' ? '-' : item['dport']}'
                        "${item['protocol'] != ''
                            ? '   ·   ${item['protocol'].toString().toUpperCase()}'
                            : mappingProtocols(ref.read(vpsDetailProvider).detail ?? {}).isEmpty
                            ? ''
                            : '   ·   协议未上报'}",
                      ),
                      trailing: IconButton(
                        icon: Icon(
                          Icons.delete,
                          color: isProtected ? AppColors.gray500 : Colors.red,
                        ),
                        onPressed: item['id'] == null || isProtected
                            ? null
                            : () async {
                                await _operate(
                                  context,
                                  () => ref
                                      .read(vpsRepositoryProvider)
                                      .deletePortMapping(
                                        widget.id,
                                        int.parse('${item['id']}'),
                                      ),
                                  '已删除',
                                  confirm: _ResourceChange.delete,
                                );
                                ref.invalidate(vpsPortsProvider(widget.id));
                              },
                      ),
                    ),
                  );
                }),
              ],
            ),
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(e.toString())),
      ),
      onPressed: () => _networkDialog(false),
    );
  }

  Widget _buildSnapshots(BuildContext context) {
    final snapshotAsync = ref.watch(vpsSnapshotsProvider(widget.id));
    return _resourcePanel(
      '快照',
      '创建快照',
      body: snapshotAsync.when(
        data: (items) {
          final snapshots = items.map(_normalizeSnapshotItem).toList();
          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(vpsSnapshotsProvider(widget.id));
              await ref.read(vpsSnapshotsProvider(widget.id).future);
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(14),
              children: [
                if (snapshots.isEmpty)
                  const EmptyState(
                    message: AppStrings.noData,
                    icon: Icons.camera_alt,
                  ),
                ...snapshots.map((item) {
                  return Card(
                    child: ListTile(
                      title: Text('${item['name'] == '' ? '-' : item['name']}'),
                      subtitle: Text(
                        '状态: ${item['state_label'] ?? '未知'}\n创建时间: ${DateFormatter.formatIso(item['created_at'])}',
                      ),
                      trailing: Wrap(
                        spacing: 8,
                        children: [
                          TextButton(
                            onPressed: item['id'] == null
                                ? null
                                : () async {
                                    await _operate(
                                      context,
                                      () => ref
                                          .read(vpsRepositoryProvider)
                                          .restoreSnapshot(
                                            widget.id,
                                            int.parse('${item['id']}'),
                                          ),
                                      '已提交恢复',
                                      confirm: _ResourceChange.restore,
                                    );
                                  },
                            child: const Text('恢复'),
                          ),
                          TextButton(
                            onPressed: item['id'] == null
                                ? null
                                : () async {
                                    await _operate(
                                      context,
                                      () => ref
                                          .read(vpsRepositoryProvider)
                                          .deleteSnapshot(
                                            widget.id,
                                            int.parse('${item['id']}'),
                                          ),
                                      '已删除',
                                      confirm: _ResourceChange.delete,
                                    );
                                    ref.invalidate(
                                      vpsSnapshotsProvider(widget.id),
                                    );
                                  },
                            child: const Text(
                              '删除',
                              style: TextStyle(color: Colors.red),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
              ],
            ),
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(e.toString())),
      ),
      onPressed: () async {
        await _operate(
          context,
          () => ref.read(vpsRepositoryProvider).createSnapshot(widget.id),
          '快照已创建',
        );
        ref.invalidate(vpsSnapshotsProvider(widget.id));
      },
    );
  }

  Widget _buildBackups(BuildContext context) {
    final backupAsync = ref.watch(vpsBackupsProvider(widget.id));
    return _resourcePanel(
      '备份',
      '创建备份',
      body: backupAsync.when(
        data: (items) {
          final backups = items.map(_normalizeBackupItem).toList();
          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(vpsBackupsProvider(widget.id));
              await ref.read(vpsBackupsProvider(widget.id).future);
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(14),
              children: [
                if (backups.isEmpty)
                  const EmptyState(
                    message: AppStrings.noData,
                    icon: Icons.cloud,
                  ),
                ...backups.map((item) {
                  return Card(
                    child: ListTile(
                      title: Text('${item['name'] == '' ? '-' : item['name']}'),
                      subtitle: Text(
                        '状态: ${item['state_label'] ?? '未知'}\n创建时间: ${DateFormatter.formatIso(item['created_at'])}',
                      ),
                      trailing: Wrap(
                        spacing: 8,
                        children: [
                          TextButton(
                            onPressed: item['id'] == null
                                ? null
                                : () async {
                                    await _operate(
                                      context,
                                      () => ref
                                          .read(vpsRepositoryProvider)
                                          .restoreBackup(
                                            widget.id,
                                            int.parse('${item['id']}'),
                                          ),
                                      '已提交恢复',
                                      confirm: _ResourceChange.restore,
                                    );
                                  },
                            child: const Text('恢复'),
                          ),
                          TextButton(
                            onPressed: item['id'] == null
                                ? null
                                : () async {
                                    await _operate(
                                      context,
                                      () => ref
                                          .read(vpsRepositoryProvider)
                                          .deleteBackup(
                                            widget.id,
                                            int.parse('${item['id']}'),
                                          ),
                                      '已删除',
                                      confirm: _ResourceChange.delete,
                                    );
                                    ref.invalidate(
                                      vpsBackupsProvider(widget.id),
                                    );
                                  },
                            child: const Text(
                              '删除',
                              style: TextStyle(color: Colors.red),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
              ],
            ),
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(e.toString())),
      ),
      onPressed: () async {
        await _operate(
          context,
          () => ref.read(vpsRepositoryProvider).createBackup(widget.id),
          '备份已创建',
        );
        ref.invalidate(vpsBackupsProvider(widget.id));
      },
    );
  }

  Widget _resourcePanel(
    String name,
    String action, {
    required Widget body,
    required VoidCallback onPressed,
  }) {
    final row = ref.watch(vpsDetailProvider).detail ?? {};
    final disabled = instanceStatus(row) == 'locked' || row['locked'] == true;
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Card(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      name,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      minimumSize: const Size(0, 38),
                    ),
                    onPressed: disabled
                        ? null
                        : () async {
                            if (name == '快照' || name == '备份') {
                              final confirmed = await showDialog<bool>(
                                context: context,
                                builder: (ctx) => ConsoleDialog(
                                  title: action,
                                  confirm: '确认创建',
                                  onSubmit: () => Navigator.pop(ctx, true),
                                  children: [
                                    Text(
                                      "${row['name'] ?? '实例'} · ${_resolveSystemLabel(row)}",
                                    ),
                                    const SizedBox(height: 14),
                                    Text('确认创建此实例的$name吗？'),
                                  ],
                                ),
                              );
                              if (confirmed != true || !mounted) return;
                            }
                            onPressed();
                          },
                    icon: const Icon(Icons.add, size: 17),
                    label: Text(action, style: const TextStyle(fontSize: 13)),
                  ),
                ],
              ),
            ),
            const Divider(),
            Expanded(child: body),
          ],
        ),
      ),
    );
  }

  Widget _infoRow(String label, Widget value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 80,
            child: Text(
              label,
              style: const TextStyle(color: AppColors.gray600),
              textAlign: TextAlign.left,
            ),
          ),
          Expanded(
            child: Align(alignment: Alignment.centerLeft, child: value),
          ),
        ],
      ),
    );
  }

  Widget _simpleInfo(String label, String value, {bool highlight = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          SizedBox(
            width: 80,
            child: Text(
              label,
              style: const TextStyle(color: AppColors.gray600),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                color: highlight ? AppColors.primary : null,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _resolveStatus(Map<String, dynamic> detail) {
    final rawStatus = detail['status']?.toString().toLowerCase() ?? '';
    final autoState = detail['automation_state'];
    if (autoState == null) return rawStatus;
    switch (int.tryParse(autoState.toString()) ?? -1) {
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
        return rawStatus;
    }
  }

  _SpecInfo _resolveSpec(Map<String, dynamic> detail) {
    dynamic spec =
        detail['spec'] ??
        detail['Spec'] ??
        detail['spec_json'] ??
        detail['SpecJSON'];
    if (spec is String) {
      try {
        spec = jsonDecode(spec);
      } catch (_) {
        spec = {};
      }
    }
    if (spec is! Map) spec = {};
    return _SpecInfo(
      cpu: _toInt(
        spec['cpu'] ?? spec['cores'] ?? detail['cpu'] ?? detail['cores'] ?? 0,
      ),
      memoryGb: _toInt(
        spec['memory_gb'] ??
            spec['mem_gb'] ??
            detail['memory_gb'] ??
            detail['mem_gb'] ??
            0,
      ),
      diskGb: _toInt(spec['disk_gb'] ?? detail['disk_gb'] ?? 0),
      bandwidthMbps: _toInt(
        spec['bandwidth_mbps'] ??
            spec['bandwidth'] ??
            detail['bandwidth_mbps'] ??
            0,
      ),
    );
  }

  _AccessInfo _parseAccessInfo(Map<String, dynamic> detail) {
    final info = _parseJson(
      detail['access_info'] ??
          detail['AccessInfo'] ??
          detail['access_info_json'] ??
          detail['AccessInfoJSON'],
    );
    return _AccessInfo(
      remoteIp: _toString(
        info['remote_ip'] ??
            info['ip'] ??
            info['public_ip'] ??
            info['ipv4'] ??
            info['Ip'] ??
            detail['ip'],
      ),
      remotePort: _toString(
        info['remote_port'] ?? info['port'] ?? info['ssh_port'] ?? info['Port'],
      ),
      osPassword: _toString(
        info['os_password'] ??
            info['password'] ??
            info['pass'] ??
            info['Password'],
      ),
      panelPassword: _toString(info['panel_password'] ?? info['panelPassword']),
      vncPassword: _toString(info['vnc_password'] ?? info['vnc']),
    );
  }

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
    if (input is Map) {
      return input.map((key, value) => MapEntry(key.toString(), value));
    }
    return {};
  }

  int _toInt(dynamic value) {
    if (value == null) return 0;
    if (value is num) return value.toInt();
    return int.tryParse(value.toString()) ?? 0;
  }

  double _toDouble(dynamic value) {
    if (value == null) return 0;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString()) ?? 0;
  }

  String _toString(dynamic value) {
    if (value == null) return '';
    return value.toString();
  }

  String _formatRemaining(String? expireAt) {
    if (expireAt == null || expireAt.isEmpty) return '-';
    final date = DateFormatter.parse(expireAt);
    if (date == null) return expireAt;
    final now = DateTime.now();
    final diff = date.difference(now);
    if (diff.isNegative) return '已过期';
    if (diff.inDays == 0) return '今天到期';
    return '${diff.inDays} 天';
  }

  bool _isExpiringSoon(String? expireAt) {
    final date = DateFormatter.parse(expireAt);
    return DateFormatter.isExpiringSoon(date, days: 7);
  }

  String _resolveSystemLabel(Map<String, dynamic> detail) =>
      instanceSystem(detail, ref.read(catalogProvider).systemImages);

  bool _isWindowsOS(String label) {
    return label.toLowerCase().contains('windows');
  }

  bool _resizeEnabled() {
    if (!instanceSupports(ref.read(vpsDetailProvider).detail ?? {}, 'resize'))
      return false;
    final settings = ref.read(siteProvider).settings;
    final value = settings['resize_enabled'];
    if (value == null) return true;
    if (value is bool) return value;
    final str = value.toString().toLowerCase();
    return str != 'false' && str != '0';
  }

  bool _isEmergencyRenewEligible(
    Map<String, dynamic> detail,
    Map<String, dynamic> settings,
  ) {
    final enabledRaw = settings['emergency_renew_enabled'];
    final enabled = enabledRaw == null
        ? true
        : (enabledRaw is bool
              ? enabledRaw
              : enabledRaw.toString().toLowerCase() != 'false');
    if (!enabled) return false;

    final expireAt = DateFormatter.parse(detail['expire_at']);
    if (expireAt == null) return false;
    final now = DateTime.now();
    if (expireAt.isBefore(now)) return false;

    var windowDays =
        int.tryParse(
          settings['emergency_renew_window_days']?.toString() ?? '7',
        ) ??
        7;
    var intervalHours =
        int.tryParse(
          settings['emergency_renew_interval_hours']?.toString() ?? '720',
        ) ??
        720;
    if (windowDays < 0) windowDays = 0;
    if (intervalHours <= 0) intervalHours = 24;

    if (windowDays > 0) {
      final windowStart = expireAt.subtract(Duration(days: windowDays));
      if (now.isBefore(windowStart)) return false;
    }

    final lastAtRaw = detail['last_emergency_renew_at'];
    final lastAt = DateFormatter.parse(lastAtRaw);
    if (lastAt != null) {
      final diffHours = now.difference(lastAt).inHours;
      if (diffHours < intervalHours) return false;
    }

    return true;
  }

  Map<String, dynamic> _normalizeFirewallRule(Map<String, dynamic> item) {
    return {
      'id':
          item['id'] ??
          item['ID'] ??
          item['rule_id'] ??
          item['RuleID'] ??
          item['firewall_id'] ??
          item['FirewallID'],
      'direction': _sanitizeValue(item['direction'] ?? item['Direction']),
      'protocol': _sanitizeValue(item['protocol'] ?? item['Protocol']),
      'port': _sanitizeValue(
        item['port'] ?? item['Port'] ?? item['start_port'] ?? item['StartPort'],
      ),
      'ip': _sanitizeValue(
        item['ip'] ?? item['IP'] ?? item['start_ip'] ?? item['StartIP'],
      ),
      'method': _sanitizeValue(item['method'] ?? item['Method']),
    };
  }

  Map<String, dynamic> _normalizePortMapping(Map<String, dynamic> item) {
    return {
      'id': item['id'] ?? item['ID'] ?? item['port_id'] ?? item['PortID'],
      'name': _sanitizeValue(item['name'] ?? item['Name'] ?? item['remark']),
      'protocol': _sanitizeValue(item['protocol'] ?? item['Protocol']),
      'sport': _sanitizeValue(
        item['sport'] ??
            item['Sport'] ??
            item['source_port'] ??
            item['SourcePort'],
      ),
      'dport': _sanitizeValue(
        item['dport'] ??
            item['Dport'] ??
            item['target_port'] ??
            item['TargetPort'],
      ),
      'api_url': _sanitizeValue(
        item['api_url'] ?? item['apiUrl'] ?? item['ApiUrl'],
      ),
    };
  }

  String _formatPortExternal(Map<String, dynamic> record) {
    final host = _sanitizeValue(record['api_url']);
    final port = _sanitizeValue(record['sport']);
    return mappedAddress(
      host,
      instanceIp(ref.read(vpsDetailProvider).detail ?? {}),
      port,
    );
  }

  Map<String, dynamic> _normalizeSnapshotItem(Map<String, dynamic> item) {
    final id =
        item['id'] ??
        item['ID'] ??
        item['snapshot_id'] ??
        item['snapshotId'] ??
        item['sid'] ??
        item['SID'] ??
        item['virtuals_id'] ??
        item['virtualsId'];
    final state = item['state'] ?? item['State'] ?? 0;
    final stateMeta = _snapshotBackupStateMeta(state);
    return {
      'id': id,
      'name': _sanitizeValue(item['name'] ?? item['Name']) != ''
          ? _sanitizeValue(item['name'] ?? item['Name'])
          : (id != null ? 'snapshot-$id' : 'snapshot'),
      'state': state,
      'state_label': stateMeta['label'],
      'state_badge': stateMeta['badge'],
      'created_at': _sanitizeValue(
        item['created_at'] ??
            item['create_time'] ??
            item['createdAt'] ??
            item['createTime'],
      ),
    };
  }

  Map<String, dynamic> _normalizeBackupItem(Map<String, dynamic> item) {
    final id =
        item['id'] ??
        item['ID'] ??
        item['backup_id'] ??
        item['backupId'] ??
        item['bid'] ??
        item['BID'];
    final state = item['state'] ?? item['State'] ?? 0;
    final stateMeta = _snapshotBackupStateMeta(state);
    return {
      'id': id,
      'name': _sanitizeValue(item['name'] ?? item['Name']) != ''
          ? _sanitizeValue(item['name'] ?? item['Name'])
          : (id != null ? 'backup-$id' : 'backup'),
      'state': state,
      'state_label': stateMeta['label'],
      'state_badge': stateMeta['badge'],
      'created_at': _sanitizeValue(
        item['created_at'] ??
            item['create_time'] ??
            item['createdAt'] ??
            item['createTime'],
      ),
    };
  }

  Map<String, String> _snapshotBackupStateMeta(dynamic state) {
    switch (_toInt(state)) {
      case 1:
        return {'label': '创建中', 'badge': 'processing'};
      case 2:
        return {'label': '创建成功', 'badge': 'success'};
      case 3:
        return {'label': '创建失败', 'badge': 'error'};
      case 4:
        return {'label': '恢复中', 'badge': 'processing'};
      case 5:
        return {'label': '删除中', 'badge': 'warning'};
      default:
        return {'label': '未知', 'badge': 'default'};
    }
  }

  String _sanitizeValue(dynamic value) {
    if (value == null) return '';
    final text = value.toString();
    if (text == '<nil>') return '';
    return text;
  }

  Future<void> _networkDialog(bool firewall) async {
    final created = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => NetworkDialog(widget.id, firewall: firewall),
    );
    if (!mounted || created != true) return;
    _refreshSecurityTabIfNeeded(firewall ? 2 : 3);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('已添加')));
  }

  Future<void> _openRenewDialog(BuildContext context) async {
    final detail = ref.read(vpsDetailProvider).detail;
    if (detail != null) await showRenewDialog(context, detail);
  }

  Future<void> _openResizeDialog(BuildContext context) async {
    final catalog = ref.read(catalogProvider);
    final detail = ref.read(vpsDetailProvider).detail ?? {};
    final specObj = _resolveSpec(detail);
    final specMap = _parseJson(detail['spec']);
    final currentDiskGb = specObj.diskGb;
    final currentPackageId = _toInt(
      detail['package_id'] ?? detail['packageId'] ?? detail['PackageID'],
    );
    final currentPackage = catalog.packages.firstWhere(
      (p) => _toInt(p['id']) == currentPackageId,
      orElse: () => <String, dynamic>{},
    );
    final planGroupId = _toInt(
      currentPackage['plan_group_id'] ??
          currentPackage['planGroupId'] ??
          currentPackage['PlanGroupID'],
    );
    final planGroup = catalog.planGroups.firstWhere(
      (g) => _toInt(g['id']) == planGroupId,
      orElse: () => <String, dynamic>{},
    );
    final packageOptions =
        catalog.packages
            .where(
              (p) =>
                  _toInt(
                    p['plan_group_id'] ?? p['planGroupId'] ?? p['PlanGroupID'],
                  ) ==
                  planGroupId,
            )
            .where((p) => p['active'] != false && p['visible'] != false)
            .toList()
          ..sort(
            (a, b) => _toDouble(
              a['monthly_price'],
            ).compareTo(_toDouble(b['monthly_price'])),
          );
    if (currentPackage.isNotEmpty &&
        !packageOptions.any((p) => _toInt(p['id']) == currentPackageId)) {
      packageOptions.insert(0, currentPackage);
    }
    if (packageOptions.isEmpty) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('暂无可用套餐')));
      }
      return;
    }

    Map<String, int> pkgSpec(Map<String, dynamic>? p) => {
      'cpu': _toInt(p?['cores'] ?? p?['cpu'] ?? p?['CPU'] ?? p?['Cores']),
      'memory_gb': _toInt(p?['memory_gb'] ?? p?['mem_gb'] ?? p?['MemoryGB']),
      'disk_gb': _toInt(p?['disk_gb'] ?? p?['DiskGB']),
      'bandwidth_mbps': _toInt(
        p?['bandwidth_mbps'] ?? p?['bandwidth'] ?? p?['BandwidthMB'],
      ),
    };
    String pkgLabel(Map<String, dynamic> p) {
      final s = pkgSpec(p);
      return '${p['name'] ?? '-'}（${s['cpu']}核 ${s['memory_gb']}GB ${s['disk_gb']}GB ${s['bandwidth_mbps']}Mbps）';
    }

    Map<String, dynamic>? findPkg(int? id) {
      if (id == null || id <= 0) return null;
      final hit = packageOptions.firstWhere(
        (p) => _toInt(p['id']) == id,
        orElse: () => <String, dynamic>{},
      );
      return hit.isEmpty ? null : hit;
    }

    Map<String, dynamic> normRule(
      dynamic minRaw,
      dynamic maxRaw,
      dynamic stepRaw,
      int fallbackMax,
    ) {
      final min = _toInt(minRaw);
      final max = _toInt(maxRaw);
      final step = math.max(1, _toInt(stepRaw == null ? 1 : stepRaw));
      if (min == -1 || max == -1) {
        return {'disabled': true, 'min': 0, 'max': 0, 'step': 1};
      }
      final effectiveMin = min > 0 ? min : 0;
      final effectiveMax = max > 0 ? max : fallbackMax;
      return {
        'disabled': false,
        'min': effectiveMin,
        'max': math.max(effectiveMin, effectiveMax),
        'step': step,
      };
    }

    Map<String, Map<String, dynamic>> addonRule(
      Map<String, dynamic>? targetPkg,
    ) {
      final core = normRule(
        planGroup['add_core_min'],
        planGroup['add_core_max'],
        planGroup['add_core_step'],
        64,
      );
      final mem = normRule(
        planGroup['add_mem_min'],
        planGroup['add_mem_max'],
        planGroup['add_mem_step'],
        256,
      );
      final bw = normRule(
        planGroup['add_bw_min'],
        planGroup['add_bw_max'],
        planGroup['add_bw_step'],
        1000,
      );
      final diskBase = normRule(
        planGroup['add_disk_min'],
        planGroup['add_disk_max'],
        planGroup['add_disk_step'],
        2000,
      );
      final disk = diskPolicy(
        detail,
        diskBase,
        currentDiskGb,
        targetPkg == null
            ? currentDiskGb
            : _toInt(targetPkg['disk_gb'] ?? targetPkg['DiskGB']),
      );
      return {
        'add_cores': core,
        'add_mem_gb': mem,
        'add_disk_gb': disk,
        'add_bw_mbps': bw,
      };
    }

    bool pkgDisabled(Map<String, dynamic>? pkg) =>
        pkg == null || addonRule(pkg)['add_disk_gb']?['impossible'] == true;
    final fallbackSpec = {
      'cpu': specObj.cpu,
      'memory_gb': specObj.memoryGb,
      'disk_gb': specObj.diskGb,
      'bandwidth_mbps': specObj.bandwidthMbps,
    };
    final fromPkg = pkgSpec(currentPackage);
    final specForCompare = fromPkg.values.any((v) => v > 0)
        ? fromPkg
        : fallbackSpec;
    bool samePkg(Map<String, dynamic>? pkg) {
      if (pkg == null) return false;
      if (_toInt(pkg['id']) == _toInt(currentPackage['id'])) return true;
      final a = pkg['product_id'] ?? pkg['ProductID'];
      final b = currentPackage['product_id'] ?? currentPackage['ProductID'];
      if (a != null && b != null && a.toString() == b.toString()) return true;
      final s = pkgSpec(pkg);
      return s['cpu'] == specForCompare['cpu'] &&
          s['memory_gb'] == specForCompare['memory_gb'] &&
          s['disk_gb'] == specForCompare['disk_gb'] &&
          s['bandwidth_mbps'] == specForCompare['bandwidth_mbps'];
    }

    int? targetPackageId =
        packageOptions.any((p) => _toInt(p['id']) == currentPackageId)
        ? currentPackageId
        : _toInt(packageOptions.first['id']);
    bool resetAddons = false;
    String scheduleMode = 'now';
    final scheduledAtController = TextEditingController();
    final addCoresController = TextEditingController(
      text: _toInt(specMap['add_cores'] ?? specMap['AddCores']).toString(),
    );
    final addMemController = TextEditingController(
      text: _toInt(specMap['add_mem_gb'] ?? specMap['AddMemGB']).toString(),
    );
    final addDiskController = TextEditingController(
      text: _toInt(specMap['add_disk_gb'] ?? specMap['AddDiskGB']).toString(),
    );
    final addBwController = TextEditingController(
      text: _toInt(specMap['add_bw_mbps'] ?? specMap['AddBWMbps']).toString(),
    );
    final currentAddons = {
      'add_cores': _toInt(specMap['add_cores'] ?? specMap['AddCores']),
      'add_mem_gb': _toInt(specMap['add_mem_gb'] ?? specMap['AddMemGB']),
      'add_disk_gb': _toInt(specMap['add_disk_gb'] ?? specMap['AddDiskGB']),
      'add_bw_mbps': _toInt(specMap['add_bw_mbps'] ?? specMap['AddBWMbps']),
    };
    Map<String, dynamic>? quote;
    String? quoteError;
    bool quoteLoading = false;
    int? readStrict(
      TextEditingController c,
      String label,
      Map<String, dynamic> rule, {
      required bool showError,
    }) {
      final text = c.text.trim();
      if (text.isEmpty || !RegExp(r'^\d+$').hasMatch(text)) {
        if (showError && mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('$label 必须是数字')));
        }
        return null;
      }
      final value = int.parse(text);
      final min = _toInt(rule['min']);
      final max = _toInt(rule['max']);
      final step = math.max(1, _toInt(rule['step']));
      if (value < min || value > max) {
        if (showError && mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('$label 必须在 $min-$max 之间')));
        }
        return null;
      }
      if ((value - min) % step != 0) {
        if (showError && mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('$label 必须按步长 $step 递增')));
        }
        return null;
      }
      return value;
    }

    Map<String, int>? readAddonSpec(
      Map<String, Map<String, dynamic>> r, {
      required bool showError,
    }) {
      final cores = readStrict(
        addCoresController,
        '追加 CPU 核心',
        r['add_cores']!,
        showError: showError,
      );
      if (cores == null) return null;
      final mem = readStrict(
        addMemController,
        '追加内存',
        r['add_mem_gb']!,
        showError: showError,
      );
      if (mem == null) return null;
      final disk = readStrict(
        addDiskController,
        '追加磁盘',
        r['add_disk_gb']!,
        showError: showError,
      );
      if (disk == null) return null;
      final bw = readStrict(
        addBwController,
        '追加带宽',
        r['add_bw_mbps']!,
        showError: showError,
      );
      if (bw == null) return null;
      return {
        'add_cores': cores,
        'add_mem_gb': mem,
        'add_disk_gb': disk,
        'add_bw_mbps': bw,
      };
    }

    void resetMin(Map<String, Map<String, dynamic>> r) {
      addCoresController.text = _toInt(r['add_cores']?['min']).toString();
      addMemController.text = _toInt(r['add_mem_gb']?['min']).toString();
      addDiskController.text = _toInt(r['add_disk_gb']?['min']).toString();
      addBwController.text = _toInt(r['add_bw_mbps']?['min']).toString();
    }

    Map<String, int> minAddonSpec(Map<String, Map<String, dynamic>> r) => {
      'add_cores': _toInt(r['add_cores']?['min']),
      'add_mem_gb': _toInt(r['add_mem_gb']?['min']),
      'add_disk_gb': _toInt(r['add_disk_gb']?['min']),
      'add_bw_mbps': _toInt(r['add_bw_mbps']?['min']),
    };
    bool sameTarget(Map<String, int>? addonSpec) {
      final p = findPkg(targetPackageId);
      final sameAddons = addonSpec == null
          ? true
          : addonSpec['add_cores'] == currentAddons['add_cores'] &&
                addonSpec['add_mem_gb'] == currentAddons['add_mem_gb'] &&
                addonSpec['add_disk_gb'] == currentAddons['add_disk_gb'] &&
                addonSpec['add_bw_mbps'] == currentAddons['add_bw_mbps'];
      return p != null && samePkg(p) && sameAddons;
    }

    Map<String, dynamic> payload(
      Map<String, Map<String, dynamic>> r, {
      Map<String, int>? addonSpec,
    }) {
      final minSpec = {
        'add_cores': _toInt(r['add_cores']?['min']),
        'add_mem_gb': _toInt(r['add_mem_gb']?['min']),
        'add_disk_gb': _toInt(r['add_disk_gb']?['min']),
        'add_bw_mbps': _toInt(r['add_bw_mbps']?['min']),
      };
      final data = <String, dynamic>{
        'target_package_id': targetPackageId,
        'reset_addons': resetAddons,
        'spec': resetAddons ? minSpec : addonSpec,
      };
      if (scheduleMode == 'scheduled' &&
          scheduledAtController.text.trim().isNotEmpty) {
        data['scheduled_at'] = scheduledAtController.text.trim();
      }
      return data;
    }

    Future<void> fetchQuote(StateSetter setModalState) async {
      final target = findPkg(targetPackageId);
      final rules = addonRule(target);
      if (target == null || pkgDisabled(target)) {
        setModalState(() {
          quote = null;
          quoteError = '目标套餐无法满足当前磁盘容量';
        });
        return;
      }
      final addonSpec = resetAddons
          ? minAddonSpec(rules)
          : readAddonSpec(rules, showError: false);
      if (addonSpec == null) {
        setModalState(() {
          quote = null;
          quoteError = '附加项必须是合法数字并满足范围/步长要求';
        });
        return;
      }
      if (sameTarget(addonSpec)) {
        setModalState(() {
          quote = null;
          quoteError = null;
        });
        return;
      }
      setModalState(() {
        quoteLoading = true;
        quoteError = null;
      });
      try {
        final res = await ref
            .read(vpsRepositoryProvider)
            .quoteResize(widget.id, payload(rules, addonSpec: addonSpec));
        setModalState(() {
          quote = res['quote'] is Map<String, dynamic> ? res['quote'] : res;
        });
      } on DioException catch (e) {
        final status = e.response?.statusCode;
        setModalState(() {
          quote = null;
          quoteError = status == 409
              ? '已有进行中的升降配任务/订单'
              : _extractErrorMessage(e);
        });
      } catch (e) {
        setModalState(() {
          quote = null;
          quoteError = _extractErrorMessage(e);
        });
      } finally {
        setModalState(() => quoteLoading = false);
      }
    }

    var submitting = false;
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) {
          void clearQuote(String _) => setModalState(() {
            quote = null;
            quoteError = null;
          });
          void updateQuote(VoidCallback fn) {
            if (context.mounted) setModalState(fn);
          }

          final rules = addonRule(findPkg(targetPackageId));
          String helper(Map<String, dynamic> r) {
            if (r['fixed'] == true) return '当前实例磁盘固定为 $currentDiskGb GB';
            if (r['disabled'] == true) return '当前线路不支持该附加项调整';
            return '范围 ${_toInt(r['min'])}-${_toInt(r['max'])}，步长 ${_toInt(r['step'])}';
          }

          return ConsoleDialog(
            title: '变更配置',
            confirm: '生成变更订单',
            busy: submitting || quoteLoading,
            onSubmit: () async {
              if (targetPackageId == null) {
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(const SnackBar(content: Text('请选择目标套餐')));
                return;
              }
              final targetPkg = findPkg(targetPackageId);
              if (targetPkg == null || pkgDisabled(targetPkg)) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('目标套餐无法满足当前磁盘容量，无法切换')),
                );
                return;
              }
              final submitRules = addonRule(targetPkg);
              final addonSpec = resetAddons
                  ? minAddonSpec(submitRules)
                  : readAddonSpec(submitRules, showError: true);
              if (addonSpec == null) return;
              if (sameTarget(addonSpec)) {
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(const SnackBar(content: Text('不能选择当前套餐')));
                return;
              }
              if (scheduleMode == 'scheduled' &&
                  scheduledAtController.text.trim().isEmpty) {
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(const SnackBar(content: Text('请选择执行时间')));
                return;
              }
              setModalState(() => submitting = true);
              try {
                final res = await ref
                    .read(vpsRepositoryProvider)
                    .createResizeOrder(
                      widget.id,
                      payload(submitRules, addonSpec: addonSpec),
                    );
                if (!context.mounted) return;
                Navigator.pop(context);
                final orderId =
                    res['order']?['id'] ??
                    res['order_id'] ??
                    res['orderId'] ??
                    res['id'];
                if (orderId != null) {
                  if (mounted) this.context.go('/console/orders/$orderId');
                } else if (context.mounted) {
                  final success = scheduleMode == 'scheduled'
                      ? '已生成升降配订单，将在指定时间执行'
                      : '已生成升降配订单';
                  ScaffoldMessenger.of(
                    context,
                  ).showSnackBar(SnackBar(content: Text(success)));
                }
              } on DioException catch (e) {
                if (e.response?.statusCode == 409) {
                  final data = e.response?.data ?? {};
                  final orderId =
                      data['order']?['id'] ??
                      data['order_id'] ??
                      data['orderId'];
                  if (!context.mounted) return;
                  await _showConflictDialog(
                    context,
                    title: '已有进行中的升降配任务/订单',
                    message: data['message']?.toString() ?? '已有进行中的升降配任务/订单',
                    orderId: orderId,
                  );
                  return;
                }
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(_extractErrorMessage(e))),
                  );
                }
              } catch (e) {
                if (context.mounted)
                  setModalState(() => quoteError = _extractErrorMessage(e));
              } finally {
                if (context.mounted) setModalState(() => submitting = false);
              }
            },
            children: [
              TextFormField(
                initialValue:
                    '${pkgLabel(currentPackage)} /月费 ${MoneyFormatter.format(_toDouble(currentPackage['monthly_price']))}',
                decoration: const InputDecoration(labelText: '当前套餐'),
                enabled: false,
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<int>(
                initialValue: targetPackageId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: '目标套餐'),
                selectedItemBuilder: (ctx) => packageOptions
                    .map(
                      (e) => Text(pkgLabel(e), overflow: TextOverflow.ellipsis),
                    )
                    .toList(),
                items: packageOptions
                    .map(
                      (e) => DropdownMenuItem<int>(
                        value: _toInt(e['id']),
                        enabled: !pkgDisabled(e),
                        child: Text(
                          '${pkgLabel(e)} /月费 ${MoneyFormatter.format(_toDouble(e['monthly_price']))}',
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (value) => setModalState(() {
                  targetPackageId = value;
                  resetAddons = false;
                  scheduleMode = 'now';
                  scheduledAtController.clear();
                  quote = null;
                  quoteError = null;
                  resetMin(addonRule(findPkg(targetPackageId)));
                }),
              ),
              SwitchListTile(
                title: const Text('重置附加项'),
                value: resetAddons,
                onChanged: (v) => setModalState(() {
                  resetAddons = v;
                  if (v) resetMin(rules);
                  quote = null;
                  quoteError = null;
                }),
              ),
              const SizedBox(height: 12),
              TextField(
                onChanged: clearQuote,
                controller: addCoresController,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  labelText: '追加 CPU 核心',
                  helperText: helper(rules['add_cores']!),
                ),
                enabled:
                    !resetAddons && rules['add_cores']?['disabled'] != true,
              ),
              const SizedBox(height: 12),
              TextField(
                onChanged: clearQuote,
                controller: addMemController,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  labelText: '追加内存(GB)',
                  helperText: helper(rules['add_mem_gb']!),
                ),
                enabled:
                    !resetAddons && rules['add_mem_gb']?['disabled'] != true,
              ),
              const SizedBox(height: 12),
              TextField(
                onChanged: clearQuote,
                controller: addDiskController,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  labelText: '追加磁盘(GB)',
                  helperText: helper(rules['add_disk_gb']!),
                ),
                enabled:
                    !resetAddons &&
                    rules['add_disk_gb']?['fixed'] != true &&
                    rules['add_disk_gb']?['disabled'] != true,
              ),
              const SizedBox(height: 12),
              TextField(
                onChanged: clearQuote,
                controller: addBwController,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  labelText: '追加带宽(Mbps)',
                  helperText: helper(rules['add_bw_mbps']!),
                ),
                enabled:
                    !resetAddons && rules['add_bw_mbps']?['disabled'] != true,
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                initialValue: scheduleMode,
                decoration: const InputDecoration(labelText: '执行方式'),
                items: const [
                  DropdownMenuItem(value: 'now', child: Text('立即执行')),
                  DropdownMenuItem(value: 'scheduled', child: Text('定时执行')),
                ],
                onChanged: (value) =>
                    setModalState(() => scheduleMode = value ?? 'now'),
              ),
              if (scheduleMode == 'scheduled')
                TextField(
                  controller: scheduledAtController,
                  decoration: const InputDecoration(
                    labelText: '执行时间 (YYYY-MM-DD HH:mm:ss)',
                  ),
                ),
              const SizedBox(height: 8),
              if (quoteLoading) const LinearProgressIndicator(minHeight: 2),
              if (quote != null)
                Text(
                  '本周期需支付: ${MoneyFormatter.format(_toDouble(quote?['charge_amount'] ?? quote?['chargeAmount']))}',
                ),
              if (quoteError != null && quoteError!.isNotEmpty)
                Text(
                  quoteError!,
                  style: const TextStyle(color: AppColors.danger),
                ),

              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () => fetchQuote(updateQuote),
                child: const Text('计算报价'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _openReinstallDialog(BuildContext context) async {
    final detail = ref.read(vpsDetailProvider).detail ?? {};
    final catalog = ref.read(catalogProvider);
    var lineId = _toInt(
      detail['line_id'] ?? detail['lineId'] ?? detail['LineID'],
    );
    if (lineId <= 0) {
      final packageId = _toInt(
        detail['package_id'] ?? detail['packageId'] ?? detail['PackageID'],
      );
      if (packageId > 0) {
        final currentPackage = catalog.packages.firstWhere(
          (item) => _toInt(item['id']) == packageId,
          orElse: () => <String, dynamic>{},
        );
        final planGroupId = _toInt(
          currentPackage['plan_group_id'] ??
              currentPackage['planGroupId'] ??
              currentPackage['PlanGroupID'],
        );
        if (planGroupId > 0) {
          final planGroup = catalog.planGroups.firstWhere(
            (item) => _toInt(item['id']) == planGroupId,
            orElse: () => <String, dynamic>{},
          );
          lineId = _toInt(
            planGroup['line_id'] ?? planGroup['lineId'] ?? planGroup['LineID'],
          );
        }
      }
    }

    List<Map<String, dynamic>> images;
    try {
      images = await ref
          .read(catalogRepositoryProvider)
          .listSystemImages(lineId: lineId > 0 ? lineId : null);
    } catch (e) {
      if (!context.mounted) return;
      final message = _extractErrorMessage(e);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
      return;
    }

    final options = images
        .where((item) => (item['enabled'] ?? item['Enabled']) != false)
        .map(
          (item) => {
            'templateId': _toInt(
              item['image_id'] ??
                  item['ImageID'] ??
                  item['id'] ??
                  item['ID'] ??
                  item['templateid'],
            ),
            'name': (item['name'] ?? item['Name'] ?? '镜像').toString(),
          },
        )
        .where((item) => (item['templateId'] as int) > 0)
        .toList();
    if (options.isEmpty) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('当前线路暂无可用镜像')));
      return;
    }

    if (context.mounted) await _systemDialog(context, options);
  }

  Future<void> _openResetPasswordDialog(BuildContext context) =>
      _systemDialog(context);

  Future<void> _systemDialog(
    BuildContext context, [
    List<Map<String, dynamic>>? images,
  ]) async {
    final detail = ref.read(vpsDetailProvider).detail ?? {};
    if (instanceStatus(detail) == 'locked' || detail['locked'] == true) return;
    final reinstall = images != null;
    final options = {
      for (final row in images ?? <Map<String, dynamic>>[])
        row['templateId'] as int: row['name'].toString(),
    };
    var templateId = options.keys.firstOrNull;
    var password = reinstall ? _parseAccessInfo(detail).osPassword : '';
    var visible = false, busy = false;
    int generation = 0;
    String? error;
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => ConsoleDialog(
          title: reinstall ? '重装系统' : '重置密码',
          confirm: reinstall ? '确认重装' : '确认重置',
          busy: busy,
          error: error,
          onSubmit: password.trim().isEmpty
              ? null
              : () async {
                  final value = password.trim();
                  final validation = _validateOsPassword(value);
                  if (validation != null) {
                    update(() => error = validation);
                    return;
                  }
                  update(() {
                    busy = true;
                    error = null;
                  });
                  try {
                    final repo = ref.read(vpsRepositoryProvider);
                    if (reinstall) {
                      await repo.resetOs(widget.id, {
                        'template_id': templateId,
                        'password': value,
                      });
                    } else {
                      await repo.resetOsPassword(widget.id, {
                        'password': value,
                      });
                    }
                    if (ctx.mounted) Navigator.pop(ctx, true);
                  } catch (e) {
                    if (ctx.mounted)
                      update(() {
                        busy = false;
                        error = _extractErrorMessage(e);
                      });
                  }
                },
          children: [
            if (reinstall) ...[
              const DialogNote('重装将清除系统盘数据，请先备份重要文件。', warning: true),
              const SizedBox(height: 16),
              const FieldTitle('系统镜像'),
              DropdownButtonFormField<int>(
                initialValue: templateId,
                isExpanded: true,
                items: [
                  for (final entry in options.entries)
                    DropdownMenuItem(
                      value: entry.key,
                      child: Row(
                        children: [
                          SystemIcon(entry.value),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              entry.value,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
                onChanged: (id) => update(() => templateId = id),
              ),
              const SizedBox(height: 16),
            ],
            Row(
              children: [
                Expanded(child: Text(reinstall ? '重装密码' : '新密码')),
                TextButton(
                  onPressed: () => update(() {
                    final rng = math.Random.secure();
                    const groups = [
                      'abcdefghijkmnpqrstuvwxyz',
                      'ABCDEFGHJKLMNPQRSTUVWXYZ',
                      '23456789',
                      '!@#%_-',
                    ];
                    final chars = [
                      for (int i = 0; i < 12; i++)
                        groups[i % 4][rng.nextInt(groups[i % 4].length)],
                    ]..shuffle(rng);
                    password = chars.join();
                    generation++;
                    visible = true;
                    error = null;
                  }),
                  child: const Text('随机生成'),
                ),
              ],
            ),
            TextFormField(
              key: ValueKey(generation),
              initialValue: password,
              autocorrect: false,
              enableSuggestions: false,
              obscureText: !visible,
              maxLength: _maxPasswordLength,
              decoration: InputDecoration(
                hintText: '请输入系统密码',
                suffixIcon: IconButton(
                  tooltip: visible ? '隐藏密码' : '显示密码',
                  onPressed: () => update(() => visible = !visible),
                  icon: Icon(
                    visible
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    size: 18,
                  ),
                ),
              ),
              onChanged: (value) => update(() {
                password = value;
                error = null;
              }),
            ),
            const Text(
              '至少 8 位，包含大小写字母、数字、特殊符号中的至少三类。',
              style: TextStyle(fontSize: 12),
            ),
          ],
        ),
      ),
    );
    if (result == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(reinstall ? '已放入重装队列' : '已提交密码重置请求')),
      );
      ref.read(vpsDetailProvider.notifier).fetch(widget.id);
    }
  }

  Future<void> _openRefundDialog(BuildContext context) async {
    var reason = '', busy = false;
    String? error;
    final message = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => ConsoleDialog(
          title: '申请退款',
          confirm: '提交申请',
          busy: busy,
          error: error,
          onSubmit: reason.trim().isEmpty
              ? null
              : () async {
                  update(() {
                    busy = true;
                    error = null;
                  });
                  try {
                    final result = await ref
                        .read(vpsRepositoryProvider)
                        .requestRefund(widget.id, {'reason': reason.trim()});
                    final order =
                        result['order']?['id'] ??
                        result['order_id'] ??
                        result['orderId'];
                    if (ctx.mounted)
                      Navigator.pop(
                        ctx,
                        order == null ? '已提交退款申请' : '已提交退款申请，订单 #$order',
                      );
                  } catch (e) {
                    if (ctx.mounted)
                      update(() {
                        busy = false;
                        error = _extractErrorMessage(e);
                      });
                  }
                },
          children: [
            const FieldTitle('退款原因'),
            TextField(
              minLines: 4,
              maxLines: 6,
              maxLength: _maxRefundReasonLength,
              decoration: const InputDecoration(hintText: '请说明遇到的问题及退款原因'),
              onChanged: (text) => update(() => reason = text),
            ),
          ],
        ),
      ),
    );
    if (message != null && context.mounted)
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _submitEmergencyRenew() async {
    final confirmed =
        await showDialog<bool>(
          context: context,
          builder: (ctx) => ConsoleDialog(
            title: '紧急续费',
            confirm: '确认紧急续费',
            onSubmit: () => Navigator.pop(ctx, true),
            children: [
              const DialogNote('每个计费周期只能使用一次。', warning: true),
              const SizedBox(height: 12),
              const Text('仅在无法联系管理员时使用。系统将临时延长实例使用时间，请尽快正常续费。'),
            ],
          ),
        ) ??
        false;
    if (!confirmed || !context.mounted) return;

    await _operate(
      context,
      () => ref.read(vpsRepositoryProvider).emergencyRenew(widget.id),
      '已提交紧急续费',
    );
  }

  Future<void> _operate(
    BuildContext context,
    Future<void> Function() action,
    String successMessage, {
    _ResourceChange? confirm,
  }) async {
    if (confirm != null) {
      final deleting = confirm == _ResourceChange.delete;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => ConsoleDialog(
          title: deleting ? '删除资源' : '恢复实例',
          confirm: deleting ? '确认删除' : '确认恢复',
          onSubmit: () => Navigator.pop(ctx, true),
          children: [
            DialogNote(
              deleting ? '删除后无法恢复，请确认已选中正确的资源。' : '恢复会覆盖当前实例数据，请先备份重要文件。',
              warning: true,
            ),
          ],
        ),
      );
      if (!context.mounted || confirmed != true) return;
    }
    try {
      await action();
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(successMessage)));
        ref.read(vpsDetailProvider.notifier).fetch(widget.id);
      }
    } catch (e) {
      if (context.mounted) {
        final message = _extractErrorMessage(e);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(message)));
      }
    }
  }

  String _extractErrorMessage(dynamic error) {
    if (error is DioException) {
      final data = error.response?.data;
      if (data is Map<String, dynamic>) {
        final msg = data['error']?.toString() ?? data['message']?.toString();
        if (msg != null && msg.isNotEmpty) return msg;
      }
      if (data is String && data.isNotEmpty) {
        final msg = _extractMsgFromString(data);
        if (msg != null) return msg;
      }
      final fallback = error.message;
      if (fallback != null && fallback.isNotEmpty) return fallback;
    }
    final text = error.toString();
    final msg = _extractMsgFromString(text);
    return msg ?? text;
  }

  String? _extractMsgFromString(String text) {
    if (text.contains('Parameter verification failed')) {
      return '密码不符合要求，请使用更复杂的密码';
    }
    final match = RegExp(r'"msg"\\s*:\\s*"([^"]+)"').firstMatch(text);
    if (match != null) return match.group(1);
    final errIndex = text.indexOf('automation error:');
    if (errIndex >= 0) {
      final end = text.indexOf('|', errIndex);
      if (end > errIndex) {
        return text.substring(errIndex, end).trim();
      }
      return text.substring(errIndex).trim();
    }
    return null;
  }

  String? _validateOsPassword(String value) {
    if (value.length < 8 || value.length > _maxPasswordLength) {
      return '系统密码长度需为 8-$_maxPasswordLength 位';
    }
    final hasLower = RegExp(r'[a-z]').hasMatch(value);
    final hasUpper = RegExp(r'[A-Z]').hasMatch(value);
    final hasDigit = RegExp(r'\d').hasMatch(value);
    final hasSpecial = RegExp(
      r'[!@#\$%\^&*()_+\-=\[\]{}|\\:;"<>,.?/`~]',
    ).hasMatch(value);
    final categories = <bool>[
      hasLower,
      hasUpper,
      hasDigit,
      hasSpecial,
    ].where((e) => e).length;
    if (categories < 3) {
      return '系统密码需包含大小写字母、数字、特殊符号中的至少三类';
    }
    return null;
  }

  Future<void> _copyText(String text, String name) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('已复制$name')));
  }

  Future<void> _openPanel() async {
    await _openRedirectInBrowser('panel', actionLabel: '控制面板');
  }

  Future<void> _openRemote() async {
    final detail = ref.read(vpsDetailProvider).detail ?? {};
    final access = _parseAccessInfo(detail);
    final systemLabel = _resolveSystemLabel(detail);
    final isWindows = _isWindowsOS(systemLabel);
    final remote = _splitRemote(access, isWindows);
    if (remote.host.isEmpty || remote.port.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('远程地址为空')));
      }
      return;
    }

    final username = isWindows ? 'administrator' : 'root';
    final password = access.osPassword;
    final platform = getPlatformUtils();

    if (platform.isMobile) {
      var shown = false;
      await showDialog(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, update) => ConsoleDialog(
            title: isWindows ? '远程桌面 RDP' : '本地 SSH',
            cancel: '关闭',
            confirm: '复制地址',
            onSubmit: () => _copyText(
              '${remote.host.contains(":") ? '[${remote.host}]' : remote.host}:${remote.port}',
              '远程地址',
            ),
            children: [
              DialogNote(isWindows ? '请在远程桌面客户端输入以下信息。' : '请在 SSH 客户端输入以下信息。'),
              const SizedBox(height: 14),
              _infoRow('主机', SelectableText(remote.host)),
              _infoRow('端口', SelectableText(remote.port)),
              _infoRow('系统用户', SelectableText(username)),
              if (password.isNotEmpty)
                _infoRow(
                  '系统密码',
                  Row(
                    children: [
                      Expanded(child: Text(shown ? password : '••••••••')),
                      IconButton(
                        tooltip: shown ? '隐藏密码' : '显示密码',
                        onPressed: () => update(() => shown = !shown),
                        icon: Icon(
                          shown
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          size: 17,
                        ),
                      ),
                      IconButton(
                        tooltip: '复制密码',
                        onPressed: () => _copyText(password, '系统密码'),
                        icon: const Icon(Icons.copy, size: 16),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      );
      return;
    }

    if (platform.isWeb) {
      if (isWindows) {
        _downloadRdpFile(remote.host, remote.port, username);
      } else {
        _downloadSshFile(remote.host, remote.port, username, password);
      }
      return;
    }

    if (platform.isWindows) {
      final launcher = getDesktopLauncher();
      if (isWindows) {
        await launcher.launchWindowsRdp(
          host: remote.host,
          port: remote.port,
          username: username,
          password: password,
        );
      } else {
        await launcher.launchWindowsSsh(
          host: remote.host,
          port: remote.port,
          username: username,
        );
      }
      return;
    }

    if (isWindows) {
      _downloadRdpFile(remote.host, remote.port, username);
    } else {
      _downloadSshFile(remote.host, remote.port, username, password);
    }
  }

  Future<void> _openRedirectInBrowser(
    String action, {
    required String actionLabel,
  }) async {
    try {
      final url = await ref
          .read(vpsRepositoryProvider)
          .resolveRemoteRedirect(widget.id, action: action);
      final opened = await _launchBrowserUrl(url, silent: true);
      if (!opened && mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$actionLabel 打开失败：无法拉起浏览器')));
      }
    } catch (e) {
      if (!mounted) return;
      final msg = e.toString().replaceAll('Exception: ', '').trim();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg.isEmpty ? '$actionLabel 打开失败' : msg)),
      );
    }
  }

  Future<bool> _launchBrowserUrl(String url, {bool silent = false}) async {
    final uri = Uri.tryParse(url);
    if (uri == null) {
      if (!silent && mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('跳转地址无效')));
      }
      return false;
    }

    const modes = <LaunchMode>[
      LaunchMode.externalApplication,
      LaunchMode.platformDefault,
    ];
    for (final mode in modes) {
      try {
        final opened = await launchUrl(uri, mode: mode);
        if (opened) {
          return true;
        }
      } catch (_) {
        // Try next mode.
      }
    }

    if (!silent && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('无法打开浏览器')));
    }
    return false;
  }

  _RemoteHost _splitRemote(_AccessInfo access, bool windows) {
    final raw = access.remoteIp.trim();
    final match = RegExp(
      r'^(?:\[([^\]]+)\]|([^:]+))(?::([0-9]+))?$',
    ).firstMatch(raw);
    final host = match?[1] ?? match?[2] ?? raw;
    final port =
        int.tryParse(access.remotePort) ?? int.tryParse(match?[3] ?? '') ?? 0;
    return _RemoteHost(
      host,
      port > 0 && port <= 65535
          ? '$port'
          : windows
          ? '3389'
          : '22',
    );
  }

  void _downloadRdpFile(String host, String port, String username) {
    final content = [
      'full address:s:$host:$port',
      'username:s:$username',
      'prompt for credentials:i:1',
    ].join('\r\n');
    _downloadTextFile('connection.rdp', content, 'application/rdp');
  }

  void _downloadSshFile(
    String host,
    String port,
    String username,
    String password,
  ) {
    final content = [
      '@echo off',
      'ssh $username@$host -p $port',
      'plink -ssh $username@$host -P $port -pw $password',
      'pause',
    ].join('\r\n');
    _downloadTextFile('connection.bat', content, 'application/bat');
  }

  void _downloadTextFile(String filename, String content, String mimeType) {
    downloadTextFile(filename, content, mimeType);
  }

  Future<void> _showConflictDialog(
    BuildContext context, {
    required String title,
    required String message,
    int? orderId,
  }) async {
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => ConsoleDialog(
        title: title,
        cancel: '我知道了',
        confirm: orderId != null ? '去订单详情' : '去订单列表',
        onSubmit: () => Navigator.pop(ctx, true),
        children: [Text(message)],
      ),
    );
    if (go == true && context.mounted)
      context.go(
        orderId == null ? '/console/orders' : '/console/orders/$orderId',
      );
  }
}

class _SpecInfo {
  final int cpu;
  final int memoryGb;
  final int diskGb;
  final int bandwidthMbps;

  const _SpecInfo({
    required this.cpu,
    required this.memoryGb,
    required this.diskGb,
    required this.bandwidthMbps,
  });
}

class _AccessInfo {
  final String remoteIp;
  final String remotePort;
  final String osPassword;
  final String panelPassword;
  final String vncPassword;

  const _AccessInfo({
    required this.remoteIp,
    required this.remotePort,
    required this.osPassword,
    required this.panelPassword,
    required this.vncPassword,
  });
}

class _RemoteHost {
  final String host;
  final String port;
  const _RemoteHost(this.host, this.port);
}
