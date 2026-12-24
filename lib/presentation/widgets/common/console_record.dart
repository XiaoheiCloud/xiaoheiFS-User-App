import 'package:flutter/material.dart';

/// Narrow screens show each table record as three paired rows.
class ConsoleRecord extends StatelessWidget {
  const ConsoleRecord({
    super.key,
    required this.open,
    required this.title,
    required this.trailing,
    required this.detail,
    required this.extra,
    required this.time,
    required this.actions,
  });
  final VoidCallback open;
  final Widget title, trailing, detail, extra, actions;
  final String time;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    Widget pair(Widget start, Widget end) => Row(
      children: [
        Expanded(flex: 3, child: start),
        const SizedBox(width: 6),
        Flexible(
          flex: 2,
          child: Align(alignment: Alignment.centerRight, child: end),
        ),
      ],
    );
    return Column(
      children: [
        const Divider(),
        InkWell(
          onTap: open,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: DefaultTextStyle.merge(
              style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
              child: Column(
                children: [
                  pair(
                    DefaultTextStyle.merge(
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: colors.onSurface,
                      ),
                      child: title,
                    ),
                    trailing,
                  ),
                  const SizedBox(height: 6),
                  pair(detail, extra),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(child: Text(time)),
                      const SizedBox(width: 6),
                      actions,
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class RecordAction extends StatelessWidget {
  const RecordAction(this.title, this.action, {super.key});
  final String title;
  final VoidCallback? action;
  @override
  Widget build(BuildContext context) => TextButton(
    style: TextButton.styleFrom(
      padding: EdgeInsets.zero,
      minimumSize: const Size(0, 36),
    ),
    onPressed: action,
    child: Text(title),
  );
}
