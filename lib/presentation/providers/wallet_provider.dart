import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/map_utils.dart';
import '../../data/repositories/wallet_repository.dart';

class WalletState {
  final bool loading;
  final int totalTransactions;
  final Map<String, dynamic>? wallet;
  final List<Map<String, dynamic>> orders;
  final List<Map<String, dynamic>> transactions;
  final String? error;

  const WalletState({
    this.loading = false,
    this.totalTransactions = 0,
    this.wallet,
    this.orders = const [],
    this.transactions = const [],
    this.error,
  });

  double? get monthExpense {
    if (error != null || loading) return null;
    final now = DateTime.now();
    final start = DateTime(now.year, now.month);
    var cents = 0;
    for (final tx in transactions) {
      final date = DateTime.tryParse('${tx['created_at']}');
      final amount = double.tryParse('${tx['amount']}');
      if (date != null &&
          !date.isBefore(start) &&
          tx['ref_type'] == 'order' &&
          amount != null &&
          amount < 0) {
        cents += (-amount * 100).round();
      }
    }
    return cents / 100;
  }
}

final walletRepositoryProvider = Provider<WalletRepository>((ref) {
  return WalletRepository();
});

final walletProvider =
    StateNotifierProvider.autoDispose<WalletNotifier, WalletState>((ref) {
      return WalletNotifier(ref.read(walletRepositoryProvider));
    });

class WalletNotifier extends StateNotifier<WalletState> {
  WalletNotifier(this._repo) : super(const WalletState()) {
    refresh();
  }

  final WalletRepository _repo;

  // The ledger is newest first. Fetch the current month for the expense
  // summary, then load older entries only when the user requests them.
  Future<({List<Map<String, dynamic>> items, int total})> _ledger({
    int offset = 0,
  }) async {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month);
    final rows = <Map<String, dynamic>>[];
    int total = 0;
    while (mounted) {
      final page = await _repo.listWalletTransactions(
        limit: 100,
        offset: offset + rows.length,
      );
      final items = page['items'] as List? ?? [];
      if (items.isEmpty) break;
      rows.addAll(items.map(ensureMap));
      total = int.tryParse('${page['total']}') ?? offset + rows.length;
      final last = DateTime.tryParse('${rows.last['created_at']}');
      if (offset > 0 ||
          rows.length >= total ||
          last == null ||
          last.isBefore(start)) {
        break;
      }
    }
    return (items: rows, total: total);
  }

  Future<List<Map<String, dynamic>>> _orders() async {
    final rows = <Map<String, dynamic>>[];
    while (mounted) {
      final page = await _repo.listWalletOrders(
        limit: 100,
        offset: rows.length,
      );
      final items = page['items'] as List? ?? [];
      if (items.isEmpty) break;
      rows.addAll(items.map(ensureMap));
      if (rows.length >= (int.tryParse('${page['total']}') ?? rows.length)) {
        break;
      }
    }
    return rows;
  }

  Future<void> loadOlder() async {
    if (state.loading) return;
    final current = state;
    state = WalletState(
      loading: true,
      wallet: current.wallet,
      orders: current.orders,
      transactions: current.transactions,
    );
    try {
      final page = await _ledger(offset: current.transactions.length);
      if (mounted) {
        state = WalletState(
          wallet: current.wallet,
          orders: current.orders,
          transactions: [...current.transactions, ...page.items],
          totalTransactions: page.total,
        );
      }
    } catch (e) {
      if (mounted) {
        state = WalletState(
          wallet: current.wallet,
          orders: current.orders,
          transactions: current.transactions,
          totalTransactions: current.totalTransactions,
          error: e.toString(),
        );
      }
    }
  }

  Future<void> refresh() async {
    if (!mounted || state.loading) return;
    state = WalletState(
      loading: true,
      wallet: state.wallet,
      orders: state.orders,
      transactions: state.transactions,
    );
    Map<String, dynamic>? wallet;
    List<Map<String, dynamic>> orders = [], transactions = [];
    int total = 0;
    String? error;
    try {
      await Future.wait([
        _repo.getWallet().then((v) {
          wallet = v;
        }),
        _orders().then((v) {
          orders = v;
        }),
        _ledger().then((page) {
          transactions = page.items;
          total = page.total;
        }),
      ]);
    } catch (e) {
      error = e.toString();
    }
    if (mounted) {
      state = WalletState(
        wallet: wallet ?? state.wallet,
        orders: orders,
        transactions: transactions,
        totalTransactions: total,
        error: error,
      );
    }
  }

  Future<void> recharge(Map<String, dynamic> payload) async {
    await _repo.createRecharge(payload);
  }

  Future<void> withdraw(Map<String, dynamic> payload) async {
    await _repo.createWithdraw(payload);
  }
}
