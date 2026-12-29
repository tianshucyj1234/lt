import 'package:flutter/material.dart';

import '../core/theme/zc.dart';

/// 卡片（渐变玻璃表面，统一的电影感层）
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
        color: color,
        gradient: color == null
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Colors.white.withOpacity(0.84),
                  Zc.surf.withOpacity(0.68),
                ],
                stops: const [0.0, 0.45],
              )
            : null,
        borderRadius: BorderRadius.circular(Zc.radiusCard),
        border: Border.all(
            color: color == null ? Zc.line : Zc.line),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF37525A).withOpacity(0.12),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
          BoxShadow(
            color: Zc.accent.withOpacity(0.03),
            blurRadius: 26,
            spreadRadius: -10,
            offset: const Offset(0, 6),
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
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(colors: [
                  Zc.accent.withOpacity(0.16),
                  Colors.transparent,
                ]),
              ),
              child: Icon(icon, size: 40, color: Zc.text3),
            ),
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
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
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
          Expanded(
            child: Text(text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Zc.text2,
                    letterSpacing: 0.4)),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 8),
            Text(trailing!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11, color: Zc.text3)),
          ],
        ],
      ),
    );
  }
}
