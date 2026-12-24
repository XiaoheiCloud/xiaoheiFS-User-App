import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opensource_userapp/core/constants/api_endpoints.dart';
import 'package:opensource_userapp/core/network/api_client.dart';
import 'package:opensource_userapp/core/storage/storage_service.dart';
import 'package:opensource_userapp/core/utils/console_filters.dart';
import 'package:opensource_userapp/data/models/user.dart';
import 'package:opensource_userapp/data/repositories/auth_repository.dart';
import 'package:opensource_userapp/main.dart';
import 'package:opensource_userapp/presentation/providers/auth_provider.dart';
import 'package:opensource_userapp/presentation/routes/app_routes.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Auth extends AuthRepository {
  @override
  bool isLoggedIn() => true;
  @override
  Future<User> getMe() async => const User(
    id: 2,
    username: 'danwei',
    role: 'user',
    status: 'active',
    createdAt: '2026-10-21T11:22:33',
  );
}

Map<String, dynamic> _fixture(RequestOptions request) {
  return switch (request.path) {
    ApiEndpoints.meUserTier => {
      'group_id': 3,
      'group_name': '专业用户',
      'group_icon': 'crown',
      'group_color': '#075fe7',
      'expire_at': '2027-06-15T12:00:00',
    },
    ApiEndpoints.siteSettings => {
      'items': [
        {'key': 'site_name', 'value': '云享互联'},
      ],
    },
    ApiEndpoints.notificationsUnreadCount => {'unread': 1},
    ApiEndpoints.notifications => {
      'items': [
        {'id': 42, 'title': 'VPS Expiration Reminder', 'content': '请及时续费'},
      ],
    },
    ApiEndpoints.cart => {
      'items': [
        {
          'id': 9,
          'qty': 2,
          'amount': 72.50,
          'package_id': 3,
          'system_id': 11,
          'spec': {'billing_cycle_id': 4, 'cycle_qty': 1, 'add_cores': 1},
        },
      ],
    },
    ApiEndpoints.systemImages => {
      'items': [
        {'id': 11, 'name': 'Ubuntu 22.04', 'plan_group_id': 2},
      ],
    },
    ApiEndpoints.catalog => {
      'goods_types': [
        {'id': 1, 'name': '云服务器'},
      ],
      'regions': [
        {'id': 5, 'name': '中国香港', 'goods_type_id': 1},
      ],
      'plan_groups': [
        {
          'id': 2,
          'name': '精品线路',
          'line_id': 2,
          'region_id': 5,
          'goods_type_id': 1,
        },
      ],
      'lines': [
        {
          'id': 2,
          'name': '精品线路',
          'region_id': 5,
          'goods_type_id': 1,
          'unit_core': 6.25,
          'add_core_max': 8,
          'add_mem_max': 16,
          'add_disk_step': 10,
          'add_disk_max': 200,
          'add_bw_max': 50,
        },
      ],
      'packages': [
        {
          'id': 3,
          'name': '标准型 S2',
          'plan_group_id': 2,
          'cores': 2,
          'memory_gb': 4,
          'disk_gb': 60,
          'bandwidth_mbps': 10,
          'monthly_price': 30,
        },
      ],
      'system_images': [
        {'id': 11, 'name': 'Ubuntu 22.04', 'plan_group_id': 2},
      ],
      'billing_cycles': [
        {'id': 4, 'name': '月付', 'months': 1, 'multiplier': 1},
      ],
    },
    ApiEndpoints.couponsPreview => {
      'original_total': 72.50,
      'discount': 10,
      'final_total': 62.50,
    },
    ApiEndpoints.wallet => {
      'wallet': {'balance': 128.50},
    },
    ApiEndpoints.walletOrders => {
      'items': [
        {
          'id': 9,
          'amount': 50,
          'type': 'recharge',
          'status': 'pending_payment',
        },
      ],
    },
    ApiEndpoints.walletTransactions => {
      'items': [
        {
          'ref_type': 'order',
          'amount': -9.75,
          'created_at': DateTime.now().toIso8601String(),
        },
        {
          'type': 'withdraw',
          'amount': -20,
          'created_at': DateTime.now().toIso8601String(),
        },
        {
          'ref_type': 'order',
          'amount': -999,
          'created_at': '2021-01-01T00:00:00Z',
        },
      ],
    },
    ApiEndpoints.dashboard => {'spend_30d': 32.75},
    ApiEndpoints.realnameStatus => {'verified': true},
    ApiEndpoints.orders => {
      'items': [
        {
          'id': 1,
          'order_no': 'ORD20261215001',
          'created_at': '2026-12-15T09:15:30',
          'status': 'pending_payment',
          'total_amount': 35,
        },
      ],
      'total': 1,
    },
    ApiEndpoints.tickets => {
      'items': [
        {
          'id': 1,
          'subject': '网络设置',
          'updated_at': '2026-12-15T09:30:00',
          'status': 'open',
        },
        {
          'id': 2,
          'subject': '历史工单',
          'updated_at': '2026-12-11T10:00:00',
          'status': 'closed',
        },
      ],
      'total': 2,
    },
    ApiEndpoints.vps => {
      'items': [
        {
          'id': 7,
          'name': '广州一区',
          'system_id': 11,
          'monthly_price': 35,
          'package_id': 3,
          'status': 'running',
          'ip': '192.0.2.20',
          'cpu': 2,
          'memory_gb': 4,
          'disk_gb': 50,
          'expire_at': DateTime.now()
              .add(const Duration(days: 2))
              .toIso8601String(),
        },
      ],
    },
    _ => {},
  };
}

Future<void> _mount(
  WidgetTester tester, {
  bool signedIn = true,
  double width = 375,
  Map<String, dynamic> Function(RequestOptions)? response,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 790);
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  await StorageService.init();
  final fixture = InterceptorsWrapper(
    onRequest: (options, handler) {
      handler.resolve(
        Response(
          requestOptions: options,
          statusCode: 200,
          data: (response ?? _fixture)(options),
        ),
      );
    },
  );
  final dio = ApiClient.instance.dio;
  dio.interceptors.insert(0, fixture);
  addTearDown(() => dio.interceptors.remove(fixture));
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        if (signedIn) authRepositoryProvider.overrideWithValue(_Auth()),
      ],
      child: const MyApp(),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'mapping leaves the external port empty and validates the internal port',
    (tester) async {
      final posts = <Map>[];
      await _mount(
        tester,
        width: 320,
        response: (r) {
          if (r.path == ApiEndpoints.vpsDetail(7))
            return _fixture(RequestOptions(path: ApiEndpoints.vps))['items'][0];
          if (r.method == 'POST' && r.path == ApiEndpoints.vpsPorts(7))
            posts.add(r.data);
          return _fixture(r);
        },
      );
      ProviderScope.containerOf(
        tester.element(find.byType(MyApp)),
      ).read(routerProvider).go('/console/vps/7');
      await tester.pumpAndSettle();
      for (final name in ['端口映射', '添加端口映射']) {
        await tester.tap(find.text(name));
        await tester.pumpAndSettle();
      }
      final internal = find
          .descendant(of: find.byType(Dialog), matching: find.byType(TextField))
          .last;
      await tester.enterText(internal, '65536');
      await tester.tap(find.text('确认添加'));
      await tester.pumpAndSettle();
      expect(posts, isEmpty);
      expect(find.textContaining('1–65535'), findsOneWidget);
      await tester.enterText(internal, '8080');
      await tester.tap(find.text('确认添加'));
      await tester.pumpAndSettle();
      expect(posts.single, {'name': '', 'sport': '', 'dport': 8080});
    },
  );
  testWidgets('renewal converts two quarterly periods to six months', (
    tester,
  ) async {
    final posts = <Map>[];
    await _mount(
      tester,
      width: 320,
      response: (r) {
        if (r.path == ApiEndpoints.vpsDetail(7))
          return _fixture(RequestOptions(path: ApiEndpoints.vps))['items'][0];
        if (r.path == ApiEndpoints.catalog)
          return {
            ..._fixture(r),
            'billing_cycles': [
              {'id': 5, 'name': '季付', 'months': 3, 'multiplier': 1},
            ],
          };
        if (r.method == 'POST' && r.path == ApiEndpoints.vpsRenew(7))
          posts.add(r.data);
        return _fixture(r);
      },
    );
    ProviderScope.containerOf(
      tester.element(find.byType(MyApp)),
    ).read(routerProvider).go('/console/vps/7');
    await tester.pumpAndSettle();
    await tester.tap(find.text('续费').first);
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.byIcon(Icons.add),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('预计合计 ¥210.00'), findsOneWidget);
    await tester.tap(find.text('生成续费订单'));
    await tester.pumpAndSettle();
    expect(posts.single, {'duration_months': 6});
  });
  testWidgets('stopped VNC-only instance hides unsupported action shortcuts', (
    tester,
  ) async {
    await _mount(
      tester,
      width: 320,
      response: (r) {
        if (r.path == ApiEndpoints.vpsDetail(7))
          return {
            ..._fixture(RequestOptions(path: ApiEndpoints.vps))['items'][0],
            'status': 'stopped',
            'capabilities': {
              'automation': {
                'features': ['vnc'],
              },
            },
          };
        return _fixture(r);
      },
    );
    ProviderScope.containerOf(
      tester.element(find.byType(MyApp)),
    ).read(routerProvider).go('/console/vps/7');
    await tester.pumpAndSettle();
    expect(find.text('开机'), findsOneWidget);
    for (final label in ['重装', '重启', '端口映射', '变更配置', '防火墙', '重置密码']) {
      expect(find.text(label), findsNothing);
    }
    await tester.tap(find.text('更多操作'));
    await tester.pumpAndSettle();
    expect(find.text('VNC'), findsOneWidget);
    expect(find.text('管理面板'), findsNothing);
    expect(find.text('申请退款'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'withdrawal reads nested wallet balance and blocks excessive amounts',
    (tester) async {
      await _mount(tester, width: 320);
      await tester.tap(find.text('费用'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('提现'));
      await tester.pumpAndSettle();
      expect(find.textContaining('可用余额　¥ 128.50'), findsOneWidget);
      await tester.enterText(
        find
            .descendant(
              of: find.byType(Dialog),
              matching: find.byType(TextField),
            )
            .first,
        '130',
      );
      await tester.tap(find.text('确认提现'));
      await tester.pumpAndSettle();
      expect(find.text('提现金额不能超过可用余额'), findsOneWidget);
    },
  );
  testWidgets(
    'approval payment excludes disabled providers and sends trade proof',
    (tester) async {
      final posts = <Map>[];
      await _mount(
        tester,
        width: 320,
        response: (r) {
          if (r.path == ApiEndpoints.paymentProviders)
            return {
              'items': [
                {'key': 'approval', 'name': '人工审核'},
                {'key': 'bad', 'enabled': false},
              ],
            };
          if (r.path == ApiEndpoints.orderDetail(1))
            return {
              'order': _fixture(
                RequestOptions(path: ApiEndpoints.orders),
              )['items'][0],
              'items': _fixture(
                RequestOptions(path: ApiEndpoints.cart),
              )['items'],
            };
          if (r.path == ApiEndpoints.orderPayments(1)) posts.add(r.data);
          return _fixture(r);
        },
      );
      ProviderScope.containerOf(
        tester.element(find.byType(MyApp)),
      ).read(routerProvider).go('/console/orders/1');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('立即支付'));
      await tester.tap(find.text('立即支付'));
      await tester.pumpAndSettle();
      expect(find.text('交易号'), findsOneWidget);
      final fields = find.descendant(
        of: find.byType(Dialog),
        matching: find.byType(TextField),
      );
      await tester.enterText(fields.at(1), 'TEST001');
      await tester.enterText(fields.at(2), 'https://example.com/proof');
      await tester.tap(find.text('提交付款信息'));
      await tester.pumpAndSettle();
      expect(posts.single, {
        'amount': 35,
        'method': 'approval',
        'trade_no': 'TEST001',
        'screenshot_url': 'https://example.com/proof',
      });
    },
  );

  testWidgets(
    'wallet loads wallet channels, excludes balance and submits review once',
    (tester) async {
      final posts = <Map>[];
      String? scene;
      await _mount(
        tester,
        width: 320,
        response: (r) {
          if (r.path == ApiEndpoints.paymentProviders) {
            scene = r.queryParameters['scene'];
            return {
              'items': [
                {'key': 'balance', 'name': '余额支付'},
                {'key': 'unused', 'name': '已禁用', 'enabled': false},
              ],
            };
          }
          if (r.path == ApiEndpoints.walletRecharge) posts.add(r.data);
          return _fixture(r);
        },
      );
      await tester.tap(find.text('充值'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('立即充值'));
      await tester.tap(find.text('立即充值'));
      await tester.pumpAndSettle();
      expect(find.text('人工审核'), findsOneWidget);
      expect(scene, 'wallet');
      await tester.tap(find.text('确认充值'));
      await tester.pumpAndSettle();
      expect(posts.single, {
        'amount': 100,
        'method': 'approval',
        'meta': {},
        'extra': {},
        'note': '',
      });
      expect(find.text('充值  #9'), findsOneWidget);
    },
  );
  testWidgets(
    'new ticket preselects the instance and opens the created ticket',
    (tester) async {
      Map? posted;
      await _mount(
        tester,
        width: 320,
        response: (r) {
          if (r.path == ApiEndpoints.tickets && r.method == 'POST') {
            posted = r.data;
            return {
              'ticket': {'id': 1},
            };
          }
          return _fixture(r);
        },
      );
      ProviderScope.containerOf(
        tester.element(find.byType(MyApp)),
      ).read(routerProvider).go('/console/tickets?new=1&vps=7');
      await tester.pumpAndSettle();
      expect(find.textContaining('已选 1 台'), findsOneWidget);
      final inputs = find.descendant(
        of: find.byType(Dialog),
        matching: find.byType(TextField),
      );
      await tester.enterText(inputs.at(0), '  网络问题 ');
      await tester.enterText(inputs.at(1), ' 连接中断 ');
      await tester.pump();
      await tester.tap(
        find
            .descendant(of: find.byType(Dialog), matching: find.text('提交工单'))
            .last,
      );
      await tester.pumpAndSettle();
      expect(posted?['subject'], '网络问题');
      expect(posted?['resources'].single['resource_id'], 7);
      expect(find.text('工单号：1'), findsOneWidget);
    },
  );
  testWidgets(
    'detail offers a monthly cycle, menu panel and inline port creation',
    (tester) async {
      await _mount(
        tester,
        width: 320,
        response: (r) {
          if (r.path == ApiEndpoints.vpsDetail(7))
            return {
              ..._fixture(RequestOptions(path: ApiEndpoints.vps))['items'][0],
              'monthly_price': 35,
              'spec': {'os': 'Ubuntu'},
            };
          return _fixture(r);
        },
      );
      ProviderScope.containerOf(
        tester.element(find.byType(MyApp)),
      ).read(routerProvider).go('/console/vps/7');
      await tester.pumpAndSettle();
      expect(find.text('管理面板'), findsNothing);
      await tester.tap(find.text('更多操作'));
      await tester.pumpAndSettle();
      expect(find.text('管理面板'), findsOneWidget);
      Navigator.of(tester.element(find.text('管理面板'))).pop();
      await tester.pumpAndSettle();
      await tester.tap(find.text('续费').first);
      await tester.pumpAndSettle();
      expect(find.text('续费周期'), findsOneWidget);
      expect(find.textContaining('预计合计 ¥35.00'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('端口映射'));
      await tester.pumpAndSettle();
      expect(find.byType(FloatingActionButton), findsNothing);
      await tester.tap(find.text('添加端口映射'));
      await tester.pumpAndSettle();
      expect(find.text('留空自动分配'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
    },
  );
  testWidgets(
    'order tabs reject rows ignored by the offline or legacy endpoint',
    (tester) async {
      await _mount(tester);
      await tester.tap(find.text('订单管理'));
      await tester.pumpAndSettle();
      expect(find.text('ORD20261215001'), findsOneWidget);
      await tester.tap(find.text('待审核').first);
      await tester.pumpAndSettle();
      expect(find.text('没有该状态的订单'), findsOneWidget);
      expect(find.text('ORD20261215001'), findsNothing);
      await tester.tap(find.text('全部订单'));
      await tester.pumpAndSettle();
      expect(find.text('ORD20261215001'), findsOneWidget);
    },
  );
  testWidgets('account title scrolls away without a drawer', (tester) async {
    await _mount(tester, width: 320);
    expect(find.byTooltip('控制台导航'), findsNothing);
    await tester.tap(find.text('我的').last);
    await tester.pumpAndSettle();
    final title = find.text('我的').first;
    final first = tester.getTopLeft(title).dy;
    await tester.drag(find.text('订单管理').first, const Offset(0, -170));
    await tester.pump();
    expect(find.text('我的'), findsOneWidget);
    expect(tester.getTopLeft(title).dy, greaterThan(first));
    await tester.pumpAndSettle();
  });
  for (final status in ['rejected', 'pending_payment']) {
    testWidgets('order detail handles $status with a low wallet balance', (
      tester,
    ) async {
      await _mount(
        tester,
        width: 320,
        response: (r) {
          if (r.path == ApiEndpoints.paymentProviders)
            return {
              'items': [
                {'key': 'balance', 'name': '余额支付', 'balance': 10},
              ],
            };
          if (r.path == ApiEndpoints.orderDetail(1)) {
            return {
              'order': {
                'id': 1,
                'status': status,
                'total_amount': 35,
                'rejected_reason': '信息有误',
              },
              'items': _fixture(
                RequestOptions(path: ApiEndpoints.cart),
              )['items'],
            };
          }
          return _fixture(r);
        },
      );
      ProviderScope.containerOf(
        tester.element(find.byType(MyApp)),
      ).read(routerProvider).go('/console/orders/1');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      if (status == 'rejected') {
        expect(find.text('草稿'), findsNothing);
        expect(find.textContaining('信息有误'), findsOneWidget);
        expect(find.text('立即支付'), findsNothing);
      } else {
        await tester.ensureVisible(find.text('余额不足，去充值'));
        await tester.tap(find.text('余额不足，去充值'));
        await tester.pumpAndSettle();
        expect(find.text('返回订单 #1'), findsOneWidget);
        await tester.tap(find.text('返回订单 #1'));
        await tester.pumpAndSettle();
        expect(find.text('余额不足，去充值'), findsOneWidget);
      }
    });
  }

  testWidgets('login keeps its session while loading account data', (
    tester,
  ) async {
    final user = {'id': 2, 'username': 'danwei'};
    await _mount(
      tester,
      signedIn: false,
      response: (r) {
        if (r.path == ApiEndpoints.authLogin)
          return {
            'access_token': 'test-access',
            'refresh_token': 'test-refresh',
            'user': user,
          };
        if (r.path == ApiEndpoints.me) return user;
        return _fixture(r);
      },
    );
    await tester.enterText(find.byType(TextFormField).first, 'danwei');
    await tester.enterText(find.byType(TextFormField).last, 'mock-login');
    await tester.tap(find.text('登录'));
    await tester.pumpAndSettle();
    expect(find.text('账户概览'), findsOneWidget);
    expect(StorageService.instance.getAccessToken(), 'test-access');
    expect(StorageService.instance.getRefreshToken(), 'test-refresh');
  });
  testWidgets('closing a ticket can be canceled without a write', (
    tester,
  ) async {
    final writes = <String>[];
    await _mount(
      tester,
      width: 320,
      response: (r) {
        if (r.method != 'GET') writes.add(r.path);
        if (r.path == ApiEndpoints.ticketDetail(1)) {
          return {
            'ticket': _fixture(
              RequestOptions(path: ApiEndpoints.tickets),
            )['items'].first,
            'messages': [
              {
                'id': 1,
                'sender_role': 'user',
                'content': '检查网络',
                'created_at': '2026-12-15T09:30:00',
              },
            ],
          };
        }
        return _fixture(r);
      },
    );
    ProviderScope.containerOf(
      tester.element(find.byType(MyApp)),
    ).read(routerProvider).go('/console/tickets/1');
    await tester.pumpAndSettle();
    expect(find.text('检查网络'), findsOneWidget);
    await tester.tap(find.text('关闭工单'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(writes, isEmpty);
    expect(find.text('回复工单'), findsOneWidget);
  });
  testWidgets(
    'buy accepts missing capacity and submits the selected configuration once',
    (tester) async {
      final writes = <Map>[];
      await _mount(
        tester,
        width: 320,
        response: (r) {
          if (r.path == ApiEndpoints.cart && r.method == 'POST')
            writes.add(r.data);
          return _fixture(r);
        },
      );
      ProviderScope.containerOf(
        tester.element(find.byType(MyApp)),
      ).read(routerProvider).go('/console/buy');
      await tester.pumpAndSettle();
      expect(find.text('售罄'), findsNothing);
      await tester.tap(find.text('加入购物车'));
      await tester.pumpAndSettle();
      expect(writes, hasLength(1));
      expect(writes.single['system_id'], 11);
      expect(writes.single['package_id'], 3);
      expect(writes.single['spec']['billing_cycle_id'], 4);
      expect(find.text('已选配置'), findsOneWidget);
    },
  );
  for (final emptyImages in [false, true]) {
    testWidgets(
      'checkout blocked when ${emptyImages ? "no images" : "sold out"}',
      (tester) async {
        await _mount(
          tester,
          response: (r) {
            final data = _fixture(r);
            if (!emptyImages && r.path == ApiEndpoints.catalog)
              data['packages'].first['capacity_remaining'] = 0;
            if (emptyImages && r.path == ApiEndpoints.systemImages)
              return {'items': []};
            return data;
          },
        );
        ProviderScope.containerOf(
          tester.element(find.byType(MyApp)),
        ).read(routerProvider).go('/console/buy');
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<OutlinedButton>(
                find.widgetWithText(OutlinedButton, '加入购物车'),
              )
              .onPressed,
          isNull,
        );
        expect(
          tester
              .widget<FilledButton>(find.widgetWithText(FilledButton, '提交订单'))
              .onPressed,
          isNull,
        );
      },
    );
  }
  testWidgets('instance load can recover from an empty response', (
    tester,
  ) async {
    var requests = 0;
    await _mount(
      tester,
      response: (r) {
        if (r.path == ApiEndpoints.vpsDetail(7) && ++requests > 1)
          return _fixture(
            RequestOptions(path: ApiEndpoints.vps),
          )['items'].first;
        return _fixture(r);
      },
    );
    ProviderScope.containerOf(
      tester.element(find.byType(MyApp)),
    ).read(routerProvider).go('/console/vps/7');
    await tester.pumpAndSettle();
    await tester.tap(find.text('加载实例失败，点击重试'));
    await tester.pumpAndSettle();
    expect(find.text('广州一区'), findsOneWidget);
    await tester.tap(find.text('操作记录'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
  test('access and refresh credentials cannot overwrite each other', () async {
    SharedPreferences.setMockInitialValues({});
    await StorageService.init();
    final store = StorageService.instance;
    await store.setAccessToken('access');
    await store.setRefreshToken('refresh');
    expect(store.getAccessToken(), 'access');
    expect(store.getRefreshToken(), 'refresh');
    await store.clearAuthData();
  });

  testWidgets('account shows tier and expiration even on narrow displays', (
    tester,
  ) async {
    await _mount(tester, width: 320);
    await tester.tap(find.text('我的'));
    await tester.pumpAndSettle();
    expect(find.text('用户组'), findsOneWidget);
    expect(find.text('专业用户'), findsOneWidget);
    expect(find.text('用户组到期'), findsOneWidget);
    expect(find.text('2027/06/15 12:00'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('missing group name preserves group id and null expiry', (
    tester,
  ) async {
    await _mount(
      tester,
      response: (r) => r.path == ApiEndpoints.meUserTier
          ? {'group_id': 12, 'expire_at': null}
          : _fixture(r),
    );
    await tester.tap(find.text('我的'));
    await tester.pumpAndSettle();
    expect(find.text('用户组 #12'), findsOneWidget);
    expect(find.text('未设置到期时间'), findsOneWidget);
  });

  test('expiry excludes expired instances and the seven day boundary', () {
    final now = DateTime.utc(2026);
    bool due(int days) => expiresSoon({
      'expire_at': now.add(Duration(days: days)).toIso8601String(),
    }, now: now);
    expect([due(-1), due(0), due(6), due(7)], [false, true, true, false]);
    expect(isActiveTicket({'status': 'waiting_user'}), isTrue);
    expect(isActiveTicket({'status': 'closed'}), isFalse);
  });
  testWidgets('App builds without crashing', (tester) async {
    await _mount(tester, signedIn: false);
    expect(find.byType(MyApp), findsOneWidget);
    expect(find.text('账号登录'), findsOneWidget);
  });
  testWidgets('mobile dashboard masks both amounts and closes notices', (
    tester,
  ) async {
    await _mount(tester);
    expect(find.text('欢迎回来，danwei'), findsOneWidget);
    expect(find.text('个人已认证'), findsOneWidget);
    expect(find.text('128.50'), findsOneWidget);
    expect(find.text('32.75'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.visibility_outlined));
    await tester.pumpAndSettle();
    expect(find.text('****'), findsNWidgets(2));
    expect(find.text('128.50'), findsNothing);
    await tester.tap(find.text('查看详情  ›'));
    await tester.pumpAndSettle();
    expect(find.text('请及时续费'), findsOneWidget);
    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('关闭通知'));
    await tester.pumpAndSettle();
    expect(find.text('VPS Expiration Reminder'), findsNothing);
  });
  testWidgets('narrow console navigation and filtered lists', (tester) async {
    await _mount(tester, width: 320);
    final router = ProviderScope.containerOf(
      tester.element(find.byType(MyApp)),
    ).read(routerProvider);
    for (final path in [
      'orders?status=pending_payment',
      'vps?status=expiring',
      'tickets?status=active',
      'billing',
      'more',
      'cart',
      'notifications',
      'api-keys',
      'profile',
      'profile/security',
      'realname',
      'buy',
      'billing?tab=recharge',
      'orders/1',
      'tickets/1',
      'vps/7',
    ]) {
      router.go('/console/$path');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: path);
      if (path == 'tickets?status=active') {
        expect(find.text('网络设置'), findsOneWidget);
        expect(find.text('历史工单'), findsNothing);
      }
    }
  });
  testWidgets('recharge shortcut opens the wallet and asks before submitting', (
    tester,
  ) async {
    await _mount(tester);
    await tester.tap(find.text('充值'));
    await tester.pumpAndSettle();
    expect(find.text('9.75'), findsOneWidget);
    await tester.tap(find.text('¥ 100'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('立即充值'));
    await tester.tap(find.text('立即充值'));
    await tester.pumpAndSettle();
    expect(find.text('充值金额　¥ 100.00'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('钱包订单'));
    await tester.pumpAndSettle();
    expect(find.text('充值  #9'), findsOneWidget);
  });
  testWidgets('overview tasks navigate, instance search can be cleared', (
    tester,
  ) async {
    await _mount(tester);
    await tester.tap(find.textContaining('即将到期', findRichText: true).first);
    await tester.pumpAndSettle();
    expect(find.text('广州一区'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'unknown');
    await tester.pumpAndSettle();
    expect(find.text('没有匹配的实例'), findsOneWidget);
    await tester.tap(find.byTooltip('清空搜索'));
    await tester.pumpAndSettle();
    expect(find.text('广州一区'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('常用服务'), findsOneWidget);
    await tester.tap(find.text('订单管理'));
    await tester.pumpAndSettle();
    expect(find.text('ORD20261215001'), findsOneWidget);
  });
  testWidgets('account menu changes theme and service search opens a page', (
    tester,
  ) async {
    await _mount(tester, width: 320);
    await tester.tap(find.byTooltip('账户菜单'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('切换深浅模式'));
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.text('账户概览'))).brightness,
      Brightness.dark,
    );
    await tester.tap(find.byTooltip('搜索服务'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '密钥');
    await tester.pumpAndSettle();
    await tester.tap(find.text('API 密钥').last);
    await tester.pumpAndSettle();
    expect(find.text('创建密钥'), findsOneWidget);
  });
  testWidgets('login alternatives fit on small screens', (tester) async {
    await _mount(tester, width: 320, signedIn: false);
    await tester.tap(find.text('手机号登录'));
    await tester.pumpAndSettle();
    final router = ProviderScope.containerOf(
      tester.element(find.byType(MyApp)),
    ).read(routerProvider);
    for (final path in ['/register', '/forgot-password']) {
      router.go(path);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: path);
    }
  });
  testWidgets(
    'cart shows row subtotals once and validates the coupon against the cart',
    (tester) async {
      final requests = <RequestOptions>[];
      await _mount(
        tester,
        width: 320,
        response: (r) {
          requests.add(r);
          return _fixture(r);
        },
      );
      await tester.tap(find.byTooltip('购物车'));
      await tester.pumpAndSettle();
      expect(find.text('标准型 S2'), findsOneWidget);
      expect(find.text('合计 2 台'), findsOneWidget);
      expect(find.text('¥72.50'), findsNWidgets(2));
      expect(find.text('¥145.00'), findsNothing);
      expect(find.text('可用余额 ¥128.50'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'SAVE10');
      await tester.tap(find.text('使用'));
      await tester.pumpAndSettle();
      expect(find.text('¥62.50'), findsOneWidget);
      expect(requests.last.data, {'coupon_code': 'SAVE10'});
      await tester.enterText(find.byType(TextField), 'SAVE20');
      await tester.pumpAndSettle();
      expect(find.text('¥62.50'), findsNothing);
      await tester.tap(find.text('修改配置'));
      await tester.pumpAndSettle();
      expect(find.textContaining('预计小计 ¥72.50'), findsOneWidget);
      await tester.tap(find.text('保存配置'));
      await tester.pumpAndSettle();
      final update = requests.firstWhere((r) => r.method == 'PATCH');
      expect(update.data['qty'], 2);
      expect(update.data['spec']['add_cores'], 1);
      await tester.tap(find.text('移除'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(requests.any((r) => r.method == 'DELETE'), isFalse);
      await tester.ensureVisible(find.text('提交订单'));
      await tester.tap(find.text('提交订单'));
      await tester.pumpAndSettle();
      final order = requests.firstWhere(
        (r) => r.path == ApiEndpoints.orders && r.method == 'POST',
      );
      expect(order.data, {'coupon_code': 'SAVE20'});
      expect(order.headers['Idempotency-Key'], isNotEmpty);
    },
  );
  testWidgets(
    'empty cart shows inline shopping link and no fake line or checkout',
    (tester) async {
      await _mount(
        tester,
        response: (r) => r.path == ApiEndpoints.cart ? {} : _fixture(r),
      );
      await tester.tap(find.byTooltip('购物车'));
      await tester.pumpAndSettle();
      expect(find.text('购物车为空'), findsOneWidget);
      expect(find.text('提交订单'), findsNothing);
      await tester.tap(find.text('选购云服务器'));
      await tester.pumpAndSettle();
      expect(find.text('基础配置'), findsOneWidget);
    },
  );
  testWidgets('ticket filters search linked resources across backend pages', (
    tester,
  ) async {
    await _mount(
      tester,
      response: (r) {
        if (r.path == ApiEndpoints.tickets) {
          final first = r.queryParameters['offset'] == 0;
          return {
            'total': 2,
            'items': [
              if (first)
                {'id': 1, 'subject': '已处理事项', 'status': 'closed'}
              else
                {
                  'id': 2,
                  'subject': '网络咨询',
                  'status': 'waiting_admin',
                  'resource_count': 1,
                },
            ],
          };
        }
        if (r.path == ApiEndpoints.ticketDetail(2)) {
          return {
            'resources': [
              {'resource_name': '香港 B 区'},
            ],
          };
        }
        return _fixture(r);
      },
    );
    await tester.tap(find.text('工单'));
    await tester.pumpAndSettle();
    expect(find.text('共 2 条记录'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '香港');
    await tester.pumpAndSettle();
    expect(find.text('网络咨询'), findsOneWidget);
    expect(find.text('已处理事项'), findsNothing);
    await tester.tap(find.text('筛选'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('重置'));
    await tester.pumpAndSettle();
    expect(find.text('共 2 条记录'), findsOneWidget);
  });
  testWidgets('order cancellation requires explicit confirmation', (
    tester,
  ) async {
    bool sent = false;
    await _mount(
      tester,
      response: (r) {
        if (r.path == ApiEndpoints.orderCancel(1)) sent = true;
        return _fixture(r);
      },
    );
    await tester.tap(find.text('订单管理'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('撤销'));
    await tester.pumpAndSettle();
    expect(find.text('确认撤销'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(sent, isFalse);
  });
  testWidgets('desktop overview does not need a sidebar', (tester) async {
    await _mount(tester, width: 1300);
    expect(find.byType(Drawer), findsNothing);
    expect(find.text('控制台'), findsNothing);
    expect(find.text('常用服务'), findsOneWidget);
  });
}
