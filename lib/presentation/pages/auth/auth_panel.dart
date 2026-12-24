import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import '../../providers/site_provider.dart';
import '../../../core/constants/app_colors.dart';

class AuthPanel extends ConsumerStatefulWidget {
  const AuthPanel({
    super.key,
    required this.title,
    required this.description,
    required this.children,
    this.settings,
  });
  final String title, description;
  final List<Widget> children;
  final VoidCallback? settings;
  @override
  ConsumerState<AuthPanel> createState() => _AuthPanelState();
}

class _AuthPanelState extends ConsumerState<AuthPanel> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) ref.read(siteProvider.notifier).fetchSettings();
    });
  }

  @override
  Widget build(BuildContext context) {
    final site = ref.watch(siteProvider);
    final colors = Theme.of(context).colorScheme;
    final light = colors.brightness == Brightness.light;
    final background = light
        ? const Color(0xffe4f0ff)
        : Theme.of(context).scaffoldBackgroundColor;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (light ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light)
          .copyWith(
            statusBarColor: Colors.transparent,
            systemNavigationBarColor: background,
          ),
      child: Scaffold(
        backgroundColor: colors.surface,
        body: SafeArea(
          bottom: false,
          child: ColoredBox(
            color: background,
            child: LayoutBuilder(
              builder: (context, c) {
                final gap = (c.maxWidth * .48).clamp(138.0, 230.0);
                return SingleChildScrollView(
                  child: Stack(
                    children: [
                      Positioned(
                        top: 54 - gap * .44,
                        left: 0,
                        right: 0,
                        height: gap * 1.92,
                        child: ShaderMask(
                          blendMode: BlendMode.dstIn,
                          shaderCallback: (rect) => const LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.white,
                              Colors.white,
                              Colors.transparent,
                            ],
                            stops: [0, .67, 1],
                          ).createShader(rect),
                          child: Image.asset(
                            'assets/console/access.webp',
                            fit: BoxFit.cover,
                            alignment: const Alignment(-.95, 0),
                          ),
                        ),
                      ),
                      ConstrainedBox(
                        constraints: BoxConstraints(minHeight: c.maxHeight),
                        child: Column(
                          children: [
                            Container(
                              color: colors.surface,
                              height: 54,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                              child: Row(
                                children: [
                                  SvgPicture.asset(
                                    'assets/app_icon.svg',
                                    width: 34,
                                    height: 34,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      site.siteName,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 18,
                                      ),
                                    ),
                                  ),
                                  if (widget.settings != null)
                                    TextButton.icon(
                                      onPressed: widget.settings,
                                      icon: const Icon(
                                        Icons.settings_outlined,
                                        size: 17,
                                      ),
                                      label: const Text('服务器设置'),
                                    )
                                  else
                                    TextButton.icon(
                                      onPressed: () => context.go('/login'),
                                      icon: const Icon(
                                        Icons.arrow_back,
                                        size: 16,
                                      ),
                                      label: const Text('返回登录'),
                                    ),
                                ],
                              ),
                            ),
                            SizedBox(height: gap),
                            Container(
                              width: c.maxWidth * .92,
                              constraints: const BoxConstraints(maxWidth: 448),
                              padding: const EdgeInsets.fromLTRB(
                                22,
                                26,
                                22,
                                22,
                              ),
                              decoration: BoxDecoration(
                                color: colors.surface,
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x100c4bb4),
                                    blurRadius: 42,
                                    offset: Offset(0, 15),
                                  ),
                                ],
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(
                                    widget.title.replaceAll(
                                      '{site}',
                                      site.siteName,
                                    ),
                                    style: const TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Row(
                                    children: [
                                      const Icon(
                                        Icons.verified_user_outlined,
                                        size: 14,
                                        color: AppColors.gray500,
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          widget.description,
                                          style: TextStyle(
                                            fontSize: 13,
                                            color: colors.onSurfaceVariant,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 16),
                                  ...widget.children,
                                ],
                              ),
                            ),
                            SizedBox(height: (c.maxHeight * .06).clamp(20, 56)),
                            Text(
                              site.siteName,
                              style: TextStyle(
                                fontSize: 12,
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 12),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class AccessSubmit extends StatelessWidget {
  const AccessSubmit(this.text, this.submit, this.busy, {super.key});
  final String text;
  final VoidCallback? submit;
  final bool busy;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      gradient: LinearGradient(colors: [Color(0xff0052d9), Color(0xff007aff)]),
    ),
    child: FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: Colors.transparent,
        minimumSize: const Size.fromHeight(46),
        visualDensity: VisualDensity.standard,
        textStyle: Theme.of(
          context,
        ).textTheme.labelLarge?.copyWith(fontSize: 16),
      ),
      onPressed: busy ? null : submit,
      child: busy
          ? const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(
                color: Colors.white,
                strokeWidth: 2,
              ),
            )
          : Text(text),
    ),
  );
}
