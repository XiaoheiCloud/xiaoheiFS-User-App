import 'package:app_updater/app_updater.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/constants/console_theme.dart';
import 'core/navigation/app_navigator.dart';
import 'core/network/api_client.dart';
import 'core/storage/storage_service.dart';
import 'presentation/providers/theme_provider.dart';
import 'presentation/routes/app_routes.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await StorageService.init();

  final client = ApiClient.instance;
  final savedBaseUrl = StorageService.instance.getApiBaseUrl();
  if (savedBaseUrl != null && savedBaseUrl.isNotEmpty) {
    client.updateBaseUrl(savedBaseUrl);
  }

  runApp(const ProviderScope(child: MyApp()));
}

class MyApp extends ConsumerWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final themeMode = ref.watch(themeModeProvider);
    return MaterialApp.router(
      title: '云享互联',
      debugShowCheckedModeBanner: false,
      builder: (context, child) => UpdateGate(
        spec: const UpdateSpec(
          'xiaoheifs-user',
          'XiaoheiCloud/xiaoheiFS-User-App',
          'vqdPp8tNCOqSxz4L8sbf+rsN39q7ppGGjvNy2mTwVSA=',
        ),
        child: child!,
      ),
      scaffoldMessengerKey: AppNavigator.messengerKey,
      theme: consoleTheme(Brightness.light),
      darkTheme: consoleTheme(Brightness.dark),
      themeMode: themeMode,
      routerConfig: router,
    );
  }
}
