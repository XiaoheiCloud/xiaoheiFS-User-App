import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/network/api_client.dart';
import '../../providers/site_provider.dart';

class DeskIcon extends StatelessWidget {
  const DeskIcon(this.name, {super.key, this.size = 20, this.color});
  final String name;
  final double size;
  final Color? color;
  @override
  Widget build(BuildContext context) => SvgPicture.asset(
    'assets/console/$name.svg',
    width: size,
    height: size,
    colorFilter: ColorFilter.mode(
      color ??
          IconTheme.of(context).color ??
          Theme.of(context).colorScheme.onSurface,
      BlendMode.srcIn,
    ),
  );
}

Future<void> openGuide(BuildContext context, [String path = '/docs']) async {
  final site = Uri.tryParse(ApiClient.instance.dio.options.baseUrl);
  try {
    if (site != null &&
        ['http', 'https'].contains(site.scheme) &&
        site.host != 'api.example.com' &&
        await launchUrl(
          site.resolve(path),
          mode: LaunchMode.externalApplication,
        ))
      return;
  } catch (_) {
    // Keep navigation available even when there is no browser installed.
  }
  if (context.mounted)
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('无法打开文档，请检查服务器设置和浏览器')));
}

class DeskList extends ConsumerWidget {
  const DeskList({
    super.key,
    required this.children,
    this.header,
    this.padding = const EdgeInsets.all(12),
    this.physics,
  });
  final Widget? header;
  final List<Widget> children;
  final EdgeInsets padding;
  final ScrollPhysics? physics;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final site = ref.watch(siteProvider);
    return CustomScrollView(
      physics: physics,
      slivers: [
        if (header != null) SliverToBoxAdapter(child: header),
        SliverPadding(
          padding: padding,
          sliver: SliverList.list(children: children),
        ),
        SliverFillRemaining(
          hasScrollBody: false,
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 20),
              child: Text(
                '${site.settings['copyright_text'] ?? site.siteName}',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class DeskChoice extends StatelessWidget {
  const DeskChoice({
    super.key,
    required this.selected,
    required this.onTap,
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
  });
  final bool selected;
  final VoidCallback? onTap;
  final EdgeInsets padding;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final color = onTap == null
        ? Theme.of(context).disabledColor
        : selected
        ? cs.primary
        : cs.onSurface;
    return Material(
      color: selected ? cs.primary.withValues(alpha: .05) : cs.surface,
      shape: Border.all(color: selected ? cs.primary : cs.outlineVariant),
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 42),
          padding: padding,
          child: DefaultTextStyle.merge(
            style: TextStyle(color: color, fontSize: 13),
            child: child,
          ),
        ),
      ),
    );
  }
}

class SystemIcon extends StatelessWidget {
  const SystemIcon(this.name, {super.key, this.size = 19});
  final String name;
  final double size;
  @override
  Widget build(BuildContext context) {
    final os = name.toLowerCase().replaceAll(RegExp(r'\s+'), '');
    if (RegExp(r'windows|win(server|[0-9])').hasMatch(os))
      return Icon(Icons.window, size: size, color: const Color(0xff087ed1));
    for (final key in ['centos', 'ubuntu', 'debian', 'alpine']) {
      if (os.contains(key))
        return SvgPicture.asset(
          'assets/console/$key.svg',
          width: size,
          height: size,
        );
    }
    return DeskIcon('Server', size: size, color: const Color(0xff087ed1));
  }
}
