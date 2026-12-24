import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/console_theme.dart';

class ConsolePanel extends StatelessWidget {
  const ConsolePanel({
    super.key,
    required this.title,
    required this.child,
    this.action,
    this.caption,
  });
  final String title;
  final Widget child;
  final Widget? action;
  final String? caption;
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(
                    text: title,
                    children: [
                      if (caption != null)
                        TextSpan(
                          text: '  $caption',
                          style: TextStyle(
                            color: Theme.of(
                              context,
                            ).colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.normal,
                            fontSize: 13,
                          ),
                        ),
                    ],
                  ),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              ?action,
            ],
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    ),
  );
}

class ConsoleLink extends StatelessWidget {
  const ConsoleLink(this.label, this.path, {super.key, this.inverse = false});
  final String label, path;
  final bool inverse;
  @override
  Widget build(BuildContext context) => TextButton(
    style: TextButton.styleFrom(
      padding: EdgeInsets.zero,
      minimumSize: const Size(0, 32),
      foregroundColor: inverse ? Colors.white : null,
    ),
    onPressed: () => context.go(path),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: const TextStyle(fontSize: 13)),
        const Icon(Icons.chevron_right, size: 17),
      ],
    ),
  );
}

/// The account card uses the console gradient and two subtle wave lines.
class AccountSurface extends StatelessWidget {
  const AccountSurface({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(gradient: consoleGradient),
    child: CustomPaint(
      painter: const _AccountWaves(),
      child: Material(
        type: MaterialType.transparency,
        textStyle: Theme.of(context).textTheme.bodyMedium!.copyWith(
          color: Colors.white,
          fontSize: 13,
          height: 1.45,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: child,
        ),
      ),
    ),
  );
}

class _AccountWaves extends CustomPainter {
  const _AccountWaves();
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    canvas.clipRect(Offset.zero & size);
    final pen = Paint()
      ..color = const Color(0x40ffffff)
      ..style = PaintingStyle.stroke
      ..strokeWidth = .8;
    canvas.drawPath(
      Path()
        ..moveTo(.51 * w, .72 * h)
        ..quadraticBezierTo(.53 * w, 1.13 * h, 1.03 * w, .54 * h),
      pen,
    );
    canvas.drawPath(
      Path()
        ..moveTo(.62 * w, .84 * h)
        ..quadraticBezierTo(.73 * w, 1.09 * h, 1.06 * w, .79 * h),
      pen,
    );
  }

  @override
  bool shouldRepaint(_AccountWaves oldDelegate) => false;
}
