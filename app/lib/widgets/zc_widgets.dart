import 'package:flutter/material.dart';

import '../core/theme/zc.dart';

/// 卡片（玻璃表面公式的简化实现：无实时模糊）
class ZcCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final EdgeInsetsGeometry? margin;

  const ZcCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.color,
    this.margin,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? Zc.surf,
        borderRadius: BorderRadius.circular(Zc.radiusCard),
        border: Border.all(color: Zc.line),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.28),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: child,
    );
  }
}

/// 空状态：细线几何图形 + 主文案 + 提示（无 emoji）
class ZcEmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? hint;

  const ZcEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.hint,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 40, color: Zc.text3),
            const SizedBox(height: 16),
            Text(title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontSize: 14, fontWeight: FontWeight.w500, color: Zc.text2)),
            if (hint != null) ...[
              const SizedBox(height: 8),
              Text(hint!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 12, height: 1.6, color: Zc.text3)),
            ],
          ],
        ),
      ),
    );
  }
}

/// 小胶囊标签
class ZcPill extends StatelessWidget {
  final String text;
  final Color? color;

  const ZcPill(this.text, {super.key, this.color});

  @override
  Widget build(BuildContext context) {
    final c = color ?? Zc.accent;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: c.withOpacity(0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: c.withOpacity(0.3)),
      ),
      child: Text(text,
          style: TextStyle(fontSize: 11, color: c, height: 1.2)),
    );
  }
}

/// 区块标题
class ZcSectionTitle extends StatelessWidget {
  final String text;
  final String? trailing;

  const ZcSectionTitle(this.text, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10, top: 4),
      child: Row(
        children: [
          Text(text,
              style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Zc.text2,
                  letterSpacing: 0.4)),
          const Spacer(),
          if (trailing != null)
            Text(trailing!,
                style: const TextStyle(fontSize: 11, color: Zc.text3)),
        ],
      ),
    );
  }
}
