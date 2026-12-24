import '../../widgets/common/console_header.dart';
import '../../widgets/common/desk.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'create_ticket_dialog.dart';

import '../../../core/utils/console_filters.dart';
import '../../../core/utils/date_formatter.dart';
import '../../providers/refresh_provider.dart';
import '../../providers/ticket_provider.dart';
import '../../providers/vps_provider.dart';
import '../../widgets/common/console_record.dart';
import '../../widgets/common/pagination_bar.dart';
import '../../widgets/common/status_tag.dart';

/// 工单列表页面
class TicketsListPage extends ConsumerStatefulWidget {
  final String initialStatus;
  final bool create;
  const TicketsListPage({
    super.key,
    this.initialStatus = '',
    this.create = false,
  });

  @override
  ConsumerState<TicketsListPage> createState() => _TicketsListPageState();
}

class _TicketsListPageState extends ConsumerState<TicketsListPage> {
  ProviderSubscription<RefreshEvent?>? _refreshSub;
  static const _tabs = {
    '': '全部工单',
    'open': '已提交',
    'active': '未结工单',
    'waiting_user': '待我回复',
    'waiting_admin': '待客服回复',
    'closed': '已关闭',
  };
  late String _status = _tabs.containsKey(widget.initialStatus)
      ? widget.initialStatus
      : '';
  int _page = 1;
  int _pageSize = 10;
  @override
  void initState() {
    super.initState();
    if (widget.create) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showCreateTicketDialog(context, ref);
      });
    }
    Future.microtask(() {
      if (mounted) {
        _fetch();
        ref.read(vpsListProvider.notifier).fetch();
      }
    });
    _refreshSub = ref.listenManual<RefreshEvent?>(pageRefreshProvider, (
      _,
      next,
    ) {
      if (next?.route == '/console/tickets') {
        _fetch();
      }
    });
  }

  @override
  void dispose() {
    _keyword.dispose();
    _refreshSub?.close();
    super.dispose();
  }

  final _keyword = TextEditingController();
  bool _expanded = false;
  DateTimeRange? _dates;
  int _days = 0;

  Future<void> _fetch() => ref.read(ticketListProvider.notifier).refresh();

  void _reset() {
    _keyword.clear();
    setState(() {
      _days = 0;
      _dates = null;
      _status = '';
      _page = 1;
    });
  }

  String _state(Map<String, dynamic> t) =>
      (t['status'] ?? t['Status'] ?? '').toString();
  String _resources(Map<String, dynamic> t) {
    final list = t['resources'];
    if (list is List && list.isNotEmpty) {
      return list.map((r) => r['resource_name'] ?? r['resource_id']).join('、');
    }
    return (t['resource_count'] ?? 0) == 0 ? '—' : "${t['resource_count']} 个实例";
  }

  bool _match(Map<String, dynamic> t) {
    if (_status == 'active'
        ? !isActiveTicket(t)
        : _status.isNotEmpty && _state(t) != _status) {
      return false;
    }
    final date = DateTime.tryParse(
      '${t['created_at'] ?? t['CreatedAt']}',
    )?.toLocal();
    if (_dates case final d?) {
      if (date == null ||
          date.isBefore(d.start) ||
          DateUtils.dateOnly(date).isAfter(d.end)) {
        return false;
      }
    }
    final query = _keyword.text.trim().toLowerCase();
    return query.isEmpty ||
        "#${t['id'] ?? t['ID']} ${t['subject'] ?? t['Subject']} ${_resources(t)}"
            .toLowerCase()
            .contains(query);
  }

  Future<void> _selectDates() async {
    final dates = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
      initialDateRange: _dates,
    );
    if (mounted && dates != null) {
      setState(() {
        _dates = dates;
        _page = 1;
        _days = -1;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(ticketListProvider);
    final filtered = state.items.where(_match).toList();
    final page = filtered.isEmpty
        ? 1
        : _page.clamp(1, (filtered.length / _pageSize).ceil());
    final visible = filtered
        .skip((page - 1) * _pageSize)
        .take(_pageSize)
        .toList();
    if (!state.loading && state.error == null) {
      ref
          .read(ticketListProvider.notifier)
          .loadResources(_keyword.text.trim().isEmpty ? visible : state.items);
    }
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _fetch,
        child: DeskList(
          header: const ConsoleHeader('我的工单'),
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(12),
          children: [
            Card(
              child: Row(
                children: [
                  for (final entry in _tabs.entries.where(
                    (e) => e.key != 'active',
                  ))
                    Expanded(
                      child: InkWell(
                        onTap: () => setState(() {
                          _status = entry.key;
                          _page = 1;
                        }),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          decoration: BoxDecoration(
                            border: Border(
                              bottom: BorderSide(
                                width: 2,
                                color: entry.key == _status
                                    ? colors.primary
                                    : Colors.transparent,
                              ),
                            ),
                          ),
                          child: Column(
                            children: [
                              Text(
                                state.loading || state.error != null
                                    ? '—'
                                    : state.items
                                          .where(
                                            (t) =>
                                                entry.key.isEmpty ||
                                                entry.key == _state(t),
                                          )
                                          .length
                                          .toString(),
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w600,
                                  color: entry.key == _status
                                      ? colors.primary
                                      : null,
                                ),
                              ),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  entry.value,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: entry.key == _status
                                        ? colors.primary
                                        : colors.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(15),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: _keyword,
                      onChanged: (_) => setState(() => _page = 1),
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search, size: 20),
                        hintText: '工单号、标题或关联实例',
                        hintStyle: TextStyle(fontSize: 14),
                      ),
                    ),
                    const SizedBox(height: 9),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              visualDensity: VisualDensity.standard,
                            ),
                            onPressed: () =>
                                _showCreateTicketDialog(context, ref),
                            icon: const Icon(Icons.add, size: 17),
                            label: const Text('提交工单'),
                          ),
                        ),
                        const SizedBox(width: 9),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            visualDensity: VisualDensity.standard,
                            foregroundColor: _dates == null && _status.isEmpty
                                ? colors.onSurfaceVariant
                                : colors.primary,
                          ),
                          onPressed: () =>
                              setState(() => _expanded = !_expanded),
                          icon: const Icon(Icons.filter_alt_outlined, size: 17),
                          label: Text(_expanded ? '收起' : '筛选'),
                        ),
                      ],
                    ),
                    if (_expanded) ...[
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final n in [1, 7, 30, 0])
                            ChoiceChip(
                              showCheckmark: false,
                              label: Text(
                                n == 1
                                    ? '今天'
                                    : n == 0
                                    ? '全部'
                                    : '近 $n 天',
                              ),
                              selected: _days == n,
                              onSelected: (_) {
                                final today = DateUtils.dateOnly(
                                  DateTime.now(),
                                );
                                setState(() {
                                  _days = n;
                                  _page = 1;
                                  _dates = n == 0
                                      ? null
                                      : DateTimeRange(
                                          start: DateUtils.addDaysToDate(
                                            today,
                                            1 - n,
                                          ),
                                          end: today,
                                        );
                                });
                              },
                            ),
                        ],
                      ),
                      OutlinedButton(
                        onPressed: _selectDates,
                        child: Text(
                          _dates == null
                              ? '选择起止日期'
                              : '${DateFormatter.format(_dates!.start, DateFormatter.formatDate)} 至 ${DateFormatter.format(_dates!.end, DateFormatter.formatDate)}',
                        ),
                      ),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButton<String>(
                              isExpanded: true,
                              value: _status,
                              items: [
                                for (final e in _tabs.entries)
                                  DropdownMenuItem(
                                    value: e.key,
                                    child: Text(e.value),
                                  ),
                              ],
                              onChanged: (value) => setState(() {
                                _status = value ?? '';
                                _page = 1;
                              }),
                            ),
                          ),
                          TextButton(
                            onPressed: _reset,
                            child: const Text('重置'),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 12),
                    if (state.loading)
                      const LinearProgressIndicator()
                    else if (state.error != null)
                      TextButton(
                        onPressed: _fetch,
                        child: const Text('获取工单失败，重试'),
                      )
                    else if (filtered.isEmpty)
                      TextButton(
                        onPressed: _reset,
                        child: const Text('没有匹配的工单　清空筛选'),
                      )
                    else
                      for (final t in visible) _record(t),
                    Row(
                      children: [
                        Text(
                          '共 ${filtered.length} 条记录',
                          style: TextStyle(
                            fontSize: 12,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        IconButton(
                          tooltip: '刷新',
                          onPressed: state.loading ? null : _fetch,
                          icon: const Icon(Icons.refresh, size: 18),
                        ),
                      ],
                    ),
                    PaginationBar(
                      currentPage: page,
                      pageSize: _pageSize,
                      totalItems: filtered.length,
                      onPageChanged: (n) => setState(() => _page = n),
                      onPageSizeChanged: (v) => setState(() {
                        _pageSize = v;
                        _page = 1;
                      }),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _record(Map<String, dynamic> t) {
    final id = t['id'] ?? t['ID'];
    void open() => context.go('/console/tickets/$id');
    final time =
        t['updated_at'] ?? t['UpdatedAt'] ?? t['created_at'] ?? t['CreatedAt'];
    return ConsoleRecord(
      open: open,
      title: Text(
        '${t['subject'] ?? t['Subject'] ?? ''}',
        style: TextStyle(
          color: Theme.of(context).colorScheme.onSurface,
          fontSize: 15,
        ),
      ),
      trailing: StatusTag.ticket(_state(t)),
      detail: Text('#$id'),
      extra: Text(_resources(t), maxLines: 2, overflow: TextOverflow.ellipsis),
      time:
          '更新于 ${DateFormatter.formatIso(time?.toString(), 'yyyy-MM-dd HH:mm')}',
      actions: RecordAction('查看详情', open),
    );
  }

  Future<void> _showCreateTicketDialog(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final params = GoRouterState.of(context).uri.queryParameters;
    final id = await showDialog<int>(
      context: context,
      barrierDismissible: false,
      builder: (_) => CreateTicketDialog(
        initialInstance: int.tryParse(params['vps'] ?? ''),
      ),
    );
    if (!context.mounted) return;
    if (id != null && id > 0) {
      context.go('/console/tickets/$id');
      return;
    }
    if (widget.create) {
      context.go('/console/tickets');
      return;
    }
    if (id != null) {
      _reset();
      _fetch();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('工单已提交')));
    }
  }
}
