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
    this.badgeText = 'MITRA',
    this.badgeBgColor,
    this.badgeTextColor,
  });

  @override
  Widget build(BuildContext context) {
    final rowContent = Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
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
              color: badgeBgColor ?? const Color(0xFFDCFCE7),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: const Color(0xFF86EFAC)),
            ),
            child: Text(
              badgeText,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                color: badgeTextColor ?? const Color(0xFF15803D),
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

  const PolirideBigLogo({super.key, this.size = 80});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF0284C7).withValues(alpha: 0.22),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: ClipOval(
            child: Image.asset(
              'assets/app_icon.png',
              width: size,
              height: size,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) {
                return const Icon(
                  Icons.two_wheeler_rounded,
                  color: Color(0xFF0284C7),
                  size: 40,
                );
              },
            ),
          ),
        ),
        const SizedBox(height: 12),
        const PolirideBrand(fontSize: 26, isCenter: true),
      ],
    );
  }
}