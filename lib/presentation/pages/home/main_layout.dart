import '../../providers/cart_provider.dart';
import '../../widgets/common/desk.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/console_theme.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/avatar_url.dart';
import '../../providers/auth_provider.dart';
import '../../providers/nav_history_provider.dart';
import '../../providers/notification_provider.dart';
import '../../providers/refresh_provider.dart';
import '../../providers/site_provider.dart';
import '../../providers/theme_provider.dart';

/// 主布局组件
/// 包含顶部栏、侧边/底部导航和用户菜单
class MainLayout extends ConsumerStatefulWidget {
  final Widget child;

  const MainLayout({super.key, required this.child});

  @override
  ConsumerState<MainLayout> createState() => _MainLayoutState();
}

class _MainLayoutState extends ConsumerState<MainLayout> {
  DateTime? _lastBackPressTime;
  String? _lastSyncedLocation;
  bool _pendingResetHistory = false;
  bool _navigatingFromHistoryBack = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(
      () => ref.read(notificationProvider.notifier).fetchUnreadCount(),
    );
    Future.microtask(() => ref.read(siteProvider.notifier).fetchSettings());
  }

  static const List<NavigationItem> _desktopItems = [
    NavigationItem(
      icon: Icons.dashboard_outlined,
      label: AppStrings.navDashboard,
      route: '/console',
    ),
    NavigationItem(
      icon: Icons.cloud_outlined,
      label: AppStrings.navVps,
      route: '/console/vps',
    ),
    NavigationItem(
      icon: Icons.shopping_cart_outlined,
      label: AppStrings.navCart,
      route: '/console/cart',
    ),
    NavigationItem(
      icon: Icons.receipt_long_outlined,
      label: AppStrings.navOrders,
      route: '/console/orders',
    ),
    NavigationItem(
      icon: Icons.account_balance_wallet_outlined,
      label: AppStrings.navWallet,
      route: '/console/billing',
    ),
    NavigationItem(
      icon: Icons.support_agent_outlined,
      label: AppStrings.navTickets,
      route: '/console/tickets',
    ),
    NavigationItem(
      icon: Icons.key_outlined,
      label: AppStrings.navApiManagement,
      route: '/console/api-keys',
    ),
    NavigationItem(
      icon: Icons.verified_user_outlined,
      label: AppStrings.navRealname,
      route: '/console/realname',
    ),
    NavigationItem(
      icon: Icons.settings_outlined,
      label: AppStrings.navProfile,
      route: '/console/profile',
    ),
  ];

  static const _mobilePrimaryItems = [
    NavigationItem(icon: Icons.speed_outlined, label: '总览', route: '/console'),
    NavigationItem(
      icon: Icons.dns_outlined,
      label: '云服务器',
      route: '/console/vps',
    ),
    NavigationItem(
      icon: Icons.confirmation_number_outlined,
      label: '工单',
      route: '/console/tickets',
    ),
    NavigationItem(
      icon: Icons.account_balance_wallet_outlined,
      label: '费用',
      route: '/console/billing',
    ),
    NavigationItem(
      icon: Icons.person_outline,
      label: '我的',
      route: '/console/more',
    ),
  ];
  static const _links = [
    ..._desktopItems,
    NavigationItem(
      icon: Icons.add_box_outlined,
      label: '新建实例',
      route: '/console/buy',
    ),
    NavigationItem(
      icon: Icons.notifications_none,
      label: '消息中心',
      route: '/console/notifications',
    ),
    NavigationItem(
      icon: Icons.security,
      label: '安全中心',
      route: '/console/profile/security',
    ),
  ];

  void _onDestinationSelected(int index, List<NavigationItem> items) {
    if (GoRouterState.of(context).uri.toString() == items[index].route) {
      ref.read(navHistoryProvider.notifier).resetTo(items[index].route);
      return;
    }
    _pendingResetHistory = true;
    context.go(items[index].route);
  }

  Future<void> _logout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(AppStrings.logout),
        content: const Text(AppStrings.logoutConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text(AppStrings.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text(AppStrings.confirm),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      await ref.read(authProvider.notifier).logout();
      if (mounted) {
        context.go('/login');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authProvider);
    final user = authState.user;
    final unreadCount = ref.watch(
      notificationProvider.select((state) => state.unreadCount),
    );
    final siteName = ref.watch(siteProvider.select((state) => state.siteName));
    final isDesktop = MediaQuery.of(context).size.width > 1024;
    final location = GoRouterState.of(context).uri.path;
    final uri = GoRouterState.of(context).uri;
    // Do not reopen the create dialog when returning from a ticket.
    _syncNavHistory(
      uri.queryParameters['new'] == '1' ? location : uri.toString(),
    );

    final colors = Theme.of(context).colorScheme;
    final selected = _mobilePrimaryItems.indexWhere(
      (item) =>
          location == item.route ||
          (item.route != '/console' && location.startsWith('${item.route}/')),
    );
    final index = selected >= 0
        ? selected
        : location == '/console/buy'
        ? 1
        : location.startsWith('/console/orders') || location == '/console/cart'
        ? 3
        : 4;
    return _wrapBackHandler(
      isDesktop: isDesktop,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light.copyWith(
          statusBarColor: consoleChrome,
        ),
        child: Scaffold(
          backgroundColor: consoleChrome,
          body: SafeArea(
            bottom: false,
            child: Column(
              children: [
                _topBar(user, siteName, unreadCount, location, isDesktop),
                Expanded(
                  child: Row(
                    children: [
                      Expanded(
                        child: ColoredBox(
                          color: Theme.of(context).scaffoldBackgroundColor,
                          child: widget.child,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          bottomNavigationBar:
              location == '/console/buy' ||
                  MediaQuery.viewInsetsOf(context).bottom > 0
              ? null
              : DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border(
                      top: BorderSide(color: colors.outlineVariant),
                    ),
                  ),
                  child: Material(
                    color: colors.surface,
                    child: SafeArea(
                      top: false,
                      child: Container(
                        height: 58,
                        padding: const EdgeInsets.symmetric(horizontal: 5),
                        child: Row(
                          children: [
                            for (int i = 0; i < _mobilePrimaryItems.length; i++)
                              Expanded(
                                child: Semantics(
                                  selected: i == index,
                                  button: true,
                                  child: InkWell(
                                    onTap: () => _onDestinationSelected(
                                      i,
                                      _mobilePrimaryItems,
                                    ),
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        DeskIcon(
                                          const [
                                            'Dashboard',
                                            'Server',
                                            'Ticket',
                                            'Wallet',
                                            'User',
                                          ][i],
                                          size: 22,
                                          color: index == i
                                              ? colors.primary
                                              : colors.onSurfaceVariant,
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          _mobilePrimaryItems[i].label,
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: index == i
                                                ? FontWeight.w600
                                                : FontWeight.normal,
                                            color: index == i
                                                ? colors.primary
                                                : colors.onSurfaceVariant,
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
                    ),
                  ),
                ),
        ),
      ),
    );
  }

  Future<void> _search() async {
    final path = await showSearch<String?>(
      context: context,
      delegate: _ServiceSearch(_links),
    );
    if (mounted && path != null) context.go(path);
  }

  Widget _topBar(
    dynamic user,
    String name,
    int unread,
    String route,
    bool desktop,
  ) {
    final url = resolveUserAvatarUrl(
      baseUrl: ApiClient.instance.dio.options.baseUrl,
      avatarUrl: ref.watch(siteProvider).logoUrl,
    );
    final fallback = SvgPicture.asset(
      'assets/app_icon.svg',
      width: 26,
      height: 26,
    );
    final narrow = MediaQuery.sizeOf(context).width < 360;
    Widget action(String icon, String label, VoidCallback tap) => IconButton(
      tooltip: label,
      onPressed: tap,
      icon: DeskIcon(icon, size: 21, color: Colors.white),
      padding: EdgeInsets.zero,
      constraints: BoxConstraints.tightFor(width: narrow ? 36 : 40, height: 44),
    );
    return SizedBox(
      height: 54,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: desktop ? 20 : 14),
        child: Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: () => context.go('/console'),
                child: Row(
                  children: [
                    SizedBox.square(
                      dimension: 26,
                      child: url.isEmpty
                          ? fallback
                          : Uri.tryParse(
                                  url,
                                )?.path.toLowerCase().endsWith('.svg') ==
                                true
                          ? SvgPicture.network(
                              url,
                              errorBuilder: (_, e, s) => fallback,
                            )
                          : Image.network(
                              url,
                              errorBuilder: (_, e, s) => fallback,
                            ),
                    ),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        name.isEmpty ? AppStrings.appTitle : name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Container(
              color: const Color(0xff313134),
              height: 36,
              child: action('Search', '搜索服务', _search),
            ),
            Stack(
              children: [
                action('Cart', '购物车', () => context.go('/console/cart')),
                if (ref.watch(cartProvider.select((s) => s.items.isNotEmpty)))
                  const Positioned(
                    top: 6,
                    right: 7,
                    child: IgnorePointer(
                      child: CircleAvatar(
                        radius: 4,
                        backgroundColor: Color(0xffff5555),
                      ),
                    ),
                  ),
              ],
            ),
            Stack(
              children: [
                action(
                  'Notification',
                  '消息中心',
                  () => context.go('/console/notifications'),
                ),
                if (unread > 0)
                  const Positioned(
                    top: 6,
                    right: 7,
                    child: IgnorePointer(
                      child: CircleAvatar(
                        radius: 4,
                        backgroundColor: Color(0xffff5555),
                      ),
                    ),
                  ),
              ],
            ),
            _buildUserMenu(user, route),
          ],
        ),
      ),
    );
  }

  Widget _wrapBackHandler({required bool isDesktop, required Widget child}) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;

        final previousRoute = ref.read(navHistoryProvider.notifier).pop();
        if (previousRoute != null) {
          _navigatingFromHistoryBack = true;
          context.go(previousRoute);
          return;
        }

        if (!isDesktop) {
          final now = DateTime.now();
          if (_lastBackPressTime != null &&
              now.difference(_lastBackPressTime!).inSeconds < 2) {
            SystemNavigator.pop();
          } else {
            _lastBackPressTime = now;
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('再按一次返回键退出'),
                behavior: SnackBarBehavior.floating,
              ),
            );
          }
        }
      },
      child: child,
    );
  }

  void _syncNavHistory(String location) {
    if (_lastSyncedLocation == location) {
      return;
    }
    _lastSyncedLocation = location;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final navHistory = ref.read(navHistoryProvider.notifier);

      if (_pendingResetHistory) {
        navHistory.resetTo(location);
        _pendingResetHistory = false;
        _navigatingFromHistoryBack = false;
        return;
      }

      if (_navigatingFromHistoryBack) {
        _navigatingFromHistoryBack = false;
        return;
      }

      navHistory.push(location);
    });
  }

  Widget _buildUserMenu(dynamic user, String route) {
    final avatarUrl = resolveUserAvatarUrl(
      baseUrl: ApiClient.instance.dio.options.baseUrl,
      qq: user?.qq?.toString(),
      avatarUrl: user?.avatarUrl?.toString(),
      avatar: user?.avatar?.toString(),
    );
    return PopupMenuButton<String>(
      tooltip: "账户菜单",
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 168, maxWidth: 260),
      icon: avatarUrl.isNotEmpty
          ? CircleAvatar(radius: 16, backgroundImage: NetworkImage(avatarUrl))
          : CircleAvatar(
              radius: 16,
              backgroundColor: const Color(0xffe8f1ff),
              child: Text(
                (user?.username?.isNotEmpty == true
                        ? user.username as String
                        : 'U')
                    .characters
                    .first
                    .toUpperCase(),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                  color: AppColors.primary,
                ),
              ),
            ),
      onSelected: (value) {
        if (value == 'theme') {
          ref.read(themeModeProvider.notifier).toggleLightDark();
        }
        if (value == 'refresh') {
          ref.read(pageRefreshProvider.notifier).state = RefreshEvent(
            route: route,
            nonce: DateTime.now().millisecondsSinceEpoch,
          );
        }
        if (value == 'profile') {
          context.go('/console/profile');
        }
        if (value == 'security') {
          context.go('/console/profile/security');
        }
        if (value == 'logout') {
          _logout();
        }
      },
      itemBuilder: (context) => [
        PopupMenuItem(value: 'profile', child: Text(user?.username ?? 'User')),
        const PopupMenuItem(
          value: 'security',
          child: Row(
            children: [
              Icon(Icons.security_outlined, size: 20),
              SizedBox(width: 12),
              Text('安全中心'),
            ],
          ),
        ),
        const PopupMenuItem(value: 'refresh', child: Text('刷新当前页')),
        const PopupMenuItem(value: 'theme', child: Text('切换深浅模式')),
        const PopupMenuDivider(),
        const PopupMenuItem(
          value: 'logout',
          child: Row(
            children: [
              Icon(Icons.logout, size: 20),
              SizedBox(width: 12),
              Text(AppStrings.logout),
            ],
          ),
        ),
      ],
    );
  }
}

/// 导航项
class NavigationItem {
  final IconData icon;
  final String label;
  final String route;

  const NavigationItem({
    required this.icon,
    required this.label,
    required this.route,
  });
}

class _ServiceSearch extends SearchDelegate<String?> {
  _ServiceSearch(this.items) : super(searchFieldLabel: '搜索控制台服务');
  final List<NavigationItem> items;
  @override
  List<Widget> buildActions(BuildContext context) => [
    IconButton(
      tooltip: '清空',
      icon: const Icon(Icons.clear),
      onPressed: () => query = '',
    ),
  ];
  @override
  Widget buildLeading(BuildContext context) =>
      BackButton(onPressed: () => close(context, null));
  @override
  Widget buildResults(BuildContext context) => buildSuggestions(context);
  @override
  Widget buildSuggestions(BuildContext context) {
    final matches = items.where(
      (i) => '${i.label} ${i.route.split('/').last}'.toLowerCase().contains(
        query.trim().toLowerCase(),
      ),
    );
    if (matches.isEmpty) return const Center(child: Text('没有匹配的服务'));
    return ListView(
      children: [
        for (final i in matches)
          ListTile(
            leading: Icon(i.icon),
            title: Text(i.label),
            onTap: () => close(context, i.route),
          ),
      ],
    );
  }
}
