import '../features/cart_simulator/cart_provider.dart';
import 'models.dart';

class CartEstimate {
  const CartEstimate({
    required this.bestPlatform,
    required this.minTotalCents,
    required this.maxTotalCents,
    required this.estimatedSavingsCents,
  });

  final String bestPlatform;
  final int minTotalCents;
  final int maxTotalCents;
  final int estimatedSavingsCents;
}

/// Estima o menor total e a economia potencial em centavos (`int`) a partir do cardápio local.
CartEstimate? estimateCartFromDetail(RestaurantDetail detail, CartState cart) {
  if (cart.restaurantId != detail.canonicalId || cart.lines.isEmpty) {
    return null;
  }

  final itemsById = <String, MenuItemDetail>{
    for (final item in detail.menuItems) item.canonicalItemId: item,
  };

  final candidatePlatforms = detail.platforms.where((p) => p.isOpen).toList();
  final platforms = candidatePlatforms.isNotEmpty ? candidatePlatforms : detail.platforms;

  String? bestPlatform;
  int? minTotalCents;
  int? maxTotalCents;

  for (final platform in platforms) {
    var subtotalCents = 0;
    var allAvailable = true;

    for (final line in cart.lines) {
      final menuItem = itemsById[line.canonicalItemId];
      if (menuItem == null) {
        allAvailable = false;
        break;
      }
      ItemPlatformPrice? price;
      for (final p in menuItem.prices) {
        if (p.platform == platform.platform) {
          price = p;
          break;
        }
      }
      if (price == null || !price.isAvailable) {
        allAvailable = false;
        break;
      }
      subtotalCents += price.effectivePriceCents * line.quantity;
    }

    if (!allAvailable) continue;

    final freeDeliveryApplied = platform.freeDeliveryOverCents != null &&
        subtotalCents >= platform.freeDeliveryOverCents!;
    final deliveryCents = freeDeliveryApplied ? 0 : platform.deliveryFeeCents;
    final totalCents = subtotalCents + deliveryCents + platform.serviceFeeCents;

    if (minTotalCents == null || totalCents < minTotalCents) {
      minTotalCents = totalCents;
      bestPlatform = platform.platform;
    }
    if (maxTotalCents == null || totalCents > maxTotalCents) {
      maxTotalCents = totalCents;
    }
  }

  if (bestPlatform == null || minTotalCents == null || maxTotalCents == null) {
    return null;
  }

  return CartEstimate(
    bestPlatform: bestPlatform,
    minTotalCents: minTotalCents,
    maxTotalCents: maxTotalCents,
    estimatedSavingsCents: maxTotalCents > minTotalCents ? maxTotalCents - minTotalCents : 0,
  );
}
