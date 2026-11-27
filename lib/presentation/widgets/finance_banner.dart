import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

class FinanceBanner extends StatelessWidget {
  const FinanceBanner({
    super.key,
    required this.title,
    required this.value,
    required this.icon,
    this.subtitle,
    this.footer,
  });
  final String title, value;
  final IconData icon;
  final String? subtitle;
  final Widget? footer;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(24),
    child: DecoratedBox(
      decoration: const BoxDecoration(gradient: appGradient),
      child: CustomPaint(
        painter: const _BannerLines(),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: DefaultTextStyle.merge(
            style: const TextStyle(color: Colors.white),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(icon, color: const Color(0xffe6e1ff), size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        title,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 32,
                    height: 1.12,
                    letterSpacing: -0.7,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 6),
                  Text(subtitle!),
                ],
                if (footer != null) ...[
                  const SizedBox(height: 14),
                  const Divider(color: Color(0x44e6e1ff), height: 1),
                  const SizedBox(height: 12),
                  footer!,
                ],
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _BannerLines extends CustomPainter {
  const _BannerLines();
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = const Color(0x22e6e1ff);
    final center = Offset(size.width + 16, -24);
    for (final radius in [48.0, 70.0, 92.0, 114.0]) {
      canvas.drawCircle(center, radius, paint);
    }
  }

  @override
  bool shouldRepaint(_BannerLines oldDelegate) => false;
}
