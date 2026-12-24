import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/input_limits.dart';
import '../../providers/wallet_provider.dart';
import '../../widgets/common/console_dialog.dart';

typedef WalletResult = ({Map? payment, String message});

class WalletDialog extends ConsumerStatefulWidget {
  const WalletDialog({
    super.key,
    this.initialAmount = '',
    this.withdraw = false,
    this.resume,
    this.balance,
  });
  final String initialAmount;
  final bool withdraw;
  final Map<String, dynamic>? resume;
  final double? balance;
  @override
  ConsumerState<WalletDialog> createState() => _WalletDialogState();
}

class _WalletDialogState extends ConsumerState<WalletDialog> {
  late String raw = widget.initialAmount;
  late String method = widget.resume?['meta']?['payment_method'] ?? 'approval';
  String note = '', openid = '';
  String? error;
  bool busy = false, loading = false;
  Map<String, String> methods = {'approval': '人工审核'};
  bool get needsId => method.split('.').last == 'wechat_jsapi';
  double? get amount => RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(raw.trim())
      ? double.tryParse(raw)
      : null;
  @override
  void initState() {
    super.initState();
    if (!widget.withdraw && widget.resume == null) loadMethods();
  }

  Future<void> loadMethods() async {
    loading = true;
    try {
      final list = await ref.read(walletRepositoryProvider).rechargeMethods();
      methods = {...methods, ...list};
    } catch (_) {
      /* Manual approval remains available, as on the web. */
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> submit() async {
    if (busy || loading) return;
    final value = amount;
    if (widget.resume == null &&
        (value == null || !value.isFinite || value < .01)) {
      setState(() => error = '请输入至少 0.01 元，最多保留两位小数');
      return;
    }
    if (widget.withdraw &&
        (widget.balance == null || value! > widget.balance!)) {
      setState(() => error = '提现金额不能超过可用余额');
      return;
    }
    if (needsId && openid.trim().isEmpty) {
      setState(() => error = '请输入微信 OpenID');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    final repo = ref.read(walletRepositoryProvider);
    final extra = <String, String>{if (needsId) 'openid': openid.trim()};
    try {
      final response = widget.resume != null
          ? await repo.payOrder(widget.resume!['id'], method, extra)
          : widget.withdraw
          ? await repo.createWithdraw({
              'amount': value,
              'note': note.trim(),
              'meta': {'channel': 'manual'},
            })
          : await repo.createRecharge({
              'method': method,
              'amount': value,
              'note': note.trim(),
              'meta': <String, dynamic>{},
              'extra': extra,
            });
      if (!mounted) return;
      final payment = response['payment'];
      final message = widget.withdraw
          ? '提现订单已提交'
          : method == 'approval'
          ? '充值订单已创建'
          : payment == null
          ? '请从钱包订单继续支付，勿重复充值'
          : '';
      Navigator.pop<WalletResult>(context, (
        payment: payment is Map ? payment : null,
        message: message,
      ));
    } catch (e) {
      if (!mounted) return;
      final data = e is DioException ? e.response?.data : null;
      if (data is Map && data['order'] is Map && data['order']['id'] != null) {
        Navigator.pop<WalletResult>(context, (
          payment: null,
          message: "充值单 #${data['order']['id']} 已创建，请核对状态，勿重复充值。",
        ));
        return;
      }
      setState(() {
        busy = false;
        error = data is Map
            ? '${data["error"] ?? data["message"] ?? "提交失败"}'
            : '提交失败，请检查网络与订单状态';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final withdraw = widget.withdraw;
    final resume = widget.resume != null;
    final label = withdraw ? '提现' : '充值';
    return ConsoleDialog(
      title: resume
          ? '继续支付'
          : withdraw
          ? '申请提现'
          : '账户充值',
      busy: busy,
      error: error,
      confirm: resume ? '继续支付' : '确认$label',
      onSubmit: loading ? null : submit,
      children: [
        DialogNote(
          withdraw
              ? '可用余额　¥ ${widget.balance?.toStringAsFixed(2) ?? "—"}\n申请将由管理员人工审核。'
              : method == 'approval'
              ? '充值将在审核通过后到账'
              : '提交后请按支付渠道提示完成付款',
        ),
        const SizedBox(height: 16),
        if (!withdraw && !resume) ...[
          const FieldTitle('支付方式'),
          if (loading)
            const LinearProgressIndicator()
          else
            DropdownButtonFormField<String>(
              initialValue: method,
              isExpanded: true,
              items: [
                for (final e in methods.entries)
                  DropdownMenuItem(value: e.key, child: Text(e.value)),
              ],
              onChanged: (v) => setState(() {
                method = v ?? 'approval';
                openid = '';
                error = null;
              }),
            ),
          const SizedBox(height: 14),
        ],
        if (needsId) ...[
          const FieldTitle('微信 OpenID'),
          TextField(
            key: ValueKey(method),
            maxLength: 128,
            onChanged: (v) => openid = v,
            decoration: const InputDecoration(hintText: '输入该公众号下的微信 OpenID'),
          ),
        ],
        if (!resume) ...[
          FieldTitle(
            '$label金额${amount == null || !amount!.isFinite ? '' : '　¥ ${amount!.toStringAsFixed(2)}'}',
          ),
          TextFormField(
            initialValue: raw,
            onChanged: (v) => setState(() => raw = v),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              suffixText: '元',
              hintText: '请输入金额',
            ),
          ),
          const SizedBox(height: 14),
          const FieldTitle('备注（选填）'),
          TextField(
            maxLength: InputLimits.paymentNote,
            maxLines: 2,
            onChanged: (v) => note = v,
            decoration: const InputDecoration(hintText: '请填写备注'),
          ),
        ] else
          Text("钱包订单 #${widget.resume!['id']}　¥ ${widget.resume!['amount']}"),
      ],
    );
  }
}
