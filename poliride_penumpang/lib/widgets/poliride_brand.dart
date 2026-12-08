import 'package:flutter/material.dart';

class PolirideBrand extends StatelessWidget {
  final double iconSize;
  final double fontSize;
  final bool showBadge;
  final bool isCenter;
  final String badgeText;
  final Color? badgeBgColor;
  final Color? badgeTextColor;

  const PolirideBrand({
    super.key,
    this.iconSize = 32,
    this.fontSize = 22,
    this.showBadge = true,
    this.isCenter = false,
    this.badgeText = 'PENUMPANG',
    this.badgeBgColor,
    this.badgeTextColor,
  });

  @override
  Widget build(BuildContext context) {
    final rowContent = Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // App Name
        RichText(
          text: TextSpan(
            text: 'Poli',
            style: TextStyle(
              fontSize: fontSize,
              fontWeight: FontWeight.w900,
              color: const Color(0xFF0F172A),
              letterSpacing: 0.5,
            ),
            children: const [
              TextSpan(
                text: 'RIDE',
                style: TextStyle(
                  color: Color(0xFF0284C7),
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
        ),
        if (showBadge) ...[
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: badgeBgColor ?? const Color(0xFFE0F2FE),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: const Color(0xFF7DD3FC)),
            ),
            child: Text(
              badgeText,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                color: badgeTextColor ?? const Color(0xFF0369A1),
                letterSpacing: 0.6,
              ),
            ),
          ),
        ],
      ],
    );

    return isCenter ? Center(child: rowContent) : rowContent;
  }
}

class PolirideBigLogo extends StatelessWidget {
  final double size;
  final String assetPath;

  const PolirideBigLogo({
    super.key,
    this.size = 88,
    this.assetPath = 'assets/icon/app_icon.png',
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(size * 0.22),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF0284C7).withOpacity(0.18),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Image.asset(
            assetPath,
            fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) {
              return Container(
                color: const Color(0xFFE0F2FE),
                child: Icon(
                  Icons.two_wheeler_rounded,
                  color: const Color(0xFF0284C7),
                  size: size * 0.55,
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 14),
        const PolirideBrand(fontSize: 26, isCenter: true, showBadge: true),
        const SizedBox(height: 4),
        const Text(
          'Ojek Kampus Politeknik Negeri Lampung',
          style: TextStyle(
            fontSize: 12,
            color: Color(0xFF64748B),
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}