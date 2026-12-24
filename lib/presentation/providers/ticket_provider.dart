import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/console_filters.dart';
import '../../core/utils/map_utils.dart';
import '../../data/repositories/ticket_repository.dart';

class TicketListState {
  final bool loading;
  final List<Map<String, dynamic>> items;
  final int total;
  final String? error;

  const TicketListState({
    this.loading = false,
    this.items = const [],
    this.total = 0,
    this.error,
  });

  TicketListState copyWith({
    bool? loading,
    List<Map<String, dynamic>>? items,
    int? total,
    String? error,
  }) {
    return TicketListState(
      loading: loading ?? this.loading,
      items: items ?? this.items,
      total: total ?? this.total,
      error: error,
    );
  }
}

class TicketDetailState {
  final bool loading;
  final Map<String, dynamic>? ticket;
  final List<Map<String, dynamic>> messages;
  final List<Map<String, dynamic>> resources;
  final String? error;

  const TicketDetailState({
    this.loading = false,
    this.ticket,
    this.messages = const [],
    this.resources = const [],
    this.error,
  });

  TicketDetailState copyWith({
    bool? loading,
    Map<String, dynamic>? ticket,
    List<Map<String, dynamic>>? messages,
    List<Map<String, dynamic>>? resources,
    String? error,
  }) {
    return TicketDetailState(
      loading: loading ?? this.loading,
      ticket: ticket ?? this.ticket,
      messages: messages ?? this.messages,
      resources: resources ?? this.resources,
      error: error,
    );
  }
}

final ticketRepositoryProvider = Provider<TicketRepository>((ref) {
  return TicketRepository();
});

final ticketListProvider =
    StateNotifierProvider.autoDispose<TicketListNotifier, TicketListState>((
      ref,
    ) {
      return TicketListNotifier(ref.read(ticketRepositoryProvider));
    });

final ticketDetailProvider =
    StateNotifierProvider<TicketDetailNotifier, TicketDetailState>((ref) {
      return TicketDetailNotifier(ref.read(ticketRepositoryProvider));
    });

class TicketListNotifier extends StateNotifier<TicketListState> {
  TicketListNotifier(this._repo) : super(const TicketListState());
  final TicketRepository _repo;
  int _request = 0;
  // Counts, date ranges and keyword filters all need the complete result.
  Future<void> refresh() async {
    _requested.clear();
    final request = ++_request;
    state = state.copyWith(loading: true);
    final rows = <Map<String, dynamic>>[];
    try {
      while (mounted && request == _request) {
        final result = await _repo.listTickets(limit: 100, offset: rows.length);
        final items = result['items'] as List? ?? [];
        if (items.isEmpty) break;
        rows.addAll(items.map(ensureMap));
        if (rows.length >=
            (int.tryParse('${result['total']}') ?? rows.length)) {
          break;
        }
      }
      if (mounted && request == _request) {
        state = TicketListState(items: rows, total: rows.length);
      }
    } catch (e) {
      if (mounted && request == _request) {
        state = TicketListState(error: e.toString());
      }
    }
  }

  // List responses only include a count. Resolve names in small batches
  // for visible tickets, or for the whole result during a keyword search.
  final _requested = <int>{};
  Future<void> loadResources(List<Map<String, dynamic>> tickets) async {
    final request = _request;
    final ids = <int>[];
    for (final t in tickets) {
      final id = int.tryParse('${t['id'] ?? t['ID']}');
      if (id != null &&
          t['resources'] == null &&
          (int.tryParse('${t['resource_count']}') ?? 0) > 0 &&
          _requested.add(id)) {
        ids.add(id);
      }
    }
    for (int i = 0; i < ids.length; i += 4) {
      if (!mounted || request != _request) return;
      final details = <int, List>{};
      await Future.wait(
        ids.skip(i).take(4).map((id) async {
          try {
            final result = await _repo.getDetail(id);
            details[id] = result['resources'] as List? ?? [];
          } catch (_) {
            // Keep the count when details are unavailable. Refresh retries.
          }
        }),
      );
      if (!mounted || request != _request) return;
      state = state.copyWith(
        items: state.items.map((t) {
          final resources = details[int.tryParse('${t['id'] ?? t['ID']}')];
          return resources == null
              ? t
              : <String, dynamic>{...t, 'resources': resources};
        }).toList(),
      );
    }
  }

  Future<int?> createTicket({
    required String subject,
    required String content,
    List<int>? resourceIds,
    List<Map<String, dynamic>>? resources,
  }) async {
    final payload = {
      'subject': subject,
      'content': content,
      if (resources != null && resources.isNotEmpty) 'resources': resources,
    };
    if (resources == null && resourceIds != null && resourceIds.isNotEmpty) {
      payload['resources'] = resourceIds
          .map((id) => {'resource_type': 'vps', 'resource_id': id})
          .toList();
    }
    final result = await _repo.createTicket(payload);
    final ticket = result['ticket'] ?? result;
    return int.tryParse('${ticket['id'] ?? ticket['ID']}');
  }
}

class TicketDetailNotifier extends StateNotifier<TicketDetailState> {
  TicketDetailNotifier(this._repo) : super(const TicketDetailState());
  final TicketRepository _repo;

  Future<void> fetchDetail(int id, {bool showLoading = true}) async {
    if (showLoading) {
      state = state.copyWith(loading: true, error: null);
    }
    try {
      final payload = await _repo.getDetail(id);
      final ticket = ensureMap(payload['ticket'] ?? payload);
      final messages = payload['messages'] is List
          ? (payload['messages'] as List).map((e) => ensureMap(e)).toList()
          : <Map<String, dynamic>>[];
      final resources = payload['resources'] is List
          ? (payload['resources'] as List).map((e) => ensureMap(e)).toList()
          : <Map<String, dynamic>>[];
      state = state.copyWith(
        loading: false,
        ticket: ticket,
        messages: messages,
        resources: resources,
      );
    } catch (e) {
      state = state.copyWith(loading: false, error: e.toString());
    }
  }

  Future<void> addMessage(int id, String content) async {
    await _repo.addMessage(id, {'content': content});
    await fetchDetail(id, showLoading: false);
  }

  Future<void> closeTicket(int id) async {
    await _repo.closeTicket(id);
    await fetchDetail(id, showLoading: false);
  }
}

// Fetch the same recent page as the web console, independent of the list's
// current filter. Use the server totals for accounts with older tickets.
final ticketSummaryProvider = FutureProvider.autoDispose((ref) async {
  final repo = ref.watch(ticketRepositoryProvider);
  final page = await repo.listTickets(limit: 100, offset: 0);
  final items = (page['items'] as List? ?? []).map(ensureMap).toList();
  final total = int.tryParse('${page['total']}') ?? items.length;
  var active = items.where(isActiveTicket).length;
  if (total > items.length) {
    final closed = await repo.listTickets(
      status: 'closed',
      limit: 1,
      offset: 0,
    );
    active = (total - int.parse('${closed['total']}')).clamp(0, total);
  }
  DateTime updated(Map<String, dynamic> t) =>
      DateTime.tryParse('${t['updated_at'] ?? t['created_at']}') ??
      DateTime(1970);
  items.sort((a, b) => updated(b).compareTo(updated(a)));
  return (active: active, recent: items.take(3).toList());
});
