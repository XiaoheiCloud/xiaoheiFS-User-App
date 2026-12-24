import 'dart:math';

import 'package:flutter/material.dart';

class PaginationBar extends StatelessWidget {
  final int currentPage;
  final int totalItems;
  final int pageSize;
  final List<int> pageSizeOptions;
  final ValueChanged<int> onPageChanged;
  final ValueChanged<int> onPageSizeChanged;
  final bool dense;

  const PaginationBar({
    super.key,
    required this.currentPage,
    required this.totalItems,
    required this.pageSize,
    required this.onPageChanged,
    required this.onPageSizeChanged,
    this.pageSizeOptions = const [10, 20, 50],
    this.dense = false,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final totalPages = max(1, (totalItems / pageSize).ceil());
    final safePage = currentPage.clamp(1, totalPages);
    final isFirst = safePage <= 1;
    final isLast = safePage >= totalPages;

    if (totalItems <= pageSizeOptions.first) {
      return const SizedBox.shrink();
    }
    if (dense) {
      Widget arrow(bool next) => IconButton(
        tooltip: next ? '下一页' : '上一页',
        constraints: const BoxConstraints.tightFor(width: 34, height: 34),
        padding: EdgeInsets.zero,
        onPressed: (next ? isLast : isFirst)
            ? null
            : () => onPageChanged(safePage + (next ? 1 : -1)),
        icon: Icon(next ? Icons.chevron_right : Icons.chevron_left, size: 18),
      );
      return Material(
        color: colorScheme.surface,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          child: DefaultTextStyle.merge(
            style: const TextStyle(fontSize: 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '共 $totalItems 条',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                arrow(false),
                Text('$safePage / $totalPages'),
                arrow(true),
                DropdownButtonHideUnderline(
                  child: DropdownButton<int>(
                    value: pageSize,
                    isDense: true,
                    iconSize: 17,
                    style: TextStyle(
                      fontSize: 12,
                      color: colorScheme.onSurface,
                    ),
                    items: [
                      for (final size in pageSizeOptions)
                        DropdownMenuItem(value: size, child: Text('$size 条/页')),
                    ],
                    onChanged: (v) {
                      if (v != null && v != pageSize) onPageSizeChanged(v);
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 12, vertical: dense ? 8 : 12),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.zero,
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            '共 $totalItems 条',
            style: TextStyle(
              fontSize: 12,
              color: colorScheme.onSurface.withOpacity(0.6),
            ),
          ),

          IconButton(
            onPressed: isFirst ? null : () => onPageChanged(safePage - 1),
            icon: const Icon(Icons.chevron_left),
            tooltip: '上一页',
          ),
          Text(
            '$safePage / $totalPages',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: colorScheme.onSurface,
            ),
          ),
          IconButton(
            onPressed: isLast ? null : () => onPageChanged(safePage + 1),
            icon: const Icon(Icons.chevron_right),
            tooltip: '下一页',
          ),
          const SizedBox(width: 8),
          DropdownButtonHideUnderline(
            child: DropdownButton<int>(
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: colorScheme.onSurface),
              value: pageSize,
              dropdownColor: colorScheme.surface,
              items: pageSizeOptions
                  .map(
                    (size) => DropdownMenuItem<int>(
                      value: size,
                      child: Text(
                        '$size / 页',
                        style: TextStyle(color: colorScheme.onSurface),
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (value) {
                if (value != null && value != pageSize) {
                  onPageSizeChanged(value);
                }
              },
            ),
          ),
        ],
      ),
    );
  }
}
