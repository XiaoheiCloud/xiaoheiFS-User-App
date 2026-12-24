import 'package:app_updater/app_updater.dart';
import '../../widgets/common/desk.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/avatar_url.dart';
import '../../../core/utils/date_formatter.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/common/console_header.dart';

class MorePage extends ConsumerStatefulWidget {
  const MorePage({super.key});

  @override
  ConsumerState<MorePage> createState() => _MorePageState();
}

class _MorePageState extends ConsumerState<MorePage> {
  Map<String, dynamic>? _tier;
  bool _tierFailed = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(_loadTier);
  }

  Future<void> _loadTier() async {
    if (_tierFailed) setState(() => _tierFailed = false);
    try {
      final tier = await ref.read(authRepositoryProvider).getMyUserTier();
      if (!mounted) return;
      setState(() => _tier = tier);
    } catch (_) {
      if (mounted) setState(() => _tierFailed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ref = this.ref;
    final user = ref.watch(authProvider).user;
    return Scaffold(
      body: DeskList(
        header: const ConsoleHeader('我的'),
        padding: const EdgeInsets.all(12),
        children: [
          _buildUserCard(context, user, _tier ?? const {}),
          const SizedBox(height: 12),
          _buildItem(
            context,
            icon: Icons.assignment_outlined,
            title: '订单管理',
            route: '/console/orders',
          ),
          _buildItem(
            context,
            icon: Icons.shopping_cart_outlined,
            title: '购物车',
            route: '/console/cart',
          ),
          _buildItem(
            context,
            icon: Icons.notifications_outlined,
            title: AppStrings.navNotifications,
            route: '/console/notifications',
          ),
          _buildItem(
            context,
            icon: Icons.account_balance_wallet_outlined,
            title: AppStrings.navWallet,
            route: '/console/billing',
          ),
          _buildItem(
            context,
            icon: Icons.support_agent_outlined,
            title: AppStrings.navTickets,
            route: '/console/tickets',
          ),
          const SizedBox(height: 12),
          _buildItem(
            context,
            icon: Icons.verified_user_outlined,
            title: AppStrings.navRealname,
            route: '/console/realname',
          ),
          _buildItem(
            context,
            icon: Icons.key_outlined,
            title: AppStrings.navApiManagement,
            route: '/console/api-keys',
          ),
          _buildItem(
            context,
            icon: Icons.settings_outlined,
            title: AppStrings.navProfile,
            route: '/console/profile',
          ),
          _buildItem(
            context,
            icon: Icons.security_outlined,
            title: '安全中心',
            route: '/console/profile/security',
          ),
          const SizedBox(height: 8),
          const UpdateTile(),
          const SizedBox(height: 8),
          _buildLogoutItem(context, ref),
        ],
      ),
    );
  }

  Widget _buildUserCard(
    BuildContext context,
    dynamic user,
    Map<String, dynamic> tier,
  ) {
    final avatar = resolveUserAvatarUrl(
      baseUrl: ApiClient.instance.dio.options.baseUrl,
      qq: user?.qq?.toString(),
      avatarUrl: user?.avatarUrl?.toString(),
      avatar: user?.avatar?.toString(),
    );
    final username = user?.username ?? '未登录';
    final email = user?.email ?? '';
    final tierName = (tier['group_name'] ?? '').toString().trim();
    final groupId = int.tryParse('${tier['group_id']}') ?? 0;
    final group = tierName.isNotEmpty
        ? tierName
        : groupId > 0
        ? '用户组 #$groupId'
        : '未分配';
    final tierColor = _resolveTierColor((tier['group_color'] ?? '').toString());
    final tierIcon = _resolveTierIcon((tier['group_icon'] ?? '').toString());
    final tierExpireRaw = (tier['expire_at'] ?? '').toString().trim();
    final tierExpireText = tierExpireRaw.isEmpty
        ? ''
        : DateFormatter.formatIso(tierExpireRaw, DateFormatter.formatCompact);

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(2),
        onTap: () => context.go('/console/profile'),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              if (avatar.isNotEmpty)
                CircleAvatar(radius: 28, backgroundImage: NetworkImage(avatar))
              else
                CircleAvatar(
                  radius: 28,
                  backgroundColor: AppColors.primaryLight,
                  child: Text(
                    username.toString().isNotEmpty
                        ? username.toString()[0].toUpperCase()
                        : 'U',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      username.toString(),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (email.toString().isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        email.toString(),
                        style: TextStyle(
                          color: AppColors.gray500,
                          fontSize: 12,
                        ),
                      ),
                    ],
                    Text(
                      '账号 ID　${user?.id ?? '—'}',
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.gray500,
                      ),
                    ),
                    const SizedBox(height: 6),
                    if (_tierFailed)
                      TextButton.icon(
                        icon: const Icon(Icons.refresh, size: 16),
                        label: const Text('用户组加载失败，重试'),
                        onPressed: _loadTier,
                      )
                    else if (_tier == null)
                      const Text('正在加载用户组…')
                    else ...[
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 6,
                        children: [
                          const Text('用户组'),
                          Icon(tierIcon, size: 16, color: tierColor),
                          Text(
                            group,
                            style: TextStyle(
                              color: tierColor,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 6,
                        children: [
                          const Text('用户组到期'),
                          Text(
                            tierExpireText.isNotEmpty
                                ? tierExpireText
                                : (tierName.isEmpty && groupId == 0
                                      ? '—'
                                      : '未设置到期时间'),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: AppColors.gray500),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildItem(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String route,
  }) {
    return Card(
      child: ListTile(
        leading: Icon(icon),
        title: Text(title),
        trailing: const Icon(Icons.arrow_forward_ios, size: 16),
        onTap: () => context.go(route),
      ),
    );
  }

  Widget _buildLogoutItem(BuildContext context, WidgetRef ref) {
    return Card(
      child: ListTile(
        leading: const Icon(Icons.logout, color: AppColors.danger),
        title: const Text(
          AppStrings.logout,
          style: TextStyle(color: AppColors.danger),
        ),
        onTap: () async {
          await ref.read(authProvider.notifier).logout();
          if (context.mounted) {
            context.go('/login');
          }
        },
      ),
    );
  }

  Color _resolveTierColor(String raw) {
    final value = raw.trim();
    if (value.isEmpty) {
      return AppColors.primary;
    }
    final hex = value.startsWith('#') ? value.substring(1) : value;
    if (hex.length != 6 && hex.length != 8) {
      return AppColors.primary;
    }
    final parsed = int.tryParse(hex, radix: 16);
    if (parsed == null) {
      return AppColors.primary;
    }
    return hex.length == 6 ? Color(0xFF000000 | parsed) : Color(parsed);
  }

  IconData _resolveTierIcon(String raw) {
    final icon = raw.trim().toLowerCase();
    if (icon == 'vip' || icon == 'crown') return Icons.workspace_premium;
    if (icon == 'star') return Icons.star;
    if (icon == 'rocket') return Icons.rocket_launch;
    if (icon == 'diamond' || icon == 'gem') return Icons.diamond;
    if (icon == 'shield' || icon == 'badge') return Icons.verified_user;
    return Icons.military_tech;
  }
}
