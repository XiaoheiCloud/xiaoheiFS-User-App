import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';

/// 状态标签组件
class StatusTag extends StatelessWidget {
  final String text;
  final Color? backgroundColor;
  final Color? textColor;

  const StatusTag({
    super.key,
    required this.text,
    this.backgroundColor,
    this.textColor,
  });

  /// VPS 状态标签
  factory StatusTag.vps(String? status) {
    Color bgColor;
    Color textColor;

    switch (status?.toLowerCase()) {
      case 'running':
        bgColor = AppColors.vpsRunning.withValues(alpha: 0.1);
        textColor = AppColors.vpsRunning;
        break;
      case 'stopped':
        bgColor = AppColors.vpsStopped.withValues(alpha: 0.1);
        textColor = AppColors.vpsStopped;
        break;
      case 'pending':
      case 'provisioning':
      case 'reinstalling':
      case 'deleting':
        bgColor = AppColors.vpsPending.withValues(alpha: 0.1);
        textColor = AppColors.vpsPending;
        break;
      case 'reinstall_failed':
      case 'failed':
      case 'error':
        bgColor = AppColors.danger.withValues(alpha: 0.1);
        textColor = AppColors.danger;
        break;
      case 'locked':
        bgColor = AppColors.warning.withValues(alpha: 0.1);
        textColor = AppColors.warning;
        break;
      case 'suspended':
        bgColor = AppColors.vpsSuspended.withValues(alpha: 0.1);
        textColor = AppColors.vpsSuspended;
        break;
      default:
        bgColor = AppColors.gray200;
        textColor = AppColors.gray600;
    }

    return StatusTag(
      text: _getVpsStatusText(status),
      backgroundColor: bgColor,
      textColor: textColor,
    );
  }

  /// 订单状态标签
  factory StatusTag.order(String? status) {
    Color bgColor;
    Color textColor;

    switch (status?.toLowerCase()) {
      case 'pending_payment':
        bgColor = AppColors.orderPending.withValues(alpha: 0.1);
        textColor = AppColors.orderPending;
        break;
      case 'provisioning':
        bgColor = AppColors.orderPending.withValues(alpha: 0.1);
        textColor = AppColors.orderPending;
        break;
      case 'approved':
      case 'active':
        bgColor = AppColors.orderPaid.withValues(alpha: 0.1);
        textColor = AppColors.orderPaid;
        break;
      case 'pending_review':
        bgColor = AppColors.orderPending.withValues(alpha: 0.1);
        textColor = AppColors.orderPending;
        break;
      case 'pending':
        bgColor = AppColors.orderPending.withValues(alpha: 0.1);
        textColor = AppColors.orderPending;
        break;
      case 'failed':
        bgColor = AppColors.danger.withValues(alpha: 0.1);
        textColor = AppColors.danger;
        break;
      case 'paid':
        bgColor = AppColors.orderPaid.withValues(alpha: 0.1);
        textColor = AppColors.orderPaid;
        break;
      case 'cancelled':
      case 'canceled':
        bgColor = AppColors.orderCancelled.withValues(alpha: 0.1);
        textColor = AppColors.orderCancelled;
        break;
      case 'refunded':
        bgColor = AppColors.orderRefunded.withValues(alpha: 0.1);
        textColor = AppColors.orderRefunded;
        break;
      case 'completed':
        bgColor = AppColors.orderCompleted.withValues(alpha: 0.1);
        textColor = AppColors.orderCompleted;
        break;
      default:
        bgColor = AppColors.gray200;
        textColor = AppColors.gray600;
    }

    return StatusTag(
      text: _getOrderStatusText(status),
      backgroundColor: bgColor,
      textColor: textColor,
    );
  }

  factory StatusTag.ticket(String status) {
    final (title, color) = switch (status) {
      "open" => ("已提交", AppColors.primary),
      "waiting_user" => ("待我回复", AppColors.warning),
      "waiting_admin" => ("待客服回复", AppColors.success),
      "closed" => ("已关闭", AppColors.gray500),
      _ => ("待处理", AppColors.gray500),
    };
    return StatusTag(
      text: title,
      textColor: color,
      backgroundColor: color.withValues(alpha: .09),
    );
  }

  static String _getVpsStatusText(String? status) {
    switch (status?.toLowerCase()) {
      case 'running':
        return '运行中';
      case 'stopped':
        return '已关机';
      case 'pending':
      case 'provisioning':
        return '创建中';
      case 'reinstalling':
        return '重装中';
      case 'reinstall_failed':
        return '重装失败';
      case 'locked':
        return '已锁定';
      case 'deleting':
        return '删除中';
      case 'failed':
      case 'error':
        return '异常';
      case 'suspended':
        return '暂停';
      default:
        return status ?? '未知';
    }
  }

  static String _getOrderStatusText(String? status) {
    switch (status?.toLowerCase()) {
      case 'pending_payment':
        return '待支付';
      case 'provisioning':
        return '开通中';
      case 'active':
        return '已完成';
      case 'draft':
        return '草稿';
      case 'rejected':
        return '已驳回';
      case 'approved':
        return '已通过';
      case 'pending_review':
        return '待审核';
      case 'pending':
        return '待处理';
      case 'failed':
        return '失败';
      case 'paid':
        return '已支付';
      case 'cancelled':
      case 'canceled':
        return '已取消';
      case 'refunded':
        return '已退款';
      case 'completed':
        return '已完成';
      default:
        return status ?? '未知';
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isLight = cs.brightness == Brightness.light;
    final color =
        textColor ?? (isLight ? cs.onSurfaceVariant : AppColors.gray300);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(shape: BoxShape.circle, color: color),
        ),
        const SizedBox(width: 5),
        Flexible(
          child: Text(text, style: TextStyle(color: color, fontSize: 13)),
        ),
      ],
    );
  }
}
