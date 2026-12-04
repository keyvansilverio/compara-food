// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'theme.dart';

class _VisualStyle {
  const _VisualStyle(this.start, this.end, this.icon);

  final Color start;
  final Color end;
  final IconData icon;
}

_VisualStyle _styleForHint(String hint) {
  final norm = hint.toLowerCase();
  if (norm.contains('pizza')) {
    return const _VisualStyle(Color(0xFFFFEDD5), Color(0xFFFDBA74), Icons.local_pizza);
  }
  if (norm.contains('japon') || norm.contains('sushi') || norm.contains('temaki')) {
    return const _VisualStyle(Color(0xFFFEE2E2), Color(0xFFFCA5A5), Icons.set_meal);
  }
  if (norm.contains('hamb') || norm.contains('burger') || norm.contains('smash') || norm.contains('lanche')) {
    return const _VisualStyle(Color(0xFFFEF3C7), Color(0xFFFCD34D), Icons.lunch_dining);
  }
  if (norm.contains('saud') || norm.contains('salada') || norm.contains('poke') || norm.contains('fit')) {
    return const _VisualStyle(Color(0xFFDCFCE7), Color(0xFF86EFAC), Icons.eco);
  }
  if (norm.contains('açaí') || norm.contains('acai') || norm.contains('sobre') || norm.contains('doce')) {
    return const _VisualStyle(Color(0xFFF3E8FF), Color(0xFFD8B4FE), Icons.icecream);
  }
  if (norm.contains('bebida') || norm.contains('suco') || norm.contains('refri')) {
    return const _VisualStyle(Color(0xFFE0F2FE), Color(0xFF7DD3FC), Icons.local_drink);
  }
  if (norm.contains('brasil') || norm.contains('marmita') || norm.contains('prato')) {
    return const _VisualStyle(Color(0xFFFFE4E6), Color(0xFFFDA4AF), Icons.rice_bowl);
  }
  return const _VisualStyle(Color(0xFFF1F5F9), Color(0xFFCBD5E1), Icons.restaurant);
}

class FoodThumbnail extends StatelessWidget {
  const FoodThumbnail({
    super.key,
    required this.hint,
    this.imageUrl,
    this.width = 88,
    this.height = 88,
    this.borderRadius = 14,
  });

  final String hint;
  final String? imageUrl;
  final double width;
  final double height;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final style = _styleForHint(hint);
    final fallback = Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [style.start, style.end],
        ),
      ),
      child: Center(
        child: Icon(
          style.icon,
          size: width * 0.42,
          color: AppColors.textPrimary.withValues(alpha: 0.78),
        ),
      ),
    );

    if (imageUrl != null && imageUrl!.trim().isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: Image.network(
          imageUrl!,
          width: width,
          height: height,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => fallback,
        ),
      );
    }
    return fallback;
  }
}

class CategoryAvatar extends StatelessWidget {
  const CategoryAvatar({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final style = _styleForHint(label);
    return Semantics(
      button: true,
      selected: selected,
      label: 'Filtrar por $label',
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 58,
              height: 58,
              padding: const EdgeInsets.all(2.5),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected ? AppColors.primary : Colors.transparent,
                  width: 2.2,
                ),
              ),
              child: Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [style.start, style.end],
                  ),
                ),
                child: Icon(
                  style.icon,
                  size: 26,
                  color: selected ? AppColors.primary : AppColors.textPrimary.withValues(alpha: 0.8),
                ),
              ),
            ),
            const SizedBox(height: 5),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? AppColors.primary : AppColors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class RatingBadge extends StatelessWidget {
  const RatingBadge({super.key, required this.rating});

  final double rating;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Avaliação ${rating.toStringAsFixed(1)} estrelas',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: AppColors.success,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.star, size: 13, color: Colors.white),
            const SizedBox(width: 3),
            Text(
              rating.toStringAsFixed(1),
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class CouponTag extends StatelessWidget {
  const CouponTag({super.key, required this.label, this.color});

  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color ?? AppColors.couponBg,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label.toUpperCase(),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w800,
          fontSize: 9.5,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}
