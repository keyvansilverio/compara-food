// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../theme.dart';

/// Barra inferior flutuante de carrinho seguindo Material 3 / Apple HIG.
class FloatingCartBar extends StatelessWidget {
  const FloatingCartBar({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.highlightBadge,
    required this.ctaLabel,
    required this.onTap,
    this.semanticsLabel,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final String? highlightBadge;
  final String ctaLabel;
  final VoidCallback onTap;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
        child: Semantics(
          button: true,
          label: semanticsLabel ?? '$title. ${subtitle ?? ''} $ctaLabel',
          child: Material(
            elevation: 6,
            shadowColor: Colors.black.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(18),
            color: AppColors.primary,
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: onTap,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final compact = constraints.maxWidth < 340;
                  final maxCtaWidth = constraints.maxWidth * (compact ? 0.42 : 0.46);
                  return Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: compact ? 12 : 16,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: EdgeInsets.all(compact ? 6 : 8),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(icon, size: compact ? 18 : 20, color: Colors.white),
                        ),
                        SizedBox(width: compact ? 8 : 12),
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontSize: compact ? 12.5 : 13.5,
                                ),
                              ),
                              if (subtitle != null && subtitle!.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  subtitle!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.92),
                                    fontWeight: FontWeight.w600,
                                    fontSize: compact ? 11 : 11.5,
                                  ),
                                ),
                              ],
                              if (highlightBadge != null && highlightBadge!.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: AppColors.successSoft,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    highlightBadge!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: AppColors.success,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 10.5,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: maxCtaWidth),
                          child: Container(
                            padding: EdgeInsets.symmetric(
                              horizontal: compact ? 8 : 10,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                ctaLabel,
                                maxLines: 1,
                                style: const TextStyle(
                                  color: AppColors.primary,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12.5,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}
