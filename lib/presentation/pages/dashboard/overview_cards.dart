import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_colors.dart';
import '../../providers/dashboard_provider.dart';
import '../../widgets/common/console_panel.dart';

class AccountOverview extends StatefulWidget {
  const AccountOverview({
    super.key,
    required this.metrics,
    required this.activeTickets,
    required this.onRecharge,
  });
  final DashboardMetrics metrics;
  final int? activeTickets;
  final VoidCallback onRecharge;
  @override
  State<AccountOverview> createState() => _AccountOverviewState();
}

class _AccountOverviewState extends State<AccountOverview> {
  bool hidden = false;
  @override
  Widget build(BuildContext context) {
    final m = widget.metrics;
    final unit = m.currency == 'CNY' ? '元' : m.currency;
    Widget figure(double n) => FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(
        hidden ? '****' : n.toStringAsFixed(2),
        style: const TextStyle(
          fontSize: 21,
          height: 1.28,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
    Widget task(String label, int? count, String route) => Flexible(
      child: InkWell(
        onTap: () => context.go('/console/$route'),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 36),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text.rich(
              TextSpan(
                text: '$label  ',
                style: const TextStyle(fontSize: 12),
                children: [
                  TextSpan(
                    text: count?.toString() ?? '—',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return AccountSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Expanded(
                child: Text(
                  '账户概览',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
              ),
              ConsoleLink('费用中心', '/console/billing', inverse: true),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 135,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    InkWell(
                      onTap: () => setState(() => hidden = !hidden),
                      child: Row(
                        children: [
                          Flexible(child: Text('可用余额（$unit）')),
                          SizedBox(
                            height: 32,
                            width: 24,
                            child: Icon(
                              hidden
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined,
                              color: Colors.white,
                              size: 16,
                              semanticLabel: hidden ? '显示金额' : '隐藏金额',
                            ),
                          ),
                        ],
                      ),
                    ),
                    Row(
                      children: [
                        Flexible(child: figure(m.balance)),
                        const SizedBox(width: 6),
                        TextButton(
                          style: TextButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: AppColors.primary,
                            minimumSize: const Size(52, 32),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          onPressed: widget.onRecharge,
                          child: const Text(
                            '充值',
                            style: TextStyle(fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 100,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 32),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text('近 30 天消费（$unit）'),
                      ),
                    ),
                    figure(m.spend30d),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 15),
          const Divider(color: Color(0x44ffffff)),
          const SizedBox(height: 11),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              task('待支付订单', m.pendingPayment, 'orders?status=pending_payment'),
              task('即将到期', m.expiring, 'vps?status=expiring'),
              task('未结工单', widget.activeTickets, 'tickets?status=active'),
            ],
          ),
        ],
      ),
    );
  }
}

class CommonServices extends StatelessWidget {
  const CommonServices({super.key});
  static const items = [
    ('vps', '云服务器'),
    ('orders', '订单管理'),
    ('billing', '费用中心'),
    ('tickets', '我的工单'),
    ('api-keys', 'API 密钥'),
    ('cart', '购物车'),
  ];
  @override
  Widget build(BuildContext context) => ConsolePanel(
    title: '常用服务',
    action: const ConsoleLink('全部产品', '/console/buy'),
    child: Column(
      children: [
        for (int row = 0; row < 2; row++) ...[
          if (row == 1) const SizedBox(height: 16),
          Row(
            children: [
              for (final (id, label) in items.skip(row * 3).take(3))
                Expanded(
                  child: InkWell(
                    onTap: () => context.go('/console/$id'),
                    child: Column(
                      children: [
                        Image.asset(
                          'assets/console/$id.webp',
                          width: 36,
                          height: 36,
                          excludeFromSemantics: true,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          label,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 14, height: 1.5),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ],
      ],
    ),
  );
}
