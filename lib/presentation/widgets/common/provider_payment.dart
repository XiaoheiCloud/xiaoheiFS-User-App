import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'console_dialog.dart';

Uri? paymentTarget(dynamic value) {
  if (value is! String || RegExp(r'[\s\\]').hasMatch(value)) return null;
  final uri = Uri.tryParse(value);
  if (uri == null || uri.userInfo.isNotEmpty || uri.host.isEmpty) return null;
  if (uri.scheme == 'https' ||
      RegExp(
        r'^(?:weixin://(?:wxpay/bizpayurl|dl/business|wap/pay)|alipays?://platformapi/startapp)/?\?',
        caseSensitive: false,
      ).hasMatch(value))
    return uri;
  return null;
}

Future<void> showProviderPayment(
  BuildContext context,
  Map result, {
  required String title,
}) async {
  final extra = result['extra'] is Map ? result['extra'] as Map : const {};
  final qr = extra['qr_code'] ?? extra['code_url'];
  final kind =
      extra['pay_kind'] ??
      extra['pay_type'] ??
      (qr == null ? 'redirect' : 'qr');
  final code = kind == 'qr' || kind == 'qrcode';
  final url =
      result['pay_url'] ??
      extra['pay_url'] ??
      result['payUrl'] ??
      result['url'];
  final uri = paymentTarget(
    code
        ? qr ?? url
        : kind == 'urlscheme'
        ? extra['urlscheme'] ?? result['urlscheme'] ?? url
        : url,
  );
  if (uri == null ||
      !['qr', 'qrcode', 'urlscheme', 'redirect'].contains(kind) ||
      (kind == 'redirect' && uri.scheme != 'https')) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          kind == 'jsapi' ? '请在微信内打开网页完成支付' : '未获取到受支持的支付信息，请从订单查看状态，勿重复提交',
        ),
      ),
    );
    return;
  }
  await showDialog<void>(
    context: context,
    builder: (ctx) => ConsoleDialog(
      title: title,
      cancel: '关闭',
      confirm: code ? '刷新订单' : '打开支付页面',
      onSubmit: () async {
        if (code) {
          Navigator.pop(ctx);
          return;
        }
        try {
          if (await launchUrl(uri, mode: LaunchMode.externalApplication))
            return;
        } catch (_) {}
        if (ctx.mounted)
          ScaffoldMessenger.of(
            ctx,
          ).showSnackBar(const SnackBar(content: Text('无法打开支付应用，请复制链接')));
      },
      children: [
        DialogNote(code ? '请使用支付应用扫描二维码，完成后刷新订单。' : '将打开支付渠道，请核对金额和收款方。'),
        const SizedBox(height: 16),
        if (code)
          Center(
            child: QrImageView(
              data: uri.toString(),
              size: 204,
              backgroundColor: Colors.white,
            ),
          )
        else
          Text(uri.host, textAlign: TextAlign.center),
        TextButton.icon(
          icon: const Icon(Icons.copy, size: 16),
          label: const Text('复制支付链接'),
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: uri.toString()));
            if (ctx.mounted)
              ScaffoldMessenger.of(
                ctx,
              ).showSnackBar(const SnackBar(content: Text('支付链接已复制')));
          },
        ),
      ],
    ),
  );
}
