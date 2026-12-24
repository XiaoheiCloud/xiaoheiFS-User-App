import 'desk.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../providers/nav_history_provider.dart';

class ConsoleHeader extends ConsumerWidget {
  const ConsoleHeader(
    this.title, {
    super.key,
    this.action,
    this.tabs = const {},
    this.selected = '',
    this.onSelect,
  });
  final String title;
  final Widget? action;
  final Map<String, String> tabs;
  final String selected;
  final ValueChanged<String>? onSelect;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).colorScheme;
    final uri = GoRouterState.of(context).uri;
    final detail = RegExp(r'/(orders|tickets|vps)/[0-9]+$').hasMatch(uri.path);
    final back =
        detail ||
        (uri.queryParameters.isNotEmpty ||
                const ['我的', '安全中心', '消息中心'].contains(title)) &&
            ref.watch(navHistoryProvider.select((s) => s.history.length > 1));
    return Material(
      color: colors.surface,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 54,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: back ? 6 : 16),
              child: Row(
                children: [
                  if (back)
                    BackButton(
                      onPressed: () {
                        final previous = ref
                            .read(navHistoryProvider.notifier)
                            .pop();
                        context.go(
                          previous ??
                              uri.path.substring(0, uri.path.lastIndexOf('/')),
                        );
                      },
                    ),
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 17,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (action == null &&
                      !const ['我的', '安全中心', '消息中心'].contains(title))
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        foregroundColor: colors.onSurfaceVariant,
                      ),
                      onPressed: () => openGuide(
                        context,
                        uri.path.contains('/tickets')
                            ? '/docs/ticket'
                            : uri.path.contains('/vps')
                            ? '/docs/instance'
                            : '/docs',
                      ),
                      icon: const DeskIcon('Book', size: 15),
                      label: const Text('帮助文档', style: TextStyle(fontSize: 13)),
                    ),
                  if (action != null)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: action,
                    ),
                ],
              ),
            ),
          ),
          if (tabs.isNotEmpty)
            ConsoleTabs(tabs: tabs, selected: selected, onSelect: onSelect),
        ],
      ),
    );
  }
}

class ConsoleTabs extends StatelessWidget {
  const ConsoleTabs({
    super.key,
    required this.tabs,
    required this.selected,
    required this.onSelect,
  });
  final Map<String, String> tabs;
  final String selected;
  final ValueChanged<String>? onSelect;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SizedBox(
      height: 42,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        children: [
          for (final e in tabs.entries)
            InkWell(
              onTap: () => onSelect?.call(e.key),
              child: Container(
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      width: 2,
                      color: selected == e.key
                          ? colors.primary
                          : Colors.transparent,
                    ),
                  ),
                ),
                child: Text(
                  e.value,
                  style: TextStyle(
                    color: selected == e.key
                        ? colors.primary
                        : colors.onSurfaceVariant,
                    fontWeight: selected == e.key
                        ? FontWeight.w600
                        : FontWeight.normal,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
