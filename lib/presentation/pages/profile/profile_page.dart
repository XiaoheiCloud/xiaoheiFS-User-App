import 'package:app_updater/app_updater.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/input_limits.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/avatar_url.dart';
import '../../../core/utils/date_formatter.dart';
import '../../providers/auth_provider.dart';
import '../../providers/wallet_provider.dart';
import '../../providers/realname_provider.dart';
import '../../providers/api_key_provider.dart';
import '../../widgets/common/console_header.dart';
import '../../widgets/common/console_panel.dart';
import '../../widgets/common/desk.dart';

final _contacts = FutureProvider.autoDispose(
  (ref) => ref.watch(authRepositoryProvider).getMySecurityContacts(),
);
final _twoFA = FutureProvider.autoDispose(
  (ref) => ref.watch(authRepositoryProvider).getTwoFAStatus(),
);
final _tier = FutureProvider.autoDispose(
  (ref) => ref.watch(authRepositoryProvider).getMyUserTier(),
);

class ProfilePage extends ConsumerWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).user;
    if (user == null) return const Center(child: Text('请先登录'));
    final tier = ref.watch(_tier);
    final group = tier.valueOrNull ?? {};
    final groupId = int.tryParse('${group['group_id']}') ?? 0;
    final groupName = '${group['group_name'] ?? ''}'.trim();
    final wallet = ref.watch(walletProvider).wallet;
    final balance = double.tryParse(
      '${wallet?['wallet']?['balance'] ?? wallet?['balance'] ?? user.balance}',
    );
    final auth = ref.watch(realnameProvider).data;
    final verified =
        auth?['verified'] == true ||
        auth?['verification']?['status'] == 'verified';
    final avatar = resolveUserAvatarUrl(
      baseUrl: ApiClient.instance.dio.options.baseUrl,
      qq: user.qq,
      avatar: user.avatar,
      avatarUrl: user.avatarUrl,
    );
    final cs = Theme.of(context).colorScheme;
    final contacts = ref.watch(_contacts).valueOrNull;
    final twoFA = ref.watch(_twoFA).valueOrNull?['enabled'] as bool?;
    final keys = ref.watch(apiKeyProvider);
    final name = user.username ?? '';
    Widget fact(
      String label,
      String value, {
      Color? color,
      String? route,
      Widget? action,
    }) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Text(label, style: TextStyle(color: cs.onSurfaceVariant)),
          const SizedBox(width: 10),
          Expanded(
            child: InkWell(
              onTap: route == null ? null : () => context.go(route),
              child: Text(
                value,
                textAlign: TextAlign.end,
                style: TextStyle(
                  color: color ?? (route == null ? cs.onSurface : cs.primary),
                ),
              ),
            ),
          ),
          ?action,
        ],
      ),
    );
    Widget contact(
      IconData icon,
      String label,
      String value,
      String action, {
      String route = '/console/profile/security',
    }) => InkWell(
      onTap: () => context.go(route),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          children: [
            ColoredBox(
              color: cs.primary.withValues(alpha: .07),
              child: Padding(
                padding: const EdgeInsets.all(7),
                child: Icon(icon, size: 19, color: cs.primary),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label),
                  Text(
                    value,
                    style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            Text(action, style: TextStyle(color: cs.primary)),
          ],
        ),
      ),
    );
    String masked(String key) => contacts == null
        ? '—'
        : contacts['${key}_bound'] == true
        ? contacts['${key}_masked'] ?? '已绑定'
        : '未绑定';
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(_tier);
          ref.invalidate(_contacts);
          ref.invalidate(_twoFA);
          ref.invalidate(realnameProvider);
          await ref.read(walletProvider.notifier).refresh();
          if (context.mounted)
            await ref.read(authProvider.notifier).refreshUser();
        },
        child: DeskList(
          header: const ConsoleHeader('账号信息'),
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            ConsolePanel(
              title: '基本信息',
              action: TextButton.icon(
                onPressed: () =>
                    _edit(context, ref, name, user.qq ?? '', twoFA),
                icon: const DeskIcon('Edit', size: 16),
                label: const Text('编辑'),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 32,
                        backgroundColor: const Color(0xffe8f1ff),
                        foregroundColor: cs.primary,
                        foregroundImage: avatar.isEmpty
                            ? null
                            : NetworkImage(avatar),
                        child: Text(
                          name.isEmpty
                              ? 'U'
                              : name.characters.first.toUpperCase(),
                          style: const TextStyle(fontSize: 30),
                        ),
                      ),
                      const SizedBox(width: 18),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '账号 ID　${user.id ?? '—'}',
                              style: TextStyle(color: cs.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Divider(),
                  const SizedBox(height: 10),
                  fact(
                    '认证状态',
                    auth == null
                        ? '—'
                        : verified
                        ? '个人已认证 ›'
                        : '未认证 ›',
                    route: '/console/realname',
                    color: verified ? AppColors.success : cs.primary,
                  ),
                  fact('QQ 号码', user.qq?.isNotEmpty == true ? user.qq! : '—'),
                  fact(
                    '账号状态',
                    user.status == 'active' ? '正常' : user.status ?? '—',
                  ),
                  fact(
                    '账号角色',
                    const {'admin': '管理员', 'user': '用户'}[user.role] ??
                        user.role ??
                        '—',
                  ),
                  fact(
                    '用户组',
                    tier.hasError
                        ? '加载失败'
                        : tier.isLoading
                        ? '加载中…'
                        : groupName.isNotEmpty
                        ? groupName
                        : groupId > 0
                        ? '用户组 #$groupId'
                        : '未分配',
                    color: cs.primary,
                    action: tier.hasError
                        ? IconButton(
                            onPressed: () => ref.invalidate(_tier),
                            icon: const Icon(Icons.refresh),
                          )
                        : null,
                  ),
                  fact(
                    '用户组到期',
                    group['expire_at'] == null
                        ? '—'
                        : DateFormatter.formatIso('${group['expire_at']}'),
                  ),
                  fact('注册时间', DateFormatter.formatIso(user.createdAt)),
                  fact(
                    '钱包余额',
                    balance == null ? '—' : '¥${balance.toStringAsFixed(2)}',
                    route: '/console/billing',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            ConsolePanel(
              title: '登录与安全',
              child: Column(
                children: [
                  contact(
                    Icons.mail_outline,
                    '登录邮箱',
                    masked('email'),
                    contacts?['email_bound'] == true ? '换绑' : '绑定',
                  ),
                  const Divider(),
                  contact(
                    Icons.phone_android,
                    '手机号码',
                    masked('phone'),
                    contacts?['phone_bound'] == true ? '换绑' : '绑定',
                  ),
                  const Divider(),
                  contact(Icons.lock_outline, '登录密码', '••••••••', '修改密码'),
                  const Divider(),
                  contact(
                    Icons.verified_user_outlined,
                    '两步验证',
                    twoFA == null
                        ? '—'
                        : twoFA
                        ? '已启用'
                        : '未启用',
                    twoFA == true ? '更换验证器' : '启用',
                  ),
                  const Divider(),
                  contact(
                    Icons.key_outlined,
                    'API 密钥',
                    keys.total == 0 ? '查看密钥' : '共 ${keys.total} 个',
                    '管理密钥',
                    route: '/console/api-keys',
                  ),
                  const UpdateTile(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _edit(
    BuildContext context,
    WidgetRef ref,
    String name,
    String qq,
    bool? twoFA,
  ) async {
    var next = name, number = qq, otp = '', saving = false;
    String? error;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialog) => StatefulBuilder(
        builder: (ctx, update) {
          final changed = next.trim() != name;
          return AlertDialog(
            title: const Text('编辑个人资料'),
            scrollable: true,
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  initialValue: name,
                  maxLength: InputLimits.username,
                  decoration: const InputDecoration(labelText: '用户名'),
                  onChanged: (v) => update(() => next = v),
                ),
                TextFormField(
                  initialValue: qq,
                  maxLength: InputLimits.qq,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'QQ 号码'),
                  onChanged: (v) => number = v,
                ),
                if (changed && twoFA == true)
                  TextFormField(
                    maxLength: 6,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: '两步验证码'),
                    onChanged: (v) => otp = v,
                  ),
                if (error != null)
                  Text(error!, style: const TextStyle(color: AppColors.danger)),
              ],
            ),
            actions: [
              TextButton(
                onPressed: saving ? null : () => Navigator.pop(dialog),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: saving
                    ? null
                    : () async {
                        if (next.trim().isEmpty) {
                          update(() => error = '请输入用户名');
                          return;
                        }
                        if (changed && twoFA == null) {
                          update(() => error = '请先刷新两步验证状态');
                          return;
                        }
                        if (changed &&
                            twoFA == true &&
                            !RegExp(r'^\d{6}$').hasMatch(otp)) {
                          update(() => error = '请输入六位验证码');
                          return;
                        }
                        update(() => saving = true);
                        try {
                          await ref.read(authProvider.notifier).updateUserInfo({
                            'username': next.trim(),
                            'qq': number.trim(),
                            if (changed && twoFA == true) 'totp_code': otp,
                          });
                          if (dialog.mounted) Navigator.pop(dialog);
                        } catch (e) {
                          if (ctx.mounted)
                            update(() {
                              error = e.toString();
                              saving = false;
                            });
                        }
                      },
                child: const Text('确定'),
              ),
            ],
          );
        },
      ),
    );
  }
}
